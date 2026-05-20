package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"log/slog"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/kingpinXD/fit-cp/backend/internal/db"
)

// programmesRoot is the path to the XLSX corpus, relative to the directory
// the CLI is invoked from. Defaults to the layout you get when `go run` is
// launched from inside the backend/ module (matches the Makefile target).
const programmesRoot = "data/programmes"

type config struct {
	dbURL         string
	root          string
	dryRun        bool
	overridesPath string
}

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stderr, nil))
	slog.SetDefault(logger)

	cfg, err := parseFlags()
	if err != nil {
		logger.Error("flags", "err", err)
		os.Exit(2)
	}
	if err := run(cfg); err != nil {
		logger.Error("seed_xlsx failed", "err", err)
		os.Exit(1)
	}
}

func parseFlags() (config, error) {
	var c config
	flag.StringVar(&c.dbURL, "db", os.Getenv("DATABASE_URL"), "Postgres connection string (defaults to $DATABASE_URL)")
	flag.StringVar(&c.root, "root", programmesRoot, "Root directory of programme XLSX files")
	flag.BoolVar(&c.dryRun, "dry-run", false, "Parse + log counts but do not write to the database")
	flag.StringVar(&c.overridesPath, "overrides", "", "Optional JSON file: { \"slug\": [\"extra\",\"tags\"] }")
	flag.Parse()

	if !c.dryRun && c.dbURL == "" {
		return c, errors.New("--db or $DATABASE_URL is required (or pass --dry-run)")
	}
	return c, nil
}

// stats is the per-run summary printed when seeding finishes.
type stats struct {
	files           int
	rawExercises    int
	uniqueExercises int
	programmes      int
	alternatives    int
}

func run(cfg config) error {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Minute)
	defer cancel()

	root, err := filepath.Abs(cfg.root)
	if err != nil {
		return fmt.Errorf("abs root: %w", err)
	}
	files, err := discoverXLSX(root)
	if err != nil {
		return fmt.Errorf("discover: %w", err)
	}
	if len(files) == 0 {
		return fmt.Errorf("no xlsx files found under %s", root)
	}
	slog.Info("discovered programmes", "count", len(files), "root", root)

	overrides, err := loadOverrides(cfg.overridesPath)
	if err != nil {
		return fmt.Errorf("load overrides: %w", err)
	}

	parsed, st := parseAll(files, root)
	st.files = len(files)

	if cfg.dryRun {
		st.print(true)
		return nil
	}

	pool, err := pgxpool.New(ctx, cfg.dbURL)
	if err != nil {
		return fmt.Errorf("connect: %w", err)
	}
	defer pool.Close()

	if err := seed(ctx, pool, parsed, overrides, &st); err != nil {
		return err
	}
	st.print(false)
	return nil
}

// parsedProgramme bundles the metadata and rows from a single XLSX so the
// seed pass can keep going after parse without re-touching disk.
type parsedProgramme struct {
	Meta ProgrammeMeta
	Rows []ExerciseRow
}

// parseAll walks every XLSX and assigns ids, resolving collisions by
// appending _v2, _v3, etc. in sorted-file order so the assignment is stable
// across runs.
func parseAll(files []string, root string) ([]parsedProgramme, stats) {
	var out []parsedProgramme
	var st stats
	idCounts := map[string]int{}
	for _, p := range files {
		meta, rows, err := ParseProgramme(p, root)
		if err != nil {
			slog.Warn("parse failed", "file", filepath.Base(p), "err", err)
			continue
		}
		idCounts[meta.ID]++
		if n := idCounts[meta.ID]; n > 1 {
			meta.ID = fmt.Sprintf("%s_v%d", meta.ID, n)
		}
		out = append(out, parsedProgramme{Meta: meta, Rows: rows})
		st.rawExercises += len(rows)
	}
	return out, st
}

// seed runs the two-pass write: pass 1 upserts every exercise and programme
// link, pass 2 links alternatives once every exercise referenced as a sub1 /
// sub2 is known to exist in the catalog.
func seed(ctx context.Context, pool *pgxpool.Pool, parsed []parsedProgramme, overrides map[string][]string, st *stats) error {
	tx, err := pool.Begin(ctx)
	if err != nil {
		return fmt.Errorf("begin tx: %w", err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	q := db.New(tx)

	knownIDs := map[string]bool{}
	for _, p := range parsed {
		if err := writeProgramme(ctx, q, p, overrides, knownIDs); err != nil {
			return fmt.Errorf("programme %s: %w", p.Meta.ID, err)
		}
		st.programmes++
	}
	st.uniqueExercises = len(knownIDs)

	alt, err := writeAlternatives(ctx, q, parsed)
	if err != nil {
		return fmt.Errorf("alternatives: %w", err)
	}
	st.alternatives = alt

	if err := tx.Commit(ctx); err != nil {
		return fmt.Errorf("commit: %w", err)
	}
	return nil
}

// writeProgramme upserts the programme + every exercise in its rows (main,
// sub1, sub2) and links them to the programme. knownIDs records every id
// the seeder has produced so the alternatives pass can verify both sides
// before linking.
func writeProgramme(
	ctx context.Context,
	q *db.Queries,
	p parsedProgramme,
	overrides map[string][]string,
	knownIDs map[string]bool,
) error {
	pcat := db.UpsertProgrammeCatalogParams{
		ID:          p.Meta.ID,
		Name:        p.Meta.Name,
		Family:      p.Meta.Family,
		DaysPerWeek: optInt(p.Meta.DaysPerWeek),
		SourcePath:  p.Meta.SourcePath,
	}
	if err := q.UpsertProgrammeCatalog(ctx, pcat); err != nil {
		return fmt.Errorf("upsert programme: %w", err)
	}

	for _, row := range p.Rows {
		mainID, err := upsertNamed(ctx, q, row.Name, row.VideoURL, overrides)
		if err != nil {
			return err
		}
		knownIDs[mainID] = true

		if row.Sub1 != "" {
			id, err := upsertNamed(ctx, q, row.Sub1, row.Sub1VideoURL, overrides)
			if err != nil {
				return err
			}
			knownIDs[id] = true
		}
		if row.Sub2 != "" {
			id, err := upsertNamed(ctx, q, row.Sub2, row.Sub2VideoURL, overrides)
			if err != nil {
				return err
			}
			knownIDs[id] = true
		}

		if err := q.InsertProgrammeExercise(ctx, db.InsertProgrammeExerciseParams{
			ProgrammeID: p.Meta.ID,
			ExerciseID:  mainID,
		}); err != nil {
			return fmt.Errorf("link programme exercise: %w", err)
		}
	}
	return nil
}

// upsertNamed slugs the name, tags it, and writes the row. Returns the
// resulting catalog id so callers can link it as the main exercise or an
// alternative.
func upsertNamed(
	ctx context.Context,
	q *db.Queries,
	name, videoURL string,
	overrides map[string][]string,
) (string, error) {
	id := Slug(name)
	tags := TagExercise(name, overrides)
	if err := q.UpsertExercise(ctx, db.UpsertExerciseParams{
		ID:       id,
		Name:     strings.TrimSpace(name),
		VideoUrl: optText(videoURL),
		Tags:     tags,
	}); err != nil {
		return "", fmt.Errorf("upsert exercise %q: %w", name, err)
	}
	return id, nil
}

// writeAlternatives links main → sub1, main → sub2 once every referenced id
// is known to exist. Self-links are skipped (some sheets have rows where
// the substitution is the exercise itself, which we don't want as a graph
// edge).
func writeAlternatives(ctx context.Context, q *db.Queries, parsed []parsedProgramme) (int, error) {
	count := 0
	seen := map[string]bool{}
	for _, p := range parsed {
		for _, row := range p.Rows {
			mainID := Slug(row.Name)
			for _, sub := range []string{row.Sub1, row.Sub2} {
				if sub == "" {
					continue
				}
				subID := Slug(sub)
				if subID == "" || subID == mainID {
					continue
				}
				key := mainID + "|" + subID
				if seen[key] {
					continue
				}
				seen[key] = true
				if err := q.InsertAlternative(ctx, db.InsertAlternativeParams{
					ExerciseID:    mainID,
					AlternativeID: subID,
				}); err != nil {
					return count, fmt.Errorf("insert alternative %s->%s: %w", mainID, subID, err)
				}
				count++
			}
		}
	}
	return count, nil
}

// loadOverrides reads `{"slug": ["extra", "tags"]}` from a JSON file. Empty
// path returns an empty map so callers never have to nil-check.
func loadOverrides(path string) (map[string][]string, error) {
	out := map[string][]string{}
	if path == "" {
		return out, nil
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	if err := json.Unmarshal(raw, &out); err != nil {
		return nil, fmt.Errorf("decode overrides: %w", err)
	}
	return out, nil
}

func discoverXLSX(root string) ([]string, error) {
	var out []string
	err := filepath.WalkDir(root, func(path string, d os.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			return nil
		}
		name := d.Name()
		if strings.HasPrefix(name, "~$") || strings.HasPrefix(name, ".") {
			return nil
		}
		if strings.EqualFold(filepath.Ext(name), ".xlsx") {
			out = append(out, path)
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	sort.Strings(out)
	return out, nil
}

func optText(s string) pgtype.Text {
	if s == "" {
		return pgtype.Text{}
	}
	return pgtype.Text{String: s, Valid: true}
}

func optInt(n int) pgtype.Int4 {
	if n <= 0 {
		return pgtype.Int4{}
	}
	return pgtype.Int4{Int32: int32(n), Valid: true}
}

func (s *stats) print(dryRun bool) {
	verb := "Seeded"
	if dryRun {
		verb = "Would seed"
	}
	fmt.Printf("\n%s %d programmes, %d raw exercises, %d unique exercises, %d alternatives.\n",
		verb, s.files, s.rawExercises, s.uniqueExercises, s.alternatives)
}

package main

import (
	"fmt"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"

	"github.com/xuri/excelize/v2"
)

// ProgrammeMeta is the catalog row for a single XLSX programme file.
type ProgrammeMeta struct {
	ID          string
	Name        string
	Family      string
	DaysPerWeek int    // 0 if unknown
	SourcePath  string // path relative to backend/data/programmes/
}

// ExerciseRow is one (main, sub1, sub2) tuple pulled from a programme sheet.
// All three exercises plus their video URLs travel together so the seeder can
// link alternatives in a second pass.
type ExerciseRow struct {
	Name         string
	Sub1         string
	Sub2         string
	VideoURL     string
	Sub1VideoURL string
	Sub2VideoURL string
}

var daysPerWeekRE = regexp.MustCompile(`(\d+)x`)

// Skip values: rows whose name column literally matches one of these are
// header rows, not exercise rows. Lowercased before comparing.
var skipExerciseNames = map[string]bool{
	"exercise":              true,
	"exercises":             true,
	"warm-up sets":          true,
	"warmup sets":           true,
	"working sets":          true,
	"reps":                  true,
	"load":                  true,
	"rpe":                   true,
	"rest":                  true,
	"notes":                 true,
	"substitution option 1": true,
	"substitution option 2": true,
}

// ParseProgramme reads one XLSX file and returns its metadata plus the
// distinct (main, sub1, sub2) exercise tuples found across every sheet.
//
// Duplicates within a file are de-duped by main exercise name.
func ParseProgramme(absPath string, rootDir string) (ProgrammeMeta, []ExerciseRow, error) {
	f, err := excelize.OpenFile(absPath)
	if err != nil {
		return ProgrammeMeta{}, nil, fmt.Errorf("open %s: %w", filepath.Base(absPath), err)
	}
	defer f.Close()

	rel, err := filepath.Rel(rootDir, absPath)
	if err != nil {
		rel = absPath
	}
	meta := buildMeta(absPath, rel)

	seen := map[string]int{}
	rows := make([]ExerciseRow, 0, 64)
	for _, sheet := range f.GetSheetList() {
		raw, err := f.GetRows(sheet)
		if err != nil {
			return meta, nil, fmt.Errorf("read sheet %q: %w", sheet, err)
		}
		hl, err := readHyperlinks(f, sheet)
		if err != nil {
			return meta, nil, fmt.Errorf("hyperlinks %q: %w", sheet, err)
		}
		cols := detectColumns(raw)
		if cols.exercise < 0 {
			continue
		}
		for r, row := range raw {
			ex, ok := exerciseFromRow(row, r, cols, hl)
			if !ok {
				continue
			}
			if _, dup := seen[ex.Name]; dup {
				continue
			}
			seen[ex.Name] = len(rows)
			rows = append(rows, ex)
		}
	}
	return meta, rows, nil
}

// buildMeta derives ProgrammeMeta from the file path. The id is built from
// family + daysPerWeek (e.g. powerbuilding_4x); collisions are resolved by
// the caller (seeder) appending _v2, _v3 as it walks files in sorted order.
func buildMeta(absPath, rel string) ProgrammeMeta {
	base := filepath.Base(absPath)
	stem := strings.TrimSuffix(base, filepath.Ext(base))
	family := familyFromPath(rel)
	days := daysPerWeekFromName(base)

	id := fmt.Sprintf("%s_%s", family, slugSimple(stem))
	if days > 0 {
		id = fmt.Sprintf("%s_%dx", family, days)
	}
	return ProgrammeMeta{
		ID:          id,
		Name:        stem,
		Family:      family,
		DaysPerWeek: days,
		SourcePath:  rel,
	}
}

// familyFromPath maps the top-level directory name to the canonical family
// slug. Anything we don't recognise falls back to "other".
func familyFromPath(rel string) string {
	parts := strings.Split(rel, string(filepath.Separator))
	if len(parts) == 0 {
		return "other"
	}
	switch parts[0] {
	case "All Powerbuilding Programs":
		return "powerbuilding"
	case "All Pure Bodybuilding Programs":
		return "bodybuilding"
	case "PPL Programs":
		return "ppl"
	case "High Frequency Full Body Program":
		return "fullbody"
	case "The Essentials Program":
		return "essentials"
	}
	return "other"
}

// daysPerWeekFromName looks for `Nx` in the filename. "5-6x" returns 5 (we
// take the smaller endpoint). Returns 0 when nothing matches.
func daysPerWeekFromName(name string) int {
	lower := strings.ToLower(name)
	// 5-6x style: prefer the lower bound.
	if rangeMatch := regexp.MustCompile(`(\d+)-(\d+)x`).FindStringSubmatch(lower); len(rangeMatch) == 3 {
		if n, err := strconv.Atoi(rangeMatch[1]); err == nil {
			return n
		}
	}
	if m := daysPerWeekRE.FindStringSubmatch(lower); len(m) == 2 {
		if n, err := strconv.Atoi(m[1]); err == nil {
			return n
		}
	}
	return 0
}

// slugSimple is a filename-friendly slugger used only as the fallback path
// when daysPerWeek can't be derived. Lowercase, [a-z0-9]+, separated by `_`.
func slugSimple(s string) string {
	var b strings.Builder
	prevSep := false
	for _, r := range strings.ToLower(s) {
		switch {
		case (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9'):
			b.WriteRune(r)
			prevSep = false
		default:
			if !prevSep && b.Len() > 0 {
				b.WriteByte('_')
				prevSep = true
			}
		}
	}
	return strings.Trim(b.String(), "_")
}

// sheetCols holds the resolved column indices for one sheet. Negative values
// mean "not present" (e.g. sheets without substitution columns).
type sheetCols struct {
	exercise int
	sets     int
	sub1     int
	sub2     int
}

// detectColumns scans the first ~20 rows for a header row containing
// "Exercise" plus prescription columns. Returns sheetCols with the matched
// column indices, or exercise = -1 if no plausible header was found.
//
// Different JN spreadsheets use different layouts — some have substitution
// columns, others don't. Locking onto the header keeps us from mis-reading
// a "Rest" or "Notes" column as a substitution.
func detectColumns(rows [][]string) sheetCols {
	cols := sheetCols{exercise: -1, sets: -1, sub1: -1, sub2: -1}
	limit := len(rows)
	if limit > 25 {
		limit = 25
	}
	for r := 0; r < limit; r++ {
		row := rows[r]
		local := sheetCols{exercise: -1, sets: -1, sub1: -1, sub2: -1}
		for c, cell := range row {
			v := strings.ToLower(strings.TrimSpace(cell))
			switch v {
			case "exercise", "exercises":
				if local.exercise < 0 {
					local.exercise = c
				}
			case "working sets", "sets":
				if local.sets < 0 {
					local.sets = c
				}
			case "substitution option 1", "substitution 1", "sub 1", "substitution":
				if local.sub1 < 0 {
					local.sub1 = c
				}
			case "substitution option 2", "substitution 2", "sub 2":
				if local.sub2 < 0 {
					local.sub2 = c
				}
			}
		}
		if local.exercise >= 0 && local.sets >= 0 {
			return local
		}
	}
	return cols
}

// exerciseFromRow extracts a single exercise tuple from one sheet row using
// the resolved column indices. Returns (_, false) for rows that aren't
// exercises (no name, header row, or non-numeric sets count).
func exerciseFromRow(row []string, rowIdx int, cols sheetCols, hl map[string]string) (ExerciseRow, bool) {
	name := stripGroupPrefix(strings.TrimSpace(cell(row, cols.exercise)))
	if name == "" || skipExerciseNames[strings.ToLower(name)] {
		return ExerciseRow{}, false
	}
	// Gate: sets column must be a positive integer. Filters out day-header
	// rows that have a name but no real prescription beneath it.
	if !looksNumeric(cell(row, cols.sets)) {
		return ExerciseRow{}, false
	}
	out := ExerciseRow{
		Name:     name,
		VideoURL: hl[cellRef(rowIdx, cols.exercise)],
	}
	if cols.sub1 >= 0 {
		out.Sub1 = stripGroupPrefix(strings.TrimSpace(cell(row, cols.sub1)))
		out.Sub1VideoURL = hl[cellRef(rowIdx, cols.sub1)]
	}
	if cols.sub2 >= 0 {
		out.Sub2 = stripGroupPrefix(strings.TrimSpace(cell(row, cols.sub2)))
		out.Sub2VideoURL = hl[cellRef(rowIdx, cols.sub2)]
	}
	return out, true
}

// groupPrefixRe matches workout-grouping labels at the start of an exercise
// name: "A1.", "B2:", "C3)", "A1 -", etc. These come from the spreadsheets'
// pairing/supersetting conventions, not the exercise itself.
var groupPrefixRe = regexp.MustCompile(`^[A-Z]\d{1,2}[\s.:)\-]+\s*`)

func stripGroupPrefix(s string) string {
	return groupPrefixRe.ReplaceAllString(s, "")
}

func cell(row []string, idx int) string {
	if idx < 0 || idx >= len(row) {
		return ""
	}
	return row[idx]
}

func looksNumeric(s string) bool {
	s = strings.TrimSpace(s)
	if s == "" {
		return false
	}
	if _, err := strconv.Atoi(s); err == nil {
		return true
	}
	if _, err := strconv.ParseFloat(s, 64); err == nil {
		return true
	}
	return false
}

// cellRef converts a 0-indexed (row, col) to the A1 ref (e.g. (0, 0) → "A1",
// (11, 8) → "I12"). Mirrors XlsxParser._cellRef in the Dart parser.
func cellRef(rowIdx, colIdx int) string {
	col := columnLetter(colIdx)
	return fmt.Sprintf("%s%d", col, rowIdx+1)
}

func columnLetter(colIdx int) string {
	n := colIdx
	out := make([]byte, 0, 3)
	for {
		out = append([]byte{byte('A' + (n % 26))}, out...)
		n = (n / 26) - 1
		if n < 0 {
			break
		}
	}
	return string(out)
}

// readHyperlinks pulls cell-ref → URL for every hyperlink anchored in the
// given sheet. excelize exposes hyperlinks via GetCellHyperLink, but the
// only stable iteration entry point is to walk the cells; sticking to that.
func readHyperlinks(f *excelize.File, sheet string) (map[string]string, error) {
	out := map[string]string{}
	rows, err := f.GetRows(sheet)
	if err != nil {
		return nil, err
	}
	for r, row := range rows {
		for c := range row {
			ref := cellRef(r, c)
			ok, link, err := f.GetCellHyperLink(sheet, ref)
			if err != nil {
				continue
			}
			if ok && link != "" {
				out[ref] = link
			}
		}
	}
	return out, nil
}

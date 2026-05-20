package db_test

import (
	"context"
	"testing"

	"github.com/jackc/pgx/v5/pgtype"

	"github.com/kingpinXD/fit-cp/backend/internal/db"
	"github.com/kingpinXD/fit-cp/backend/internal/testhelpers"
)

func TestSearchExercisesByTag(t *testing.T) {
	pool := testhelpers.RequireDB(t)
	testhelpers.SeedFixtures(t, pool)
	q := db.New(pool)

	got, err := q.SearchExercises(context.Background(), db.SearchExercisesParams{
		Tag: pgtype.Text{String: "biceps", Valid: true},
		Lim: 50,
	})
	if err != nil {
		t.Fatalf("search: %v", err)
	}
	if len(got) != 2 {
		t.Fatalf("want 2 biceps exercises, got %d: %+v", len(got), got)
	}
	if got[0].ID != "Barbell_Curl" || got[1].ID != "Hammer_Curl" {
		t.Errorf("unexpected order/contents: %s, %s", got[0].ID, got[1].ID)
	}
}

func TestExerciseExistsByIDsReturnsKnownSubset(t *testing.T) {
	pool := testhelpers.RequireDB(t)
	testhelpers.SeedFixtures(t, pool)
	q := db.New(pool)

	got, err := q.ExerciseExistsByIDs(context.Background(),
		[]string{"Barbell_Curl", "ghost_lift", "Squat", "made_up"})
	if err != nil {
		t.Fatalf("ExerciseExistsByIDs: %v", err)
	}

	want := map[string]bool{"Barbell_Curl": true, "Squat": true}
	if len(got) != len(want) {
		t.Fatalf("want %d rows, got %d (%v)", len(want), len(got), got)
	}
	for _, id := range got {
		if !want[id] {
			t.Errorf("unexpected id %q", id)
		}
	}
}

func TestSearchExercisesNoFilter(t *testing.T) {
	pool := testhelpers.RequireDB(t)
	testhelpers.SeedFixtures(t, pool)
	q := db.New(pool)

	got, err := q.SearchExercises(context.Background(), db.SearchExercisesParams{Lim: 50})
	if err != nil {
		t.Fatalf("search: %v", err)
	}
	if len(got) != 3 {
		t.Fatalf("want 3 fixture rows, got %d", len(got))
	}
}

package main

import (
	"reflect"
	"testing"
)

func TestTagExercise(t *testing.T) {
	cases := []struct {
		name string
		in   string
		want []string
	}{
		{"barbell bench press", "Barbell Bench Press", []string{"barbell", "chest", "compound"}},
		{"db lateral raise", "DB Lateral Raise", []string{"dumbbell", "isolation", "shoulders"}},
		{"cable tricep pushdown", "Cable Tricep Pushdown", []string{"cable", "isolation", "triceps"}},
		{"hack squat", "Hack Squat", []string{"compound", "machine", "quads"}},
		{"romanian deadlift", "Romanian Deadlift", []string{"back", "bodyweight", "compound", "glutes", "hamstrings"}},
		{"barbell romanian deadlift", "Barbell Romanian Deadlift", []string{"back", "barbell", "compound", "glutes", "hamstrings"}},
		{"pull-up", "Pull-Up", []string{"bodyweight", "compound", "lats"}},
		{"chin-up", "Chin-Up", []string{"bodyweight", "compound", "lats"}},
		{"db hammer curl", "DB Hammer Curl", []string{"biceps", "dumbbell", "isolation"}},
		{"bulgarian split squat", "Bulgarian Split Squat", []string{"bodyweight", "compound", "quads"}},
		{"db bulgarian split squat", "DB Bulgarian Split Squat", []string{"compound", "dumbbell", "quads"}},

		{"smith machine squat", "Smith Machine Squat", []string{"compound", "quads", "smith"}},
		{"hack squat machine", "Hack Squat Machine", []string{"compound", "machine", "quads"}},
		{"leg press", "Leg Press", []string{"compound", "machine", "quads"}},
		{"leg extension", "Leg Extension", []string{"isolation", "machine", "quads"}},
		{"leg curl machine", "Leg Curl Machine", []string{"hamstrings", "isolation", "machine"}},
		{"pec deck", "Pec Deck", []string{"chest", "isolation", "machine"}},
		{"lat pulldown", "Lat Pulldown", []string{"compound", "lats", "machine"}},
		{"chest press machine", "Chest Press Machine", []string{"chest", "compound", "machine"}},

		{"barbell row", "Barbell Row", []string{"back", "barbell", "compound"}},
		{"db row", "DB Row", []string{"back", "compound", "dumbbell"}},
		{"cable row wide grip", "Cable Row (Wide Grip)", []string{"back", "cable", "compound"}},
		{"deadlift", "Deadlift", []string{"back", "bodyweight", "compound", "glutes", "hamstrings"}},
		{"barbell deadlift", "Barbell Deadlift", []string{"back", "barbell", "compound", "glutes", "hamstrings"}},
		{"barbell shrug", "Barbell Shrug", []string{"barbell", "isolation", "traps"}},
		{"db shoulder press", "DB Shoulder Press", []string{"compound", "dumbbell", "shoulders"}},
		{"overhead press", "Overhead Press", []string{"bodyweight", "compound", "shoulders"}},
		{"barbell ohp", "Barbell OHP", []string{"barbell", "compound", "shoulders"}},
		{"rear delt fly", "Rear Delt Fly", []string{"bodyweight", "chest", "isolation", "shoulders"}},
		{"calf raise", "Calf Raise", []string{"bodyweight", "calves", "isolation"}},
		{"barbell hip thrust", "Barbell Hip Thrust", []string{"barbell", "compound", "glutes"}},
		{"db lunge", "DB Lunge", []string{"compound", "dumbbell", "quads"}},
		{"plank", "Plank", []string{"bodyweight", "core", "isolation"}},
		{"hanging leg raise", "Hanging Leg Raise", []string{"bodyweight", "core", "isolation"}},
		{"wrist curl", "Wrist Curl", []string{"biceps", "bodyweight", "forearms", "isolation"}},

		{"kb swing", "KB Swing", []string{"isolation", "kettlebell"}},
		{"kettlebell swing", "Kettlebell Swing", []string{"isolation", "kettlebell"}},
		{"resistance band curl", "Resistance Band Curl", []string{"bands", "biceps", "isolation"}},

		// overrides path: add a muscle tag the heuristic couldn't infer.
		{"override adds tag", "Banded Pull Apart",
			[]string{"bands", "isolation", "rear-delt-focus"}},
	}

	overrides := map[string][]string{
		"Banded_Pull_Apart": {"rear-delt-focus", "bands"},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got := TagExercise(tc.in, overrides)
			if !reflect.DeepEqual(got, tc.want) {
				t.Errorf("TagExercise(%q) = %v, want %v", tc.in, got, tc.want)
			}
		})
	}
}

func TestTagExerciseNilOverrides(t *testing.T) {
	got := TagExercise("Barbell Bench Press", nil)
	want := []string{"barbell", "chest", "compound"}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("got %v want %v", got, want)
	}
}

func TestTagExerciseOverrideDedupesAgainstHeuristics(t *testing.T) {
	overrides := map[string][]string{
		"Barbell_Bench_Press": {"barbell", "chest", "compound", "explosive"},
	}
	got := TagExercise("Barbell Bench Press", overrides)
	want := []string{"barbell", "chest", "compound", "explosive"}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("got %v want %v", got, want)
	}
}

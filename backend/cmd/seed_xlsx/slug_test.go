package main

import "testing"

func TestSlug(t *testing.T) {
	cases := []struct {
		in, want string
	}{
		{"Barbell Bench Press", "Barbell_Bench_Press"},
		{"DB Lateral Raise", "DB_Lateral_Raise"},
		{"Pull-Up", "Pull-Up"},
		{"Cable Row (Wide Grip)", "Cable_Row_Wide_Grip"},
		{"Squat & Bench Combo", "Squat_and_Bench_Combo"},
		{"  Leading And Trailing  ", "Leading_And_Trailing"},
		{"Multi   Space", "Multi_Space"},
		{"Chin-Up", "Chin-Up"},
		{"Single", "Single"},
		{"Hip Thrust", "Hip_Thrust"},
		{"Romanian Deadlift (RDL)", "Romanian_Deadlift_RDL"},
		{"3/4 Sit-Up", "34_Sit-Up"},
		{"Bench-Press Variant", "Bench-Press_Variant"},
		{"A & B & C", "A_and_B_and_C"},
		{"Just-Hyphens---", "Just-Hyphens---"},
		{"Bulgarian Split Squat", "Bulgarian_Split_Squat"},
	}
	for _, tc := range cases {
		t.Run(tc.in, func(t *testing.T) {
			if got := Slug(tc.in); got != tc.want {
				t.Errorf("Slug(%q) = %q, want %q", tc.in, got, tc.want)
			}
		})
	}
}

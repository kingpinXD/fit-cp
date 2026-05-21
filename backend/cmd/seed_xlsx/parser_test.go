package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const fixturesRoot = "../../data/programmes"

// TestParseProgrammeEssentials4x asserts the parser pulls a sensible row
// count + a known-staple exercise from the 4x Essentials sheet. Skipped
// when the corpus isn't present (CI / fresh checkout).
func TestParseProgrammeEssentials4x(t *testing.T) {
	path := filepath.Join(fixturesRoot, "The Essentials Program", "The Essentials Program 4x.xlsx")
	requireFile(t, path)

	root, _ := filepath.Abs(fixturesRoot)
	abs, _ := filepath.Abs(path)
	meta, rows, err := ParseProgramme(abs, root)
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	if meta.Family != "essentials" {
		t.Errorf("family: want essentials, got %q", meta.Family)
	}
	if meta.DaysPerWeek != 4 {
		t.Errorf("days/week: want 4, got %d", meta.DaysPerWeek)
	}
	if meta.ID != "essentials_4x" {
		t.Errorf("id: want essentials_4x, got %q", meta.ID)
	}
	if len(rows) < 15 {
		t.Errorf("want > 15 exercise rows, got %d", len(rows))
	}
	if !containsExercise(rows, "Romanian Deadlift") {
		var names []string
		for _, r := range rows {
			names = append(names, r.Name)
		}
		t.Errorf("missing 'Romanian Deadlift' in %d rows. Sample: %v", len(rows), names[:min(10, len(names))])
	}
}

func TestParseProgrammePPL4x(t *testing.T) {
	path := filepath.Join(fixturesRoot, "PPL Programs", "ULTIMATE PPL System - X4,X5,X6", "The_Ultimate_Push_Pull_Legs_System_-_4x.xlsx")
	requireFile(t, path)

	root, _ := filepath.Abs(fixturesRoot)
	abs, _ := filepath.Abs(path)
	meta, rows, err := ParseProgramme(abs, root)
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	if meta.Family != "ppl" {
		t.Errorf("family: want ppl, got %q", meta.Family)
	}
	if meta.DaysPerWeek != 4 {
		t.Errorf("days/week: want 4, got %d", meta.DaysPerWeek)
	}
	if len(rows) < 15 {
		t.Errorf("want > 15 exercise rows, got %d", len(rows))
	}
}

func TestDaysPerWeekFromName(t *testing.T) {
	cases := map[string]int{
		"Full Body Program - 4x.xlsx":        4,
		"5-6x - SPREADSHEET.xlsx":            5,
		"The Essentials Program 5x.xlsx":     5,
		"PowerBuilding 3.0.xlsx":             0,
		"POWERBUILDING-6x-Spreadsheet.xlsx":  6,
		"Pure_Bodybuilding_-_Full_Body.xlsx": 0,
	}
	for name, want := range cases {
		t.Run(name, func(t *testing.T) {
			if got := daysPerWeekFromName(name); got != want {
				t.Errorf("daysPerWeekFromName(%q) = %d, want %d", name, got, want)
			}
		})
	}
}

func TestFamilyFromPath(t *testing.T) {
	cases := map[string]string{
		"All Powerbuilding Programs/2.0/4x.xlsx":    "powerbuilding",
		"All Pure Bodybuilding Programs/x.xlsx":     "bodybuilding",
		"PPL Programs/ULTIMATE/4x.xlsx":             "ppl",
		"High Frequency Full Body Program/4x.xlsx":  "fullbody",
		"The Essentials Program/Essentials 2x.xlsx": "essentials",
		"Something Random/foo.xlsx":                 "other",
	}
	for path, want := range cases {
		t.Run(path, func(t *testing.T) {
			if got := familyFromPath(path); got != want {
				t.Errorf("familyFromPath(%q) = %q, want %q", path, got, want)
			}
		})
	}
}

func requireFile(t *testing.T, path string) {
	t.Helper()
	if _, err := os.Stat(path); err != nil {
		t.Skipf("fixture %q not present: %v", path, err)
	}
}

func containsExercise(rows []ExerciseRow, name string) bool {
	for _, r := range rows {
		if strings.EqualFold(r.Name, name) {
			return true
		}
	}
	return false
}

func min(a, b int) int {
	if a < b {
		return a
	}
	return b
}

func TestStripGroupPrefix(t *testing.T) {
	cases := []struct {
		in, want string
	}{
		{"A1. Bench Press", "Bench Press"},
		{"A2. Bent over reverse dumbbell flye", "Bent over reverse dumbbell flye"},
		{"B1: Reverse pec deck", "Reverse pec deck"},
		{"C2) Squat", "Squat"},
		{"A1 - Bench", "Bench"},
		{"A10. Some Exercise", "Some Exercise"},
		{"T-Bar Row", "T-Bar Row"},               // no digit after letter — leave alone
		{"3-Way Lateral Raise", "3-Way Lateral Raise"}, // starts with digit, not letter
		{"Barbell Bench Press", "Barbell Bench Press"},
		{"", ""},
	}
	for _, c := range cases {
		got := stripGroupPrefix(c.in)
		if got != c.want {
			t.Errorf("stripGroupPrefix(%q) = %q, want %q", c.in, got, c.want)
		}
	}
}

package main

import (
	"sort"
	"strings"
)

// TagExercise derives the tag set for an exercise from its display name using
// the heuristic rules documented in the seed plan: one equipment tag, zero+
// muscle tags, exactly one pattern tag. Overrides are a slug -> extra tags
// map, merged in after the heuristics.
//
// The returned slice is deduped and sorted (equipment first, muscles
// alphabetical, pattern last is NOT enforced — overall alphabetical order is
// what the seed pipeline writes to Postgres so search remains deterministic).
func TagExercise(name string, overrides map[string][]string) []string {
	lower := strings.ToLower(name)

	tags := map[string]struct{}{}
	for _, t := range equipmentTags(lower) {
		tags[t] = struct{}{}
	}
	for _, t := range muscleTags(lower) {
		tags[t] = struct{}{}
	}
	tags[patternTag(lower)] = struct{}{}

	if overrides != nil {
		if extra, ok := overrides[Slug(name)]; ok {
			for _, t := range extra {
				if t == "" {
					continue
				}
				tags[t] = struct{}{}
			}
		}
	}

	out := make([]string, 0, len(tags))
	for t := range tags {
		out = append(out, t)
	}
	sort.Strings(out)
	return out
}

// equipmentTags returns exactly one equipment tag. The order of checks
// matters — "machine" must come before the generic fall-through, "smith"
// before "barbell" might be wrong, etc.
func equipmentTags(lower string) []string {
	switch {
	case containsAny(lower, "smith"):
		return []string{"smith"}
	case containsAny(lower, "barbell") || hasToken(lower, "bb"):
		return []string{"barbell"}
	case containsAny(lower, "dumbbell") || hasToken(lower, "db"):
		return []string{"dumbbell"}
	case containsAny(lower, "cable", "pulley"):
		return []string{"cable"}
	case containsAny(lower,
		"machine", "hack squat", "pec deck", "leg press",
		"leg extension", "leg curl", "chest press",
		"shoulder press machine", "lat pulldown",
	):
		return []string{"machine"}
	case containsAny(lower, "kettlebell") || hasToken(lower, "kb"):
		return []string{"kettlebell"}
	case containsAny(lower, "band", "resistance band"):
		return []string{"bands"}
	}
	return []string{"bodyweight"}
}

// muscleTags returns zero+ muscle tags. Order does not matter; rules are
// liberal — "deadlift" intentionally adds three at once.
func muscleTags(lower string) []string {
	tags := map[string]struct{}{}
	add := func(t string) { tags[t] = struct{}{} }

	if containsAny(lower, "bench", "chest", "fly", "pec") {
		add("chest")
	}
	if containsAny(lower, "lat pulldown", "pull-up", "pullup", "chin-up", "chinup") {
		add("lats")
	}
	if containsAny(lower, "row", "back") {
		add("back")
	}
	if containsAny(lower,
		"ohp", "overhead press", "shoulder press",
		"lateral raise", "front raise", "rear delt", "shoulder",
	) {
		add("shoulders")
	}
	if strings.Contains(lower, "curl") &&
		!strings.Contains(lower, "leg curl") &&
		!strings.Contains(lower, "hamstring") {
		add("biceps")
	}
	if containsAny(lower, "tricep", "pushdown", "skullcrusher", "skull crusher", "dip") {
		add("triceps")
	}
	if containsAny(lower,
		"squat", "leg press", "leg extension", "lunge", "quad",
	) {
		add("quads")
	}
	if containsAny(lower,
		"hamstring", "leg curl", "rdl", "romanian deadlift", "good morning",
	) {
		add("hamstrings")
	}
	if containsAny(lower, "glute", "hip thrust") {
		add("glutes")
	}
	if strings.Contains(lower, "calf") {
		add("calves")
	}
	if containsAny(lower, "crunch", "plank", "leg raise", "core") || hasToken(lower, "ab") || hasToken(lower, "abs") {
		add("core")
	}
	if strings.Contains(lower, "deadlift") {
		add("back")
		add("hamstrings")
		add("glutes")
	}
	if strings.Contains(lower, "shrug") {
		add("traps")
	}
	if containsAny(lower, "forearm", "wrist curl") {
		add("forearms")
	}

	out := make([]string, 0, len(tags))
	for t := range tags {
		out = append(out, t)
	}
	return out
}

// patternTag picks compound or isolation. Any of the listed substrings →
// compound; everything else → isolation.
func patternTag(lower string) string {
	compoundCues := []string{
		"bench", "press", "squat", "deadlift", "row",
		"pulldown", "pull-up", "pullup", "chin-up", "chinup",
		"dip", "lunge", "clean", "snatch", "hip thrust", "ohp",
	}
	for _, c := range compoundCues {
		if strings.Contains(lower, c) {
			return "compound"
		}
	}
	return "isolation"
}

func containsAny(s string, needles ...string) bool {
	for _, n := range needles {
		if strings.Contains(s, n) {
			return true
		}
	}
	return false
}

// hasToken checks for a whole-word token like "bb" or "db" rather than a
// substring match so "barbell" doesn't trigger "bb" and "dumbbell" doesn't
// trigger "db". The token may be followed by space, hyphen, or underscore.
func hasToken(s, token string) bool {
	for _, sep := range []string{" ", "-", "_"} {
		if strings.HasPrefix(s, token+sep) || strings.Contains(s, sep+token+sep) || strings.HasSuffix(s, sep+token) {
			return true
		}
	}
	return s == token
}

package main

import (
	"strings"
	"unicode"
)

// Slug turns a human-readable exercise name into a stable catalog id.
// Whitespace collapses to single underscores, `&` becomes "and", and every
// character outside [A-Za-z0-9-] is dropped. Hyphens survive verbatim so
// names like "Pull-Up" stay readable.
//
// ALL-CAPS names are folded to Title Case first so "1-ARM PULLDOWN" and
// "1-Arm Pulldown" hash to the same id. Mixed-case names pass through.
func Slug(name string) string {
	s := strings.TrimSpace(name)
	s = strings.ReplaceAll(s, "&", " and ")
	s = normalizeCase(s)

	var b strings.Builder
	b.Grow(len(s))
	prevSpace := false
	for _, r := range s {
		switch {
		case unicode.IsLetter(r) || unicode.IsDigit(r):
			b.WriteRune(r)
			prevSpace = false
		case r == '-':
			b.WriteRune('-')
			prevSpace = false
		case unicode.IsSpace(r):
			if !prevSpace && b.Len() > 0 {
				b.WriteRune('_')
				prevSpace = true
			}
		}
	}
	return strings.TrimRight(b.String(), "_")
}

// normalizeCase title-cases a name when it contains no lowercase letters
// (i.e. it's fully shouting). Mixed-case input is returned unchanged so we
// don't mangle the casing the spreadsheet author chose.
func normalizeCase(s string) string {
	hasLower := false
	hasUpper := false
	for _, r := range s {
		if unicode.IsLower(r) {
			hasLower = true
		} else if unicode.IsUpper(r) {
			hasUpper = true
		}
	}
	if hasLower || !hasUpper {
		return s
	}
	var b strings.Builder
	b.Grow(len(s))
	atWordStart := true
	for _, r := range s {
		switch {
		case unicode.IsLetter(r):
			if atWordStart {
				b.WriteRune(r)
				atWordStart = false
			} else {
				b.WriteRune(unicode.ToLower(r))
			}
		default:
			b.WriteRune(r)
			atWordStart = true
		}
	}
	return b.String()
}

-- name: SearchExercises :many
-- Filters by an optional tag (exact match against the tags array) and an
-- optional substring on the display name. Used by the search_exercises tool.
SELECT id, name, tags, video_url
FROM exercises
WHERE
  (sqlc.narg('tag')::text          IS NULL OR sqlc.narg('tag')::text = ANY(tags))
  AND (sqlc.narg('name_contains')::text IS NULL OR name ILIKE '%' || sqlc.narg('name_contains')::text || '%')
ORDER BY name
LIMIT sqlc.arg('lim');

-- name: GetExerciseByID :one
SELECT id, name, video_url, tags, created_at, updated_at
FROM exercises
WHERE id = $1;

-- name: ExerciseExistsByIDs :many
SELECT id FROM exercises WHERE id = ANY($1::text[]);

-- name: UpsertExercise :exec
-- Idempotent insert. On conflict, only updates fields when the new value adds
-- information: name stays in sync, video_url fills in when previously NULL,
-- tags merge as a set union.
INSERT INTO exercises (id, name, video_url, tags)
VALUES ($1, $2, $3, $4)
ON CONFLICT (id) DO UPDATE SET
  name       = EXCLUDED.name,
  video_url  = COALESCE(exercises.video_url, EXCLUDED.video_url),
  tags       = ARRAY(SELECT DISTINCT unnest(exercises.tags || EXCLUDED.tags)),
  updated_at = now();

-- name: InsertAlternative :exec
INSERT INTO exercise_alternatives (exercise_id, alternative_id)
VALUES ($1, $2)
ON CONFLICT DO NOTHING;

-- name: ListAlternativesForExercise :many
SELECT alternative_id FROM exercise_alternatives WHERE exercise_id = $1 ORDER BY alternative_id;

-- name: UpsertProgrammeCatalog :exec
INSERT INTO programmes_catalog (id, name, family, days_per_week, source_path)
VALUES ($1, $2, $3, $4, $5)
ON CONFLICT (id) DO UPDATE SET
  name          = EXCLUDED.name,
  family        = EXCLUDED.family,
  days_per_week = EXCLUDED.days_per_week,
  source_path   = EXCLUDED.source_path;

-- name: InsertProgrammeExercise :exec
INSERT INTO programme_exercises (programme_id, exercise_id)
VALUES ($1, $2)
ON CONFLICT DO NOTHING;

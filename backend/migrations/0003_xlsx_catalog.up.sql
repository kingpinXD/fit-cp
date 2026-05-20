DROP TABLE exercise_variants;
DROP TABLE exercise_muscles;
DROP TABLE exercises;

CREATE TABLE exercises (
  id           text PRIMARY KEY,                  -- "Barbell_Bench_Press"
  name         text NOT NULL,
  video_url    text,
  tags         text[] NOT NULL DEFAULT '{}',
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE exercise_alternatives (
  exercise_id     text NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
  alternative_id  text NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
  PRIMARY KEY (exercise_id, alternative_id)
);

CREATE TABLE programmes_catalog (
  id            text PRIMARY KEY,
  name          text NOT NULL,
  family        text NOT NULL,
  days_per_week int,
  source_path   text NOT NULL,
  created_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE programme_exercises (
  programme_id text NOT NULL REFERENCES programmes_catalog(id) ON DELETE CASCADE,
  exercise_id  text NOT NULL REFERENCES exercises(id)          ON DELETE CASCADE,
  PRIMARY KEY (programme_id, exercise_id)
);

CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE INDEX idx_exercises_name_trgm ON exercises USING gin (name gin_trgm_ops);
CREATE INDEX idx_exercises_tags_gin  ON exercises USING gin (tags);

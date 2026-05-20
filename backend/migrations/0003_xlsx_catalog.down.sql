DROP INDEX IF EXISTS idx_exercises_tags_gin;
DROP INDEX IF EXISTS idx_exercises_name_trgm;
DROP TABLE IF EXISTS programme_exercises;
DROP TABLE IF EXISTS programmes_catalog;
DROP TABLE IF EXISTS exercise_alternatives;
DROP TABLE IF EXISTS exercises;

-- Restore 0001_init shape.
CREATE TABLE exercises (
  id           text PRIMARY KEY,
  name         text NOT NULL,
  force        text,
  level        text NOT NULL,
  mechanic     text,
  equipment    text,
  category     text NOT NULL,
  instructions text[] NOT NULL DEFAULT '{}',
  image_urls   text[] NOT NULL DEFAULT '{}',
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE exercise_muscles (
  exercise_id text NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
  muscle      text NOT NULL,
  role        text NOT NULL CHECK (role IN ('primary','secondary')),
  PRIMARY KEY (exercise_id, muscle, role)
);

CREATE INDEX idx_exercises_level         ON exercises(level);
CREATE INDEX idx_exercises_equipment     ON exercises(equipment);
CREATE INDEX idx_exercises_category      ON exercises(category);
CREATE INDEX idx_exercise_muscles_muscle ON exercise_muscles(muscle);

-- Restore 0002_exercise_variants shape.
CREATE TABLE exercise_variants (
  id           bigserial PRIMARY KEY,
  exercise_id  text NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
  variant_name text NOT NULL,
  description  text,
  source       text NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT now(),
  UNIQUE (exercise_id, variant_name)
);

CREATE INDEX idx_exercise_variants_name_trgm ON exercise_variants USING gin (variant_name gin_trgm_ops);
CREATE INDEX idx_exercise_variants_source    ON exercise_variants(source);
CREATE INDEX idx_exercises_name_trgm         ON exercises          USING gin (name         gin_trgm_ops);

-- Migration 001: SEND reference tables and student profile link
-- SEN Type Codes per N00166 (England)

-- ── send_categories ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS send_categories (
  id          SERIAL PRIMARY KEY,
  name        VARCHAR(100) NOT NULL UNIQUE,
  created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- ── send_conditions ───────────────────────────────────────────────────────────
-- Official SEN type codes (N00166).  code is the statutory 3–4 char identifier.
CREATE TABLE IF NOT EXISTS send_conditions (
  id           SERIAL PRIMARY KEY,
  code         VARCHAR(10)  NOT NULL UNIQUE,  -- e.g. ASD, SLCN, SEMH
  description  VARCHAR(200) NOT NULL,
  category_id  INTEGER      NOT NULL REFERENCES send_categories(id),
  notes        TEXT,                           -- supplementary guidance
  created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_send_conditions_category
  ON send_conditions(category_id);

-- student_send_conditions is created in 005_students.sql after the students table.

-- Migration 007: lessons and lesson_resources
-- lesson_content holds the teacher's undifferentiated lesson (optional context for AI).
-- Teacher-uploaded resources stored in lesson_resources (replaces former resources table).

-- ── lessons ───────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS lessons (
  id                  UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id           UUID        NOT NULL REFERENCES schools(id)   ON DELETE CASCADE,
  student_id          UUID        NOT NULL REFERENCES students(id)  ON DELETE CASCADE,
  class_id            UUID        REFERENCES classes(id) ON DELETE SET NULL,
  subject             VARCHAR(100) NOT NULL,
  key_stage           VARCHAR(5)   NOT NULL,
  curriculum_objective TEXT,
  context_notes        TEXT,
  lesson_content       TEXT,       -- teacher's undifferentiated lesson; AI context
  created_by          UUID        REFERENCES users(id) ON DELETE SET NULL,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_lessons_school   ON lessons(school_id);
CREATE INDEX IF NOT EXISTS idx_lessons_student  ON lessons(student_id);
CREATE INDEX IF NOT EXISTS idx_lessons_class    ON lessons(class_id);

-- ── lesson_resources (teacher-uploaded) ──────────────────────────────────────
CREATE TABLE IF NOT EXISTS lesson_resources (
  id            UUID                PRIMARY KEY DEFAULT gen_random_uuid(),
  lesson_id     UUID                NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
  school_id     UUID                NOT NULL REFERENCES schools(id) ON DELETE CASCADE,
  resource_type lesson_resource_type NOT NULL,
  content_text  TEXT,
  storage_url   VARCHAR(500),
  created_at    TIMESTAMPTZ         NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_lesson_resources_lesson ON lesson_resources(lesson_id);

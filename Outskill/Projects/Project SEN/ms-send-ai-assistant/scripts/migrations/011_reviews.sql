-- Migration 011: reviews
-- Lesson observation notes linked to both a lesson and the active APDR cycle.
-- n8n Workflow 6 reads reviews.notes (via apdr_plan_id) when generating do_notes_draft.

CREATE TABLE IF NOT EXISTS reviews (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id   UUID        NOT NULL REFERENCES students(id)  ON DELETE CASCADE,
  school_id    UUID        NOT NULL REFERENCES schools(id)   ON DELETE CASCADE,
  lesson_id    UUID        REFERENCES lessons(id)   ON DELETE SET NULL,
  apdr_plan_id UUID        REFERENCES apdr_plans(id) ON DELETE SET NULL,
  review_date  DATE        NOT NULL DEFAULT CURRENT_DATE,
  notes        TEXT,
  created_by   UUID        REFERENCES users(id) ON DELETE SET NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_reviews_student  ON reviews(student_id);
CREATE INDEX IF NOT EXISTS idx_reviews_apdr     ON reviews(apdr_plan_id);
CREATE INDEX IF NOT EXISTS idx_reviews_lesson   ON reviews(lesson_id);

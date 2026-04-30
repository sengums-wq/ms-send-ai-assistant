-- Migration 009: support_cards
-- AI-generated (GPT-5 mini). Requires teacher/SENCO approval before
-- TAs or Trusted Adults can view. Content stored as plain TEXT.

CREATE TABLE IF NOT EXISTS support_cards (
  id           UUID              PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id   UUID              NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  school_id    UUID              NOT NULL REFERENCES schools(id)  ON DELETE CASCADE,
  version      INTEGER           NOT NULL DEFAULT 1,
  version_at   TIMESTAMPTZ       NOT NULL DEFAULT NOW(),
  content_text TEXT              NOT NULL,
  status       ai_content_status NOT NULL DEFAULT 'draft',
  reviewed_by  UUID              REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at  TIMESTAMPTZ,
  created_at   TIMESTAMPTZ       NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_support_cards_student ON support_cards(student_id);
CREATE INDEX IF NOT EXISTS idx_support_cards_school  ON support_cards(school_id);

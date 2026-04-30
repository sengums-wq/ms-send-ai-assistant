-- Migration 012: evidence_summaries
-- AI-generated summaries (GPT-5 full). Reads from apdr_plans.
-- Used for Evidence Pack Export (n8n Workflow 1) and EHCP Referral Bundle (Workflow 2).

CREATE TABLE IF NOT EXISTS evidence_summaries (
  id            UUID                  PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id    UUID                  NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  school_id     UUID                  NOT NULL REFERENCES schools(id)  ON DELETE CASCADE,
  summary_type  evidence_summary_type NOT NULL,
  content_text  TEXT                  NOT NULL,
  generated_at  TIMESTAMPTZ           NOT NULL DEFAULT NOW(),
  reviewed_by   UUID                  REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at   TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_evidence_summaries_student ON evidence_summaries(student_id);
CREATE INDEX IF NOT EXISTS idx_evidence_summaries_school  ON evidence_summaries(school_id);

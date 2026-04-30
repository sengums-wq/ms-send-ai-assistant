-- Migration 010: apdr_plans
-- Each APDR cycle is a separate versioned record (unlimited cycles).
-- pg_cron transitions status to pending_review when review_due_date - today <= 14.
-- do_notes_draft is populated by n8n Workflow 6 (GPT-5 mini).

CREATE TABLE IF NOT EXISTS apdr_plans (
  id               UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id       UUID        NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  school_id        UUID        NOT NULL REFERENCES schools(id)  ON DELETE CASCADE,
  cycle_number     INTEGER     NOT NULL,
  cycle_date       DATE        NOT NULL DEFAULT CURRENT_DATE,
  assess_notes     TEXT,
  plan_notes       TEXT,
  do_notes         TEXT,
  do_notes_draft   TEXT,       -- AI-generated draft; CT/TA/SENCO edit to produce do_notes
  review_notes     TEXT,
  outcomes         TEXT,
  review_due_date  DATE,
  status           apdr_status NOT NULL DEFAULT 'draft',
  created_by       UUID        REFERENCES users(id) ON DELETE SET NULL,
  version          INTEGER     NOT NULL DEFAULT 1,
  version_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (student_id, cycle_number)
);

CREATE INDEX IF NOT EXISTS idx_apdr_plans_student ON apdr_plans(student_id);
CREATE INDEX IF NOT EXISTS idx_apdr_plans_school  ON apdr_plans(school_id);
CREATE INDEX IF NOT EXISTS idx_apdr_plans_status  ON apdr_plans(status);
-- Supports pg_cron nightly pending_review transition query
CREATE INDEX IF NOT EXISTS idx_apdr_plans_review_due
  ON apdr_plans(review_due_date) WHERE status IN ('active', 'pending_review');

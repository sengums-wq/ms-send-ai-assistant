-- Migration 005: students, student_records, and student_send_conditions
--
-- PII ARCHITECTURE (critical):
--   student_records  — real name, DOB, parent/carer details. Strictest RLS.
--                      No Admin or Super Admin access.
--   students         — all non-PII operational data including 34 Group A
--                      content fields, SEND clinical data, EHCP fields.
--   Name NEVER leaves the system: no LLM prompts, no exports.

-- ── students ──────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS students (
  id                           UUID          PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id                    UUID          NOT NULL REFERENCES schools(id)  ON DELETE CASCADE,
  class_id                     UUID          REFERENCES classes(id) ON DELETE SET NULL,

  -- identity (non-PII)
  student_reference            VARCHAR(20)   NOT NULL UNIQUE,  -- system-generated, used in LLM prompts
  year_group                   VARCHAR(10)   NOT NULL,
  key_stage                    VARCHAR(5)    NOT NULL,

  -- SEND clinical data (structured JSONB)
  -- send_categories: array of category names, e.g. ["Communication & Interaction"]
  -- These reference send_categories.name; student_send_conditions holds the per-condition FK link.
  send_categories              JSONB         NOT NULL DEFAULT '[]',
  -- diagnoses: [{code, description, severity, status, diagnosed_at, notes}]
  diagnoses                    JSONB         NOT NULL DEFAULT '[]',
  -- pending_assessments: [{type, requested_at, status, notes}]
  pending_assessments          JSONB         NOT NULL DEFAULT '[]',

  -- plan / APDR tracking
  plan_cycle_number            INTEGER       NOT NULL DEFAULT 0,
  plan_status                  plan_status   NOT NULL DEFAULT 'draft',
  sen_status                   sen_status      NOT NULL DEFAULT 'N',

  -- EHCP
  ehcp_referral_triggered_at   TIMESTAMPTZ,
  ehcp_referral_triggered_by   UUID          REFERENCES users(id) ON DELETE SET NULL,
  ehcp_review_status           ehcp_review_status NOT NULL DEFAULT 'not_triggered',
  ehcp_review_date             DATE,

  -- ── Group A content fields (snapshotted to passport at generation) ──
  -- Communication, Medication, Behaviour/Safety, Routines → students_send_baseline (migration 015)
  -- Personal, Sensory, Learning                          → students_send_lesson    (migration 015)

  -- Home / emergency
  emergency_contact_roles      TEXT[]        NOT NULL DEFAULT '{}',
  home_school_communication_channel TEXT,

  -- Versioning
  version                      INTEGER       NOT NULL DEFAULT 1,
  version_at                   TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
  created_at                   TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_students_school    ON students(school_id);
CREATE INDEX IF NOT EXISTS idx_students_class     ON students(class_id);
CREATE INDEX IF NOT EXISTS idx_students_reference ON students(student_reference);
CREATE INDEX IF NOT EXISTS idx_students_status    ON students(plan_status);

-- ── student_records (PII vault) ───────────────────────────────────────────────
-- Strictest RLS: SENCO, CT, and TA only. Never accessible to Admin / Super Admin.
CREATE TABLE IF NOT EXISTS student_records (
  id                           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id                    UUID        NOT NULL REFERENCES schools(id)   ON DELETE CASCADE,
  student_id                   UUID        NOT NULL REFERENCES students(id)  ON DELETE CASCADE UNIQUE,
  source_student_id            VARCHAR(20),
  full_name                    VARCHAR(200) NOT NULL,
  date_of_birth                DATE        NOT NULL,
  parent_1_name                VARCHAR(200),
  parent_1_contact             VARCHAR(100),
  parent_1_preferred_channel   VARCHAR(50),
  updated_at                   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_student_records_school   ON student_records(school_id);
CREATE INDEX IF NOT EXISTS idx_student_records_student  ON student_records(student_id);

-- ── student_send_conditions ───────────────────────────────────────────────────
-- Normalised link from student to specific N00166 condition codes.
-- Complements students.send_categories JSONB (denormalised snapshot used in LLM prompts).
CREATE TABLE IF NOT EXISTS student_send_conditions (
  id               SERIAL      PRIMARY KEY,
  student_id       UUID        NOT NULL REFERENCES students(id)       ON DELETE CASCADE,
  condition_id     INTEGER     NOT NULL REFERENCES send_conditions(id),
  identified_date  DATE,
  notes            TEXT,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (student_id, condition_id)
);

CREATE INDEX IF NOT EXISTS idx_student_send_conditions_student
  ON student_send_conditions(student_id);

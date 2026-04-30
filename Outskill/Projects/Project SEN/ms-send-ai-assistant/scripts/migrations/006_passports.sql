-- Migration 006: passports
-- A passport snapshots all 34 Group A content fields + clinical data at
-- generation time. Aligned to SEND CoP 2015 §6.65 (8 sections).
-- One active passport per student at any time.

CREATE TABLE IF NOT EXISTS passports (
  id                              UUID           PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id                      UUID           NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  school_id                       UUID           NOT NULL REFERENCES schools(id)  ON DELETE CASCADE,
  version                         INTEGER        NOT NULL DEFAULT 1,
  version_at                      TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
  status                          passport_status NOT NULL DEFAULT 'generated',

  -- ── Clinical data snapshots ───────────────────────────────────────────────
  send_categories_snapshot        JSONB          NOT NULL DEFAULT '[]',
  diagnoses_snapshot              JSONB          NOT NULL DEFAULT '[]',
  pending_assessments_snapshot    JSONB          NOT NULL DEFAULT '[]',
  medication_snapshot             TEXT,

  -- ── Group A content field snapshots (34 fields) ───────────────────────────
  communication_critical_note     TEXT,
  medication                      TEXT,
  wristband_system                JSONB,
  accepted_response_methods       TEXT[]         NOT NULL DEFAULT '{}',
  communication_tools_on_desk     TEXT[]         NOT NULL DEFAULT '{}',
  aac_tools                       TEXT[]         NOT NULL DEFAULT '{}',
  processing_time_seconds         INTEGER,
  de_escalation_steps             TEXT[]         NOT NULL DEFAULT '{}',
  physical_intervention_permitted BOOLEAN        NOT NULL DEFAULT FALSE,
  safe_adult_contact_order        TEXT[]         NOT NULL DEFAULT '{}',
  restorative_method              TEXT,
  restorative_wait_time_minutes   INTEGER,
  early_warning_signs             TEXT[]         NOT NULL DEFAULT '{}',
  interests                       TEXT[]         NOT NULL DEFAULT '{}',
  motivators                      TEXT[]         NOT NULL DEFAULT '{}',
  strengths                       TEXT[]         NOT NULL DEFAULT '{}',
  aspirations                     TEXT[]         NOT NULL DEFAULT '{}',
  safe_adults                     TEXT[]         NOT NULL DEFAULT '{}',
  adults_to_avoid                 TEXT[]         NOT NULL DEFAULT '{}',
  sensory_tools_on_desk           TEXT[]         NOT NULL DEFAULT '{}',
  self_selection_rule             TEXT,
  lesson_non_negotiables          TEXT[]         NOT NULL DEFAULT '{}',
  heavy_work_activities           TEXT[]         NOT NULL DEFAULT '{}',
  heavy_work_frequency            TEXT,
  arrival_protocol                TEXT,
  carpet_transition_steps         TEXT,
  pre_break_routine               TEXT,
  reentry_process                 TEXT,
  end_of_day_checkin              TEXT,
  accepted_output_formats         TEXT[]         NOT NULL DEFAULT '{}',
  scaffold_types                  TEXT[]         NOT NULL DEFAULT '{}',
  task_max_steps                  INTEGER,
  timer_type                      TEXT,
  emergency_contact_roles         TEXT[]         NOT NULL DEFAULT '{}',
  home_school_communication_channel TEXT,

  -- ── Class Teacher review ──────────────────────────────────────────────────
  class_teacher_reviewed_by       UUID           REFERENCES users(id) ON DELETE SET NULL,
  class_teacher_reviewed_at       TIMESTAMPTZ,
  class_teacher_review_notes      TEXT,

  -- ── Parent / carer sign-off (recorded in-app — not a gate) ───────────────
  parent_carer_signoff_recorded_by UUID          REFERENCES users(id) ON DELETE SET NULL,
  parent_carer_name               VARCHAR(200),
  parent_carer_confirmation_date  DATE,
  parent_carer_contact_notes      TEXT,

  -- ── Authorship ────────────────────────────────────────────────────────────
  created_by                      UUID           REFERENCES users(id) ON DELETE SET NULL,
  created_at                      TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_passports_student ON passports(student_id);
CREATE INDEX IF NOT EXISTS idx_passports_school  ON passports(school_id);
CREATE INDEX IF NOT EXISTS idx_passports_status  ON passports(status);

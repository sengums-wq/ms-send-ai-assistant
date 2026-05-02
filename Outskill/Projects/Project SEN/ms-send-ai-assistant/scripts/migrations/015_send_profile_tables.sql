-- Migration 015: students_send_baseline and students_send_lesson
--
-- Both tables are 1-to-1 with students (UNIQUE on student_id).
-- Fields are live-editable on the student profile screen and snapshotted
-- to passports at generation time.
--
-- students_send_baseline — Communication, Medication, Behaviour / Safety
-- students_send_lesson   — Personal (identity), Sensory, Learning

-- ── students_send_baseline ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS students_send_baseline (
  id                               UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id                       UUID        NOT NULL REFERENCES students(id)  ON DELETE CASCADE UNIQUE,
  school_id                        UUID        NOT NULL REFERENCES schools(id)   ON DELETE CASCADE,

  -- Communication
  communication_critical_note      TEXT,
  accepted_response_methods        TEXT[]      NOT NULL DEFAULT '{}',
  communication_tools_on_desk      TEXT[]      NOT NULL DEFAULT '{}',
  wristband_system                 JSONB,                  -- {colour, meaning}
  aac_tools                        TEXT[]      NOT NULL DEFAULT '{}',
  processing_time_seconds          INTEGER,

  -- Medication (critical — flagged on profile screen if blank)
  medication                       TEXT,

  -- Behaviour / Safety
  de_escalation_steps              TEXT[]      NOT NULL DEFAULT '{}',
  physical_intervention_permitted  BOOLEAN     NOT NULL DEFAULT FALSE,
  safe_adult_contact_order         TEXT[]      NOT NULL DEFAULT '{}',
  restorative_method               TEXT,
  restorative_wait_time_minutes    INTEGER,
  early_warning_signs              TEXT[]      NOT NULL DEFAULT '{}',
  safe_adults                      TEXT[]      NOT NULL DEFAULT '{}',  -- role labels only, no PII
  adults_to_avoid                  TEXT[]      NOT NULL DEFAULT '{}',  -- role labels only, no PII

  -- Routines / transitions
  arrival_protocol                 TEXT,
  carpet_transition_steps          TEXT,
  pre_break_routine                TEXT,
  reentry_process                  TEXT,
  end_of_day_checkin               TEXT,

  updated_at                       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_send_baseline_student ON students_send_baseline(student_id);
CREATE INDEX IF NOT EXISTS idx_send_baseline_school  ON students_send_baseline(school_id);

-- ── students_send_lesson ──────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS students_send_lesson (
  id                               UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id                       UUID        NOT NULL REFERENCES students(id)  ON DELETE CASCADE UNIQUE,
  school_id                        UUID        NOT NULL REFERENCES schools(id)   ON DELETE CASCADE,

  -- Personal / identity
  interests                        TEXT[]      NOT NULL DEFAULT '{}',
  motivators                       TEXT[]      NOT NULL DEFAULT '{}',
  strengths                        TEXT[]      NOT NULL DEFAULT '{}',
  aspirations                      TEXT[]      NOT NULL DEFAULT '{}',

  -- Sensory
  sensory_tools_on_desk            TEXT[]      NOT NULL DEFAULT '{}',
  self_selection_rule              TEXT,

  -- Learning / lesson delivery
  lesson_non_negotiables           TEXT[]      NOT NULL DEFAULT '{}',
  heavy_work_activities            TEXT[]      NOT NULL DEFAULT '{}',
  heavy_work_frequency             TEXT,

  -- Output / scaffolding
  accepted_output_formats          TEXT[]      NOT NULL DEFAULT '{}',
  scaffold_types                   TEXT[]      NOT NULL DEFAULT '{}',
  task_max_steps                   INTEGER,
  timer_type                       TEXT,

  updated_at                       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_send_lesson_student ON students_send_lesson(student_id);
CREATE INDEX IF NOT EXISTS idx_send_lesson_school  ON students_send_lesson(school_id);

-- Migration 013: audit_log and pupil_imports
-- audit_log is append-only; written exclusively by the audit_writer DB role.
-- student_id is intentionally not an FK — audit records must survive student deletion.

-- ── audit_log ─────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS audit_log (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  event_type   VARCHAR(100) NOT NULL,
  actor_user_id UUID       REFERENCES users(id) ON DELETE SET NULL,
  school_id    UUID        REFERENCES schools(id) ON DELETE SET NULL,
  student_id   UUID,                     -- intentional: no FK (tombstone-safe)
  object_type  VARCHAR(50),
  object_id    UUID,
  diff_json    JSONB,
  event_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_audit_log_school    ON audit_log(school_id);
CREATE INDEX IF NOT EXISTS idx_audit_log_student   ON audit_log(student_id);
CREATE INDEX IF NOT EXISTS idx_audit_log_event_at  ON audit_log(event_at DESC);

-- ── pupil_imports ─────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS pupil_imports (
  id          UUID          PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID          NOT NULL REFERENCES schools(id) ON DELETE CASCADE,
  import_type import_type   NOT NULL,
  status      import_status NOT NULL DEFAULT 'pending',
  error_log   JSONB,
  imported_by UUID          REFERENCES users(id) ON DELETE SET NULL,
  imported_at TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_pupil_imports_school ON pupil_imports(school_id);

-- Migration 003: users and classes
-- users mirrors Supabase Auth (auth.users) — extended profile.
-- classes depends on schools and users (lead_teacher_id).

-- ── users ─────────────────────────────────────────────────────────────────────
-- id matches auth.users.id so RLS policies can join via auth.uid().
CREATE TABLE IF NOT EXISTS users (
  id         UUID         PRIMARY KEY,  -- FK to auth.users.id (managed by Supabase Auth)
  school_id  UUID         NOT NULL REFERENCES schools(id) ON DELETE CASCADE,
  full_name  VARCHAR(200) NOT NULL,
  email      VARCHAR(254) NOT NULL,
  created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_users_school ON users(school_id);

-- ── classes ───────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS classes (
  id               UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id        UUID        NOT NULL REFERENCES schools(id) ON DELETE CASCADE,
  name             VARCHAR(100) NOT NULL,
  year_group       VARCHAR(10)  NOT NULL,
  academic_year    VARCHAR(9)   NOT NULL,  -- e.g. 2024/2025
  lead_teacher_id  UUID         REFERENCES users(id) ON DELETE SET NULL,
  created_at       TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_classes_school ON classes(school_id);

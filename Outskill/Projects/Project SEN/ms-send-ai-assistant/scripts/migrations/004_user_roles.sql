-- Migration 004: user_roles
-- A user may hold different roles per school and optionally per class.
-- SENCO / Admin roles have school scope (class_id NULL).
-- CT / TA / Trusted Adult / Cover Teacher are class-scoped.

CREATE TABLE IF NOT EXISTS user_roles (
  id         UUID      PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    UUID      NOT NULL REFERENCES users(id)   ON DELETE CASCADE,
  school_id  UUID      NOT NULL REFERENCES schools(id) ON DELETE CASCADE,
  role       user_role NOT NULL,
  class_id   UUID      REFERENCES classes(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, school_id, role, class_id)
);

CREATE INDEX IF NOT EXISTS idx_user_roles_user   ON user_roles(user_id);
CREATE INDEX IF NOT EXISTS idx_user_roles_school ON user_roles(school_id);
CREATE INDEX IF NOT EXISTS idx_user_roles_class  ON user_roles(class_id);

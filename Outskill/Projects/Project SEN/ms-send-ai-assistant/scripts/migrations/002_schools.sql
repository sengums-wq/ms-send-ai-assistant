-- Migration 002: schools
-- Foundation table — no FK dependencies.

CREATE TABLE IF NOT EXISTS schools (
  id              UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  name            VARCHAR(200) NOT NULL,
  urn             VARCHAR(20)  NOT NULL UNIQUE,  -- Unique Reference Number (DfE)
  local_authority VARCHAR(100),
  created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

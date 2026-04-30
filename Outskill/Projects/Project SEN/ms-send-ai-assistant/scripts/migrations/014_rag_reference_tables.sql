-- Migration 014: RAG / reference tables
-- Requires pgvector extension (enabled in Supabase by default).
--
-- PROMPT INJECTION DESIGN
-- reference_send_prompt_context holds one row per (condition_code, severity).
-- At lesson generation time the thin API layer queries this table for every
-- entry in students.diagnoses[] and assembles one SendPromptContext block per
-- diagnosis, which is injected into the LLM prompt before differentiation begins.
--
-- Why condition_code+severity, not category+severity?
--   • Conditions within the same category have fundamentally different barriers,
--     sensory needs, and scaffolding (e.g. HI vs PD are both Sensory & Physical
--     but share almost nothing in terms of classroom adaptation).
--   • students.diagnoses[] already stores {code, severity} per diagnosis, so
--     the lookup is a direct match — no category translation step needed.
--   • Conditions with implied severity (MLD=moderate, SLD=severe, PMLD=profound)
--     carry a single row; no redundant entries required.
--
-- differentiated_lessons.rag_chunk_ids[] stores doc_chunks.id values used at
-- generation time as a denormalised audit trail.

CREATE EXTENSION IF NOT EXISTS vector;

-- ── doc_chunks (SEND guidance corpus + 5-part lesson skeleton) ───────────────
CREATE TABLE IF NOT EXISTS doc_chunks (
  id          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
  source_name VARCHAR(200) NOT NULL,   -- e.g. "SEND CoP 2015 §6.65", "5-part lesson skeleton"
  section     VARCHAR(200),
  content     TEXT         NOT NULL,
  embedding   vector(1536),            -- OpenAI text-embedding-3-small dimensions
  created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- ivfflat index for approximate nearest-neighbour cosine search
CREATE INDEX IF NOT EXISTS idx_doc_chunks_embedding
  ON doc_chunks USING ivfflat (embedding vector_cosine_ops);

-- ── reference_send_prompt_context ────────────────────────────────────────────
-- One row per (condition_code, severity) combination.
-- barriers and sensory_requirements are TEXT[] — plain string arrays.
-- scaffolding_strategies is JSONB: [{strategy TEXT, modality TEXT|null}]
--   modality values: 'text' | 'text_image' | 'audio' | null (null = all modalities)
CREATE TABLE IF NOT EXISTS reference_send_prompt_context (
  id                     SERIAL         PRIMARY KEY,
  condition_code         VARCHAR(10)    NOT NULL REFERENCES send_conditions(code),
  severity               severity_level NOT NULL,
  barriers               TEXT[]         NOT NULL DEFAULT '{}',
  sensory_requirements   TEXT[]         NOT NULL DEFAULT '{}',
  scaffolding_strategies JSONB          NOT NULL DEFAULT '[]',
  created_at             TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
  UNIQUE (condition_code, severity)
);

CREATE INDEX IF NOT EXISTS idx_send_prompt_ctx_code_sev
  ON reference_send_prompt_context(condition_code, severity);

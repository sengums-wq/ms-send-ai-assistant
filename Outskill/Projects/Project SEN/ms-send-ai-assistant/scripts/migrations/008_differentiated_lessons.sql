-- Migration 008: differentiated_lessons and differentiated_lesson_resources
-- AI-generated differentiated content. No AI content is visible to TAs
-- or students without explicit teacher approval (status = approved).
-- AI resources stored in differentiated_lesson_resources.

-- ── differentiated_lessons ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS differentiated_lessons (
  id            UUID             PRIMARY KEY DEFAULT gen_random_uuid(),
  lesson_id     UUID             NOT NULL REFERENCES lessons(id)  ON DELETE CASCADE,
  school_id     UUID             NOT NULL REFERENCES schools(id)  ON DELETE CASCADE,
  student_id    UUID             NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  version       INTEGER          NOT NULL DEFAULT 1,
  version_at    TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
  modality      lesson_modality  NOT NULL,
  -- rag_chunk_ids: denormalised audit array of doc_chunks.id used at generation
  rag_chunk_ids UUID[]           NOT NULL DEFAULT '{}',
  status        ai_content_status NOT NULL DEFAULT 'draft',
  reviewed_by   UUID             REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at   TIMESTAMPTZ,
  created_at    TIMESTAMPTZ      NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_diff_lessons_lesson  ON differentiated_lessons(lesson_id);
CREATE INDEX IF NOT EXISTS idx_diff_lessons_student ON differentiated_lessons(student_id);
CREATE INDEX IF NOT EXISTS idx_diff_lessons_school  ON differentiated_lessons(school_id);

-- ── differentiated_lesson_resources (AI-generated) ───────────────────────────
CREATE TABLE IF NOT EXISTS differentiated_lesson_resources (
  id                       UUID             PRIMARY KEY DEFAULT gen_random_uuid(),
  differentiated_lesson_id UUID             NOT NULL REFERENCES differentiated_lessons(id) ON DELETE CASCADE,
  school_id                UUID             NOT NULL REFERENCES schools(id) ON DELETE CASCADE,
  resource_type            dl_resource_type NOT NULL,
  content_text             TEXT,
  storage_url              VARCHAR(500),    -- for generated images / audio
  created_at               TIMESTAMPTZ      NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_dl_resources_lesson
  ON differentiated_lesson_resources(differentiated_lesson_id);

-- Migration 000: PostgreSQL enum types
-- Run before all other migrations.

-- Staff roles within a school
CREATE TYPE user_role AS ENUM (
  'senco',
  'class_teacher',
  'ta',
  'trusted_adult',
  'cover_teacher'
);

-- Student profile / APDR workflow status
CREATE TYPE plan_status AS ENUM (
  'draft',
  'in_progress',
  'pending_review',
  'accepted',
  'ehcp_referral'
);

-- SEN status: E = EHCP Plan, K = SEN Support, N = No SEND
CREATE TYPE sen_status AS ENUM (
  'E',
  'K',
  'N'
);

-- EHCP process tracking
CREATE TYPE ehcp_review_status AS ENUM (
  'not_triggered',
  'pending',
  'submitted',
  'in_progress',
  'completed'
);

-- Passport lifecycle
CREATE TYPE passport_status AS ENUM (
  'generated',
  'class_teacher_reviewed',
  'active',
  'archived'
);

-- Teacher-uploaded lesson resources
CREATE TYPE lesson_resource_type AS ENUM (
  'text',
  'uploaded_document',
  'uploaded_image',
  'uploaded_figure'
);

-- AI differentiated lesson modality
CREATE TYPE lesson_modality AS ENUM (
  'text',
  'text_image',
  'audio'
);

-- AI-generated content approval state (lessons and support cards)
CREATE TYPE ai_content_status AS ENUM (
  'draft',
  'approved'
);

-- AI differentiated lesson resource types
CREATE TYPE dl_resource_type AS ENUM (
  'text',
  'image_prompt',
  'audio_script'
);

-- APDR cycle status
CREATE TYPE apdr_status AS ENUM (
  'draft',
  'active',
  'pending_review',
  'under_review',
  'closed'
);

-- Evidence summary type
CREATE TYPE evidence_summary_type AS ENUM (
  'cycle_summary',
  'ehcp_bundle',
  'general'
);

-- Pupil import batch
CREATE TYPE import_type AS ENUM (
  'csv',
  'manual'
);

CREATE TYPE import_status AS ENUM (
  'pending',
  'processing',
  'completed',
  'failed'
);

-- Severity of a student's SEND condition.
-- Used in students.diagnoses[] JSONB and as the key axis in reference_send_prompt_context.
-- MLD is always moderate, SLD always severe, PMLD always profound by clinical definition.
CREATE TYPE severity_level AS ENUM (
  'mild',
  'moderate',
  'severe',
  'profound'
);

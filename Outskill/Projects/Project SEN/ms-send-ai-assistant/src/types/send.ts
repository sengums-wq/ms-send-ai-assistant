// SEN Type Codes (N00166 — England)

export type SendCategoryName =
  | 'Communication & Interaction'
  | 'Sensory & Physical'
  | 'Cognition & Learning'
  | 'Social, Emotional & Mental Health'
  | 'Other';

export type SendConditionCode =
  | 'ASD'   // Autistic Spectrum Disorder
  | 'SLCN'  // Speech, Language & Communication Needs
  | 'HI'    // Hearing Impairment
  | 'VI'    // Visual Impairment
  | 'MSI'   // Multi-Sensory Impairment (Deafblind)
  | 'PD'    // Physical Disability
  | 'MLD'   // Moderate Learning Difficulty
  | 'SLD'   // Severe Learning Difficulty
  | 'PMLD'  // Profound & Multiple Learning Difficulty
  | 'SpLD'  // Specific Learning Difficulty (dyslexia, dyspraxia, dyscalculia)
  | 'SEMH'  // Social, Emotional & Mental Health (ADHD, attachment, anxiety)
  | 'OTH'   // Other Difficulty / Disability
  | 'NSA';  // Not Specified (use where type not yet determined)

// Mirrors the severity_level PostgreSQL enum in 000_enums.sql.
// MLD = moderate, SLD = severe, PMLD = profound by clinical definition.
export type SeverityLevel = 'mild' | 'moderate' | 'severe' | 'profound';

// ── Reference table row types ─────────────────────────────────────────────────

export interface SendCategory {
  id: number;
  name: SendCategoryName;
  created_at: string;
}

export interface SendCondition {
  id: number;
  code: SendConditionCode;
  description: string;
  category_id: number;
  notes: string | null;
  created_at: string;
  category?: SendCategory;
}

export interface StudentSendCondition {
  id: number;
  student_id: string;
  condition_id: number;
  identified_date: string | null;
  notes: string | null;
  created_at: string;
  condition?: SendCondition;
}

// ── Prompt-injection reference table ─────────────────────────────────────────
// reference_send_prompt_context: one row per (condition_code, severity).
// The thin API layer queries by (code, severity) for each entry in
// students.diagnoses[], then injects the assembled context into the LLM prompt.

// Single entry in the scaffolding_strategies JSONB array.
// modality null = strategy applies to all lesson modalities.
export interface ScaffoldingStrategyEntry {
  strategy: string;
  modality: 'text' | 'text_image' | 'audio' | null;
}

// DB row shape for reference_send_prompt_context.
export interface SendPromptContextRow {
  id: number;
  condition_code: SendConditionCode;
  severity: SeverityLevel;
  barriers: string[];
  sensory_requirements: string[];
  scaffolding_strategies: ScaffoldingStrategyEntry[];
  created_at: string;
  condition?: SendCondition;
}

// Assembled payload passed to the LLM prompt builder.
// One block per diagnosis entry in students.diagnoses[].
export interface SendPromptContext {
  condition_code: SendConditionCode;
  condition_description: string;
  severity: SeverityLevel;
  barriers: string[];
  sensory_requirements: string[];
  scaffolding_strategies: ScaffoldingStrategyEntry[];
}

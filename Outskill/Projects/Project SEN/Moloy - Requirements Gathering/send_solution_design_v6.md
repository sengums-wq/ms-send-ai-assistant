# Solution Design Document: SEND Teacher Support MVP

*Version 9.0  ·  May 2026  ·  DRAFT*

# 1. Solution Overview

This document is the authoritative solution design for the SEND Teacher Support MVP. It incorporates all design decisions made through iterative requirements review sessions up to April 2026.

The product is England-first, teacher-first: it helps mainstream school staff understand the learner, plan differentiated lessons, generate multi-modal resources, support TAs and trusted adults, and produce minimal evidence for SEND support and review.

Confirmed technology stack:

- Frontend: Next.js (App Router, TypeScript).

- Backend / data layer: Supabase (PostgreSQL + Auth + Storage).

- Thin API Layer: lightweight service for input validation, PII anonymisation, prompt construction, and AI routing.

- Workflow orchestration: n8n (6 event-driven workflows — no cron reminders).

- AI Agent: OpenAI GPT-5. Model tier varies per operation (see Section 11).

- RAG layer: pgvector in Supabase over indexed SEND guidance corpus including pinned best-practice documents.

- Content moderation: OpenAI Moderation API (free).

# 2. Core Pillars

| Pillar | Technology / Approach |
| --- | --- |
| Data layer | Supabase (PostgreSQL + Auth + Storage) |
| PII vault | Separate student_records entity — strictest RLS; never reaches LLM |
| Thin API Layer | Input sanitisation, PII anonymisation, prompt construction, AI routing |
| Workflow orchestration | n8n — event-driven only (6 workflows) |
| AI Agent | OpenAI GPT-5 (tier per operation) |
| RAG layer | Supabase pgvector — SEND guidance corpus + pinned best-practice docs with source attribution |
| Content moderation | OpenAI Moderation API (free) |
| Frontend | Next.js (App Router) + TypeScript |

# 3. Architecture

## 3.1 High-Level Components

- Frontend: Next.js web app (desktop and tablet responsive).

- Thin API Layer: input validation, PII anonymisation, prompt construction, content moderation, AI routing. Sits between frontend and AI Agent.

- Backend API: Supabase edge functions (Deno) for complex operations.

- Database: Supabase PostgreSQL with RLS on all tables.

- PII Vault: student_records table with strictest RLS (see Section 5.2).

- Authentication: Supabase Auth + JWT enriched with school_id and role via post-login hook.

- File storage: Supabase Storage (PDFs, images, generated assets).

- Workflow engine: n8n (6 event-driven workflows, restricted DB user).

- AI Agent: GPT-5 LLM service.

- RAG service: pgvector similarity search over SEND guidance corpus and pinned best-practice documents.

- Supabase pg_cron: nightly scheduled DB job for APDR status transitions (pending_review at 14 days before review_due_date).

## 3.2 Data Flows

- User logs in via Supabase Auth. JWT enriched with school_id and role. RLS enforces data isolation automatically.

- Frontend fetches session context (school, role, assigned students). Student list shows student_reference + year group (no PII). Real name shown only on Profile screen to authorised roles.

- Admin completes school onboarding: creates school record, classes, and user accounts.

- SENCO initiates student profile. Staff collaborate to build profile. Class Teacher sends for review. SENCO accepts. SENCO generates passport (separate step). Passport then enters Class Teacher review and sign-off workflow before SENCO final acceptance.

- Lesson generation: teacher submits request → Thin API Layer validates, anonymises PII, constructs prompt with lesson_content context and 5-part skeleton from RAG → AI Agent queries RAG → generates differentiated lesson with source attribution → content moderation → saved to Supabase with status: draft.

- Teacher reviews AI-generated content and approves (status: approved) before TA view or export.

- APDR cycle: pg_cron transitions apdr_plans.status to pending_review 14 days before review_due_date. SENCO/CT/TA can trigger APDR Cycle Review Summary (n8n Workflow 6) to generate a do_notes draft.

- n8n workflows handle async tasks: evidence exports, EHCP bundles (triggered by SENCO at any cycle), new-user emails, passport distribution, specialist advice sync, APDR review summary.

## 3.3 Thin API Layer

| Responsibility | Detail |
| --- | --- |
| Input validation | Max length, character allowlist/blocklist, Zod schema validation on all payloads. |
| PII anonymisation | Real student name replaced with student_reference ("Student 001"). DOB, parent, carer details never included. Pseudonym-to-identity resolved server-side via student_id. |
| PII re-linking | AI output is re-associated to the real student record using student_id from the original request context — simple key lookup, no string matching. |
| Prompt injection defence | User inputs injected into templated system prompt inside a delimited data block. Treated as data, never instructions. |
| Content moderation | All AI outputs pass through OpenAI Moderation API before storage. Flagged outputs rejected with error envelope. |
| Routing | Routes to correct AI Agent endpoint. Retries transient failures (up to 3x with exponential back-off). |
| Error envelope | Wraps errors with structured envelope: code, message, step, school_id, student_id, object_type, object_id, request_id. |

# 4. User Hierarchy and Roles

## 4.1 Three-Tier Hierarchy

| Tier | Description |
| --- | --- |
| Super Admin (global) | Platform-level. Creates and manages school records. Creates the initial school Admin user for each school. Has NO access to any student data. |
| Admin (per school) | School setup role. Creates classes and user accounts for their school. Assigns roles. Has NO access to any student data. |
| School staff | SENCO, Class Teacher, TA, Trusted Adult, Cover Teacher. Access is scoped to their school and assigned students via RLS. |

## 4.2 Role Permissions Matrix

| Object / Action | Super Admin | Admin | SENCO | Class Teacher | TA / Support | Trusted Adult | Cover Teacher |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Schools | Edit | View | View | — | — | — | — |
| User accounts | Create | Create | — | — | — | — | — |
| Classes | — | Create | View | View | View | — | View |
| student_records (PII) | No | No | Edit | View own | View own | View own | View own |
| Students (non-PII) | No | No | Edit | Edit own | Edit own | View | View |
| Passports | No | No | Generate / Accept (final) | Review + record sign-off | Record sign-off / View | View | View |
| Lessons | No | No | View | Generate / Edit | View | View | View |
| APDR plans | No | No | Edit | Edit (do_notes) | Edit (do_notes) | — | — |
| Support cards | No | No | Edit | Generate | View | View | View |
| Reviews | No | No | View | Create | View | — | — |
| Evidence summaries | No | No | Edit / Export | View | — | — | — |
| Audit log | No | No | View own school | — | — | — | — |
| Dashboard | Setup only | Setup only | Full SENCO | My students | My students | Assigned students | Covered class |

## 4.3 Access Scoping

Access is auth-driven and transparent. When a user logs in, their JWT contains school_id and role. RLS policies filter every query automatically. No manual school selection is required.

- Teachers and TAs see only students assigned to them.

- SENCOs see all students in their school.

- Cover teachers have permanent read access to students in their assigned class.

- If a user is associated with more than one school (edge case: peripatetic SENCO), a school context picker appears on login.

# 5. Data Model

## 5.1 PII Architecture

Student PII is held in a dedicated vault entity, completely separate from all operational data. This is the most important data architecture decision in the system.

| Entity | student_records (PII vault) | students (operational) |
| --- | --- | --- |
| Purpose | Real name, DOB, parent/carer details | All non-PII student data: clinical profile, EHCP fields, home/emergency fields. Group A content split across students_send_baseline (Communication, Medication, Behaviour/Safety, Routines) and students_send_lesson (Personal, Sensory, Learning) |
| Who can read | SENCO, Class Teacher (own), TA (own), Trusted Adult (own), Cover Teacher (own class) | All staff (scoped by assignment) |
| Who can write | SENCO | SENCO, Class Teacher, TA (by field) |
| Appears in LLM prompts | Never | student_reference + year_group + key_stage + clinical data only |
| Appears in generated outputs | Name only in in-app views | student_reference + key_stage + year_group in Passport and exports |
| Admin access | No | No |
| Super Admin access | No | No |

## 5.2 Core Tables

| Table | Fields and Purpose |
| --- | --- |
| schools | id, name, urn (Unique Reference Number), local_authority, address, created_at, updated_at. Created by Super Admin. |
| classes | id, school_id, name, year_group, academic_year, lead_teacher_id. Created by Admin during school onboarding. |
| users | id (matches Supabase Auth uid), school_id, full_name, email, created_at. |
| user_roles | id, user_id, school_id, role (enum: super_admin │ admin │ sen_co │ teacher │ teaching_assistant │ trusted_adult │ cover_teacher), class_id (nullable). |
| student_records | id, school_id, student_id (FK), source_student_id (VARCHAR(20), nullable — external MIS identifier for import matching), full_name, date_of_birth, parent_1_name, parent_1_contact, parent_1_preferred_channel, parent_2_name (null), parent_2_contact (null), carer_name (null), carer_contact (null), carer_preferred_channel (null), created_at, updated_at. RLS: school staff only (no Admin, no Super Admin). |
| students | id (UUID), school_id, class_id, student_reference (auto-generated: "Student 001" sequential per school), year_group, key_stage, plan_cycle_number (integer, unlimited), plan_status (draft │ in_progress │ pending_review │ accepted │ ehcp_referral), sen_status (enum: E = EHCP Plan │ K = SEN Support │ N = No SEND; default N), version, version_at, created_at. send_categories[] — JSONB array of SEND CoP category enum values (multiple categories per student). diagnoses[] — JSONB array. Each entry: { condition, diagnosing_professional, diagnosis_date, is_primary (boolean), severity (mild │ moderate │ severe │ profound), status (Identified │ Supported │ Pending Assessment │ Diagnosed │ Could not Confirm │ Not Applicable), status_date }. pending_assessments[] — JSONB array. Each entry: { assessment_type, referring_professional, referral_date, expected_timeline, referral_number }. EHCP fields: ehcp_referral_triggered_at (timestamp, nullable), ehcp_referral_triggered_by (FK users, nullable), ehcp_review_status (enum: not_applicable │ pending │ in_progress │ completed │ overdue), ehcp_review_date (date, nullable). Home / emergency: emergency_contact_roles[] (role labels only — no PII), home_school_communication_channel. Group A content fields are held in students_send_baseline and students_send_lesson (see below). |
| students_send_baseline | id, student_id (FK, UNIQUE — one row per student), school_id. Live-editable on profile screen; snapshotted to passports at generation time. Communication: communication_critical_note, accepted_response_methods[], communication_tools_on_desk[], wristband_system (JSONB — {colour, meaning}), aac_tools[], processing_time_seconds. Medication: medication (TEXT, critical field — flagged on profile screen if blank). Behaviour / Safety: de_escalation_steps[], physical_intervention_permitted (boolean, default false), safe_adult_contact_order[], restorative_method, restorative_wait_time_minutes, early_warning_signs[], safe_adults[] (role labels only — no PII), adults_to_avoid[] (role labels only — no PII). Routines / transitions: arrival_protocol, carpet_transition_steps, pre_break_routine, reentry_process, end_of_day_checkin. updated_at. |
| students_send_lesson | id, student_id (FK, UNIQUE — one row per student), school_id. Live-editable on profile screen; snapshotted to passports at generation time. Personal / identity: interests[], motivators[], strengths[], aspirations[]. Sensory: sensory_tools_on_desk[], self_selection_rule. Learning / lesson delivery: lesson_non_negotiables[], heavy_work_activities[], heavy_work_frequency. Output / scaffolding: accepted_output_formats[], scaffold_types[], task_max_steps, timer_type. updated_at. |
| passports | id, student_id, school_id, version, version_at, status (generated │ class_teacher_reviewed │ active │ archived), student_reference, year_group, key_stage, plan_cycle_number, plan_cycle_start_date, plan_cycle_end_date, review_date, gdpr_notice, created_by, distribution_log[]. Passport review / sign-off fields: class_teacher_reviewed_at, class_teacher_reviewed_by (FK users), class_teacher_review_notes (nullable free text), parent_carer_signoff_recorded_by (FK users), parent_carer_signoff_recorded_at, parent_carer_name, parent_carer_contact_notes (free text), parent_carer_confirmation_date. Clinical snapshot (copied from students at generation time): send_categories[] (snapshot), diagnoses[] (snapshot), pending_assessments[] (snapshot). Group A content field snapshots (all 34 fields + medication copied from students at generation time — same field names as students table Group A fields). Passport holds the as-generated snapshot; the live editable version lives on the students table. |
| lessons | id, school_id, student_id, class_id, subject, key_stage, curriculum_objective (text), context_notes (text, nullable), lesson_content (TEXT, nullable — teacher's undifferentiated lesson text; provides the AI with lesson context and structure; can hold large plain-text content), created_by, created_at. |
| differentiated_lessons | id, lesson_id (FK), school_id, student_id, version, version_at, modality (enum: text │ text_image), generated_by_model, rag_chunk_ids[] (chunk UUIDs used at generation — denormalised audit array), status (enum: draft │ approved), reviewed_by (FK users), reviewed_at. |
| lesson_resources | id, lesson_id (FK lessons), school_id, resource_type (enum: text │ uploaded_document │ uploaded_image │ uploaded_figure), content_text (TEXT, nullable — for text resources), storage_url (nullable — Supabase Storage URL for file-based resources), created_at. Stores teacher-uploaded and text resources associated with the undifferentiated lesson. |
| differentiated_lesson_resources | id, differentiated_lesson_id (FK differentiated_lessons), school_id, resource_type (enum: text │ image_prompt │ audio_script), content_text (TEXT — AI-generated content), storage_url (nullable — Supabase Storage URL for generated assets), created_at. Stores AI-generated resources associated with a differentiated lesson. |
| support_cards | id, student_id, school_id, version, version_at, content_text (TEXT — AI-generated support card content), status (draft │ approved), reviewed_by, reviewed_at, created_at. |
| apdr_plans | id, student_id, school_id, cycle_number (integer, unlimited), cycle_date, assess_notes, plan_notes, do_notes, do_notes_draft (TEXT, nullable — AI-drafted by APDR Cycle Review Summary workflow; editable suggestion for CT/TA/SENCO before saving as final do_notes), review_notes, outcomes, review_due_date (date — pg_cron transitions status to pending_review 14 days before this date), status (enum: draft │ active │ pending_review │ under_review │ closed), created_by, version, version_at. EHCP referral is triggered by SENCO at any cycle when the student's needs exceed what SEN Support can provide. This sets plan_status = ehcp_referral on the student record and triggers n8n Workflow 2. APDR continues after EHCP referral (sen_status = 'E' on students). There is no maximum cycle count. |
| reviews | id, student_id, school_id, lesson_id (FK lessons, nullable — reviews are for lessons), apdr_plan_id (FK apdr_plans, nullable — associates review with the active APDR cycle), review_date, notes, created_by. |
| evidence_summaries | id, student_id, school_id, summary_type (enum: apdr │ ehc_style), content_text (TEXT — AI-generated evidence summary), generated_at, reviewed_by, reviewed_at. Generation reads from apdr_plans (covers both APDR summary and EHCP-style bundle). |
| send_categories | id, name (Communication & Interaction │ Sensory & Physical │ Cognition & Learning │ Social, Emotional & Mental Health │ Other), created_at. Reference table of the 5 DfE SEND broad areas of need (SEND CoP 2015). Seeded at deployment; never edited by users. |
| send_conditions | id, code (N00166 statutory identifier: ASD │ SLCN │ HI │ VI │ MSI │ PD │ MLD │ SLD │ PMLD │ SpLD │ SEMH │ OTH │ NSA), description, category_id (FK send_categories), notes, created_at. Reference table of 13 statutory SEN type codes. Seeded at deployment; never edited by users. |
| student_send_conditions | id, student_id (FK students), condition_id (FK send_conditions), identified_date (date, nullable), notes (text, nullable), created_at. Normalised join table linking a student to one or more specific N00166 condition codes. Complements students.send_categories[] JSONB (denormalised snapshot used in LLM prompts). Unique constraint on (student_id, condition_id). |
| reference_send_prompt_context | id, condition_code (FK send_conditions.code), severity (mild │ moderate │ severe │ profound), barriers TEXT[], sensory_requirements TEXT[], scaffolding_strategies JSONB ([{strategy, modality}]), created_at. One row per (condition_code, severity) combination — 29 valid rows covering all clinically meaningful combinations. Conditions with implied severity carry a single row (MLD = moderate, SLD = severe, PMLD = profound). OTH and NSA excluded — no condition-specific guidance possible. Queried by the Thin API Layer for each entry in students.diagnoses[] to assemble per-condition prompt context blocks before lesson generation. barriers and sensory_requirements are TEXT arrays; scaffolding_strategies is JSONB with optional modality filter (text │ text_image │ audio │ null = all). See Section 11.3.1. |
| doc_chunks | id, source_name, section, content, embedding (vector 1536 — OpenAI text-embedding-3-small), created_at. SEND guidance corpus and pinned 5-part lesson skeleton document. |
| audit_log | id, event_type, actor_user_id, school_id, student_id (null), object_type, object_id, diff_json, event_at. Append-only. Written only by audit_writer DB user (INSERT only). No UPDATE or DELETE permitted. |
| pupil_imports | id, school_id, import_type (csv │ json), status, error_log, imported_by, imported_at. Tracks each import batch at job level. |
| student_import_staging | id, import_batch_id (FK pupil_imports), school_id, raw_row (JSONB — original CSV row), parsed (JSONB — normalised typed fields), upn, surname, forename, dob, year_group, sen_provision (E │ K │ N), sen_type_primary, match_type (new │ update_candidate │ merge_candidate │ duplicate), matched_student_id (UUID nullable), diff (JSONB — what changed, when update_candidate), status (pending_review │ accepted │ rejected │ committed), validation_errors (JSONB), created_at, reviewed_by (FK users nullable), reviewed_at. Staging layer for all MIS CSV imports. SENCO reviews via student-card UI — never sees raw table. RLS: importing school's SENCO and Admin roles only. Rows are deleted or archived after commit. |

Note: passport_generation_log is out of scope for MVP. At scale, generation history multiplied across schools × classes × students × versions creates significant storage requirements. See Reminder R18 for post-MVP implementation guidance.

## 5.3 Versioning Strategy

- Lessons, passports, student profiles, and APDR plans use append-only versioning: new row per change with incremented version integer and version_at timestamp.

- Current version = highest version number for a given (student_id, record_type).

- Soft delete only (deleted_at timestamp). No physical DELETE on versioned records.

- Every version transition is written to audit_log.

## 5.4 RAG Datastore

Vector store: Supabase PostgreSQL with pgvector. Documents indexed for demo:

- SEND Code of Practice 2015.

- National Curriculum in England.

- Autism Education Trust Standards.

- NASEN / Whole School SEND.

- NHS SALT guidance (selective mutism, AAC).

- Ofsted Education Inspection Framework.

- Teacher Handbook: SEND.

- Teacher assessment frameworks at end of Key Stage 2.

- 5-Part Lesson Skeleton (pinned best-practice document — see Section 11.7). Always retrieved as part of lesson generation prompts.

Copyright note: demo environment only. Written permission from relevant authority required before Preview Release (see Reminder R6).

RAG parameters (embedding model, chunk size, overlap, top-k) to be iteratively benchmarked with Claude Code. Initial quality check in Week 1; formal benchmark set (statutory gap analysis queries) post-Week 1.

# 6. Frontend Design

## 6.1 Tech Stack

| Concern | Choice |
| --- | --- |
| Framework | Next.js (App Router) with TypeScript — confirmed |
| State management | React Query (server state) + Zustand (UI state) |
| UI library | Mantine or Tailwind-driven components |
| Authentication | Supabase Auth hooks; JWT enriched with school_id + role |
| Accessibility | WCAG 2.1 AA (see Section 12.4) |

## 6.2 Key Screens

| Screen | Access |
| --- | --- |
| Login | All roles |
| Super Admin: school onboarding | Super Admin |
| Admin: class creation | Admin |
| Admin: user onboarding (create users, assign roles) | Admin |
| Student list (filtered by role/assignment automatically) | All staff roles |
| Student profile screen (name + PII visible for authorised roles) | SENCO, Class Teacher, TA, Support Staff |
| Student onboarding — 5-field manual entry (Admin or SENCO-initiated) | Admin, SENCO |
| Student import — MIS CSV upload, staging review, commit (Path C) | Admin, SENCO |
| Bulk staff account creation — staff CSV upload, pre-assign classes, create accounts | Admin, SENCO |
| SEND Passport viewer (current active version) | All staff |
| Passport generation screen (Accept + Generate Passport buttons) | SENCO |
| Passport review screen (Confirm Review + review notes) | Class Teacher |
| Parent/carer sign-off recording form | Class Teacher, TA, SENCO |
| Lesson planner (objective + lesson_content → differentiated lesson → resources) | Class Teacher |
| Multi-modal resource preview (text, text+image) | Class Teacher, SENCO |
| APDR plan screen (Assess, Plan, Do, Review + Generate Draft button) | SENCO; Class Teacher (edit do_notes); TA (edit do_notes) |
| TA / trusted-adult quick-view card | TA, Trusted Adult, Cover Teacher |
| Review screen (30–60 second form) | Class Teacher |
| Evidence dashboard (summaries, exports) | SENCO |
| Pupil data import (CSV / JSON) | SENCO |
| Role-based dashboard (see 6.3) | All roles |

## 6.3 Role-Based Dashboards

Every role has a dashboard scoped to their responsibilities. All tiles are real-time — the dashboard replaces n8n cron reminders for all in-app status visibility. Colour convention: Red = immediate action required; Amber = action needed soon; Green = healthy/actionable; Blue = informational notification.

| Role | Dashboard Tiles (all scoped to user's school and assigned students) |
| --- | --- |
| Super Admin | (1) Schools onboarded — count. (2) Admin users created per school — count. (3) System health — AI Agent error rate indicator; RAG availability status. |
| Admin | (1) Classes set up — count; flags if zero. (2) Users created for school — count by role. (3) Roles assigned — completeness indicator. (4) Students onboarded — count (read-only, no student data shown). |
| SENCO | (1) Profiles pending SENCO acceptance (plan_status = pending_review) — Amber. (2) Passports generated — awaiting Class Teacher review — Amber. (3) Passports with CT review complete — awaiting SENCO acceptance — Green/Actionable. (4) Parent/carer sign-off outstanding (passport = class_teacher_reviewed, no sign-off recorded) — Amber. (5) Stale profile — no edit in 12+ weeks (one school term) — Amber. (6) Evidence summary not reviewed by SENCO — Amber. (7) Profile accepted but no passport yet generated — Red. (8) Lessons pending teacher approval (differentiated_lesson.status = draft) — Amber. (9) APDR review due — RAG: Green >14 days; Amber ≤14 days / status = pending_review; Red = overdue. (10) Student has EHCP plan — Blue. (11) APDR cycle warning (high cycle count, no EHCP referral yet) — Amber. (12) Sent for EHCP review (plan_status = ehcp_referral) — Red/Purple. |
| Class Teacher | (1) Passports pending my review (passport.status = generated, my students) — Amber. (2) Parent/carer sign-off to record — Amber. (3) APDR evidence to log (active APDR cycle with no do_notes update in 4+ weeks) — Amber. (4) Lessons pending generation (lesson record created, no differentiated lesson yet) — Amber. (5) APDR review due for my students — RAG colour. (6) Profiles I have sent for review — status indicator (pending SENCO acceptance / accepted). (7) New active passport accepted by SENCO — Blue (notification). |
| Teaching Assistant | (1) New or updated active passport to read (assigned students) — Blue. (2) New approved support card — Blue. (3) Parent/carer sign-off to record — Amber. (4) APDR review due (assigned students, read-only view) — RAG colour. (5) Lesson approved for delivery — Blue. |
| Cover Teacher | (1) Students in covered class without an active passport — Red. (2) Passports updated since last cover session — Blue. (3) Covered class passport availability per student — status list. |
| Trusted Adult | (1) Passport updated for assigned student(s) — Blue. (2) Passport availability status — Active (Green) │ Not yet available (Red). |

APDR review due RAG colour logic: Green = review_due_date > 14 days away; Amber = within 14 days or status = pending_review; Red = review_due_date passed (CoP breach risk).

Stale profile threshold: 12 weeks (one school term) with no edit to any section.

APDR evidence to log trigger: active APDR cycle where no do_notes update has been logged in the last 4 weeks.

# 7. Student Onboarding and Profile Workflow

## 7.1 Onboarding Options — Path C (Minimal)

Admin or SENCO initiates all student profile creation. The system follows the Path C minimal principle: no blank screens, no mandatory forms, no feature gating on data completeness. The student is fully usable immediately after creation with just five fields.

**Minimum fields to create a student:**

| Field | Maps to | Notes |
| --- | --- | --- |
| Forename + Surname | student_records.full_name | PII vault — never reaches LLM |
| Date of birth | student_records.date_of_birth | PII vault |
| Year group | students.year_group | Dropdown; key_stage derived automatically |
| SEN status | students.sen_status | Three radio buttons: E (EHCP Plan) / K (SEN Support) / N (No SEND) |
| Source student ID (UPN) | student_records.source_student_id | Optional at creation; used for MIS import deduplication |

student_reference is auto-generated. Empty students_send_baseline and students_send_lesson shell rows are created automatically at the same time. The student appears in class lists, can be tagged in lesson plans, and can begin observations immediately.

**Two creation paths:**

| | Manual entry | MIS CSV import |
| --- | --- | --- |
| Who | Admin or SENCO | Admin or SENCO |
| How | 5-field screen. One save. Done. | Upload CSV → auto-header match → staging review → one commit |
| MIS fields used | N/A | Forename, surname, DOB, year group, SEN provision (E/K/N), UPN, class/form group |
| PII in file | Manual entry on screen | Name + DOB in file — processed in memory, never stored to disk after import |
| Result | Skeleton student + empty profile shells | One skeleton per committed row; empty profile shells created |

**MIS CSV import flow (simplified — no field-mapping wizard):**

1. Admin or SENCO uploads CSV. System auto-matches headers against known MIS formats (SIMS, Arbor, Bromcom).
2. Rows parsed into student_import_staging. Validation: UPN format, DOB range, SEN code, year group range. Invalid rows flagged — never block the whole batch.
3. Deduplication: primary by UPN (source_student_id); secondary by surname + DOB; never name alone. Re-import updates year group and SEN status only — never overwrites profile data. Diff shown to SENCO.
4. SENCO sees student cards (not a spreadsheet). Bulk-accept clean rows; review flagged rows individually. One Commit button.
5. Success screen: "Imported X pupils. Y on SEN Support, Z have an EHCP." — direct link to SEN register.

**Staff account creation (Path D — no email magic links):**

Admin uploads a staff list CSV (name, email, role, classes taught). System creates Supabase Auth accounts via Admin API with temporary passwords. Class and pupil associations are pre-applied before any staff member logs in. SENCO distributes credentials through existing school channels (email, staff meeting). Staff set a permanent password on first login. TA deployment CSV (optional) links TAs to assigned pupils. See Reminder R30 for school-code self-registration route for mid-year staff additions.

## 7.2 Progressive Profile Completion

After the skeleton is created, Group A content (students_send_baseline and students_send_lesson) fills progressively through contextual one-question prompts. No staff member is ever asked to complete a form as a prerequisite.

| Section | Table | Who fills it | When prompted |
| --- | --- | --- | --- |
| Medication | students_send_baseline | SENCO | Immediately after creation — flagged on SENCO dashboard only if blank |
| Communication | students_send_baseline | SENCO / CT | When first lesson is generated for this student |
| Behaviour / Safety | students_send_baseline | SENCO / CT | When first APDR cycle is opened |
| Routines | students_send_baseline | CT | When CT first accesses the student's profile screen |
| Personal / identity | students_send_lesson | CT / TA | When first lesson plan is generated |
| Sensory | students_send_lesson | CT / TA | After first observation is logged |
| Learning / scaffolding | students_send_lesson | CT / TA | Embedded in lesson plan generation |

Prompt design: chip selectors for array fields (pre-curated lists, with free-text "other"); Yes/No/Sometimes buttons for binary/ternary fields; free text only where unavoidable. Each prompt shows the child-facing benefit inline. The system never blocks an action pending profile data.

Profile completeness indicator: visible to SENCO only, framed as opportunity not deficit. CT and TA never see a "profile incomplete" warning. Medication is the only field that generates a visible indicator, on the SENCO dashboard only.

## 7.3 Profile Build and Acceptance Workflow

- SENCO or Admin creates student profile (plan_status: draft).

- SENCO, Class Teacher, and TA collaborate to complete profile sections. Progressive prompts surface the right question to the right person in context. Every field save is audit-logged.

- Class Teacher completes their classroom observations and clicks "Send for Review" (plan_status: pending_review). SENCO dashboard shows new pending review.

- SENCO reviews all sections for accuracy and CoP alignment.

- SENCO clicks "Accept" (plan_status: accepted). Accept button is enabled only when the profile has been edited since the last passport generation (or on first acceptance).

- Accepted profile unlocks the "Generate Passport" button.

- If profile is edited after acceptance, plan_status reverts to pending_review automatically. Class Teacher or TA notified on their dashboard.

- After passport generation, the passport enters the Class Teacher review and parent/carer sign-off workflow before SENCO final acceptance (see Section 8.5).

# 8. Passport Workflow

## 8.1 Accept and Generate (Decoupled)

Accept and Generate Passport are two distinct, independent actions. This prevents the system becoming stuck if passport generation fails.

| Button | Enabled When | Action |
| --- | --- | --- |
| Accept (profile) | Profile is in pending_review AND has been edited since last passport generation (or no passport generated yet). | Sets plan_status = accepted. Disables Accept button until next profile edit. |
| Generate Passport | plan_status = accepted. | Triggers AI-assisted passport generation. On success: new versioned passport record (status: generated); all Group A content fields (from students_send_baseline and students_send_lesson) + send_categories[] + diagnoses[] + pending_assessments[] snapshotted at generation time. Class Teacher review and SENCO final acceptance required before status reaches active (see Section 8.5). On failure: error envelope shown; button remains available for retry. |

## 8.2 Generation Success Path

- SENCO clicks Generate Passport.

- AI Agent drafts all 8 passport sections using student profile data (no PII in prompt — student_reference + clinical data only), grounded in RAG guidance with source attribution.

- Content moderation check (OpenAI Moderation API).

- Passport saved: status = generated, version incremented, version_at timestamped. All Group A content fields (from students_send_baseline and students_send_lesson), send_categories[], diagnoses[], pending_assessments[], and medication snapshotted at this moment. Previous version is NOT yet archived — archived only when SENCO accepts the new passport.

- Passport visible to SENCO and assigned Class Teacher. Class Teacher dashboard shows "Passport pending my review" tile. SENCO dashboard shows "Passport generated — awaiting CT review" tile.

- Class Teacher reviews passport and confirms (status: class_teacher_reviewed). See Section 8.5 for full post-generation workflow.

## 8.3 Generation Failure Path

- Generation fails at any step.

- Error envelope returned to UI: code, step, school_id, student_id, object_id, request_id.

- SENCO sees plain-English error message with collapsible support details.

- Generate Passport button remains active. SENCO can retry immediately.

- Profile stays in accepted state — no re-acceptance required.

## 8.4 Passport Structure (8 Sections)

Based on SEND Student Passport SIPOC (aligned to SEND CoP 2015 §6.65):

| Section | Title | Content |
| --- | --- | --- |
| 1 | Profile at-a-glance | student_reference, year_group, key_stage, school, plan_cycle, send_categories[], diagnoses[], pending_assessments[], medication, review_date. Scannable in under 30 seconds. |
| 2 | Communication guide | How to communicate. AAC tools on desk. Wristband system instructions. Processing time. No verbal demands. |
| 3 | Sensory toolkit | Tools on desk. Self-selection rule (no permission, no comment). Early warning signs and adult responses. |
| 4 | Daily routine | Arrival → carpet → pre-break → re-entry → end of day. Exact steps for each transition. |
| 5 | De-escalation protocol | Step-by-step: stay calm → give space → no physical intervention → fetch safe adult → wait 20+ min → restorative conversation. |
| 6 | Learning & assessment rules | Accepted output formats (verbal, iPad, drawing). Task chunking. Writing adaptations. Scaffold types. |
| 7 | Safe adults & contacts | Prioritised safe adult list (role labels only — no PII). Emergency contacts via school office. |
| 8 | Top 10 quick reference | Laminated card: ten non-negotiable rules every adult must know. Plain English. 2-minute read. |

One active passport per student at any time. Generation history (passport_generation_log) is out of scope for MVP — see Reminder R18.

## 8.5 Post-Generation Review and Sign-Off Workflow

After generation, the passport enters a structured review workflow before the SENCO activates it as the canonical version for all staff.

| Step | Actor | Action | System Effect |
| --- | --- | --- | --- |
| 1 | System | Passport generated (status: generated). Notifications sent to dashboard. | passport.status = generated. Visible to SENCO and assigned Class Teacher. SENCO tile: "Passport generated — awaiting CT review". CT tile: "Passport pending my review". |
| 2 | Class Teacher | Reads all 8 passport sections. Clicks "Confirm Review". Optionally adds free-text review notes visible to SENCO alongside the passport. | passport.status = class_teacher_reviewed. class_teacher_reviewed_by + class_teacher_reviewed_at recorded. class_teacher_review_notes saved (nullable). SENCO tile: "Passport ready for acceptance". |
| 3 | Class Teacher, TA, or SENCO | Records parent/carer sign-off via dedicated form: (a) parent/carer name; (b) confirmation date; (c) free-text contact notes. | parent_carer_name, parent_carer_confirmation_date, parent_carer_contact_notes, parent_carer_signoff_recorded_by, parent_carer_signoff_recorded_at stored. Independent of step 2 — can be completed at any time after generation. |
| 4 | SENCO | Reviews passport with CT review notes and sign-off details visible. Clicks "Accept Passport". | passport.status = active. Previous passport version archived. Passport visible to all authorised staff. SENCO dashboard tile cleared. |

Gate rules:

- Class Teacher review is a gate: the SENCO "Accept Passport" button is enabled only when passport.status = class_teacher_reviewed. If the Class Teacher is unavailable, the SENCO can override — the override is audit-logged with a mandatory reason field.

- Parent/carer sign-off is NOT a gate: the SENCO can accept the passport without sign-off recorded. The sign-off fields provide an in-app evidence record of consent; they do not block the workflow.

### 8.5.1 Passport Status Lifecycle

| Status | Meaning |
| --- | --- |
| generated | Passport AI-drafted and passed content moderation. Awaiting Class Teacher review. Visible to SENCO and Class Teacher only. |
| class_teacher_reviewed | Class Teacher confirmed review (optional notes added). Parent/carer sign-off may or may not be recorded. Awaiting SENCO final acceptance. |
| active | SENCO accepted. Canonical in-use passport. Visible to all authorised staff. |
| archived | Previous version superseded by a newer active passport. |

### 8.5.2 Passport Review and Sign-Off Fields

| Field | Purpose |
| --- | --- |
| class_teacher_reviewed_at | Timestamp when Class Teacher clicked "Confirm Review". |
| class_teacher_reviewed_by | FK to users — the Class Teacher who confirmed the review. |
| class_teacher_review_notes | Optional free-text notes added by Class Teacher. Visible to SENCO alongside the passport. |
| parent_carer_signoff_recorded_by | FK to users — the CT, TA, or SENCO who recorded the sign-off in the system. |
| parent_carer_signoff_recorded_at | Timestamp when sign-off was recorded in the system. |
| parent_carer_name | Name of the parent or carer who gave sign-off. |
| parent_carer_contact_notes | Free text: captures contact method, conversation notes, and any caveats from the sign-off discussion. |
| parent_carer_confirmation_date | Date the parent/carer actually confirmed (may pre-date the recorded_at timestamp if recorded retrospectively). |

# 9. Backend and Supabase

## 9.1 Supabase Setup

- RLS on every table. All policies enforce school_id isolation.

- Three PostgreSQL database users provisioned (never the Supabase service-role key for automated processes):

- app_user: SELECT, INSERT, UPDATE, DELETE on public tables (subject to RLS). Used by frontend / edge functions.

- n8n_user: SELECT on specific tables only (reviews, apdr_plans, passports, differentiated_lessons, support_cards for workflow triggers). No access to audit_log, student_records, or PII columns.

- audit_writer: INSERT only on audit_log. No SELECT, UPDATE, or DELETE. Cannot read its own writes.

- Supabase pg_cron: nightly job (database-level scheduler) checks apdr_plans where review_due_date − CURRENT_DATE ≤ 14 and status = active, and transitions status to pending_review. This is a Supabase-native mechanism, not an n8n workflow.

## 9.2 API Design

- Supabase client libraries for standard CRUD.

- Edge functions (Deno): generate_lesson, generate_passport, export_evidence_pack, import_pupils, export_ehcp_bundle, trigger_apdr_review_summary.

- All AI calls routed via Thin API Layer (Section 3.3).

- Standard JSON response envelope: { success, data, error: { code, message, step, school_id, student_id, object_type, object_id, request_id } }.

# 10. n8n Workflows

n8n handles async tasks for users or processes outside the logged-in app session. All workflows are event-driven (no cron jobs). Status visibility for in-app users is handled by the role-based dashboard (Section 6.3). n8n connects to Supabase using the restricted n8n_user database account. Time-based APDR status transitions are handled by Supabase pg_cron (Section 9.1), not n8n.

Hosting: n8n Cloud (managed). No self-hosted VM required. n8n Cloud manages infrastructure, persistence, restarts, and uptime SLA. Workflow history and credentials are persisted and encrypted by n8n Cloud.

| Workflow | Trigger | Action |
| --- | --- | --- |
| 1. Evidence Pack Export | SENCO requests from UI. | Packages lessons, reviews, passport, specialist advice into ZIP. Emails to school admin or LA. |
| 2. EHCP Referral Bundle | Student plan_status changes to ehcp_referral (SENCO-triggered at any cycle when needs exceed SEN Support threshold). | Assembles all APDR cycles, all passport versions, differentiated lessons, reviews, and support_cards into statutory evidence bundle. Sends to SENCO for LA submission. |
| 3. New User Welcome Email | Admin creates a user account. | Sends login link and initial credentials to new user outside the app. |
| 4. Passport Distribution to Cover Staff | SENCO marks passport ready for distribution. | Emails print-ready passport PDF to cover/supply teacher who may not have app access. |
| 5. Specialist Advice Sync | New specialist advice summary added. | Pushes to school shared drive or LMS if configured. |
| 6. APDR Cycle Review Summary | SENCO / Class Teacher / TA clicks "Generate Draft" button (apdr_plans.status = pending_review). | Reads reviews.notes for all lessons linked to current APDR cycle (via apdr_plan_id FK) + apdr_plans.plan_notes. GPT-5 mini drafts a structured narrative comparing planned vs observed. Writes to apdr_plans.do_notes_draft. Scoped to sen_status = 'K' (SEN Support). CT, TA, and SENCO edit the draft before saving as final do_notes. |

APDR status transition to pending_review is handled by Supabase pg_cron (nightly, database-level). n8n is not responsible for time-based state changes.

# 11. AI Agent and RAG

## 11.1 AI Agent Role

The AI Agent performs the following tasks. PII is anonymised by the Thin API Layer before any prompt is constructed.

- Differentiated lesson generation from curriculum objective + lesson_content (if provided) + pseudonymised student profile, guided by 5-part lesson skeleton from RAG.

- Multi-modal content: text lesson plans; text + image-generation prompts.

- TA / trusted-adult support card generation.

- SEND Passport section drafting (8 sections, grounded in RAG).

- Evidence-summary drafting for APDR and EHC-style outputs.

- APDR do_notes draft generation (Workflow 6 — reviews.notes vs plan_notes comparison, GPT-5 mini).

## 11.2 Model Tier Per Operation

| Operation | Recommended Model | Reason |
| --- | --- | --- |
| Lesson differentiation | GPT-5 (full) | Complex multi-step SEND reasoning, CoP alignment. |
| Passport section drafting | GPT-5 (full) | Person-centred, clinically accurate writing. |
| APDR evidence summary | GPT-5 (full) | Compliance-critical; quality over cost. |
| Support card generation | GPT-5 mini | Shorter output, simpler summarisation. |
| APDR do_notes draft (Workflow 6) | GPT-5 mini | Review consolidation; shorter output, cost-sensitive. |
| RAG query construction | GPT-5 mini | Simple retrieval query building. |
| RAG embeddings | text-embedding-3-large (quality) or text-embedding-3-small (cost) | Benchmark both in Week 1. |
| Content moderation | OpenAI Moderation API | Free; purpose-built; no additional vendor. |

## 11.3 RAG Implementation

- Retrieval query built from: lesson subject, key stage, SEND condition codes, and operation type (lesson generation, passport drafting, evidence summary).

- For lesson generation: 5-part lesson skeleton pinned document always included in top-k results (see Section 11.7).

- Top-k relevant doc_chunks retrieved from pgvector (k and similarity threshold to be benchmarked).

- Chunk text and metadata (source name, section) injected into AI Agent system prompt.

- AI Agent generates output grounded in retrieved guidance.

## 11.3.1 SEND Condition Prompt Context (reference_send_prompt_context)

Before constructing any lesson generation prompt, the Thin API Layer queries `reference_send_prompt_context` for each entry in `students.diagnoses[]`. For each `(condition_code, severity)` pair found in the student's diagnoses the API retrieves one row containing:

- `barriers TEXT[]` — specific learning and participation barriers for that condition at that severity level.
- `sensory_requirements TEXT[]` — environmental and sensory needs relevant to that condition and severity.
- `scaffolding_strategies JSONB` — evidence-based pedagogical strategies, optionally filtered by the target lesson modality (`text`, `text_image`, `audio`, or `null` for all modalities).

Each retrieved row is assembled into a `SendPromptContext` block and injected into the system prompt as structured clinical context. This grounds the AI's differentiation choices in condition-specific, severity-calibrated guidance rather than generic SEND principles.

29 valid `(condition_code, severity)` rows cover all clinically meaningful combinations:

| Condition | Valid severity levels | Notes |
| --- | --- | --- |
| ASD | mild, moderate, severe, profound | Full range applicable |
| SLCN | mild, moderate, severe | Profound is clinically unusual for SLCN |
| HI | mild, moderate, severe, profound | Audiological standard classification |
| VI | mild, moderate, severe, profound | Ophthalmological standard classification |
| MSI | severe, profound | MSI is inherently severe–profound |
| PD | mild, moderate, severe, profound | Full range applicable |
| MLD | moderate | Implied by definition |
| SLD | severe | Implied by definition |
| PMLD | profound | Implied by definition |
| SpLD | mild, moderate | SpLD sits in the mild–moderate range |
| SEMH | mild, moderate, severe | Profound is not a formally defined tier for SEMH |

OTH and NSA are excluded — no condition-specific guidance is possible; the AI applies Quality First Teaching principles for those diagnoses.

## 11.4 Source Attribution (Mandatory)

Source attribution is non-negotiable for compliance. Every AI-generated lesson, passport section, or guidance item must include:

- Framework or document name (e.g., "SEND Code of Practice 2015").

- Section or topic reference where available (e.g., "Section 6.45 — SEN Support").

- Visible citation label in the UI as an expandable source reference.

differentiated_lessons.rag_chunk_ids stores exact chunk IDs used — enabling audit-time traceability.

## 11.5 RAG Governance

- Corpus versioning: each indexed corpus carries a version_tag. Active version recorded on each generated record.

- Re-indexing: manual operational process. Authorised administrator triggers re-index. Operational runbook documents the process.

- Performance monitoring: benchmark queries (statutory gap analysis) run after every re-index. Claude Code assists. Formal benchmark set to be created post-Week 1.

- Copyright: all documents cleared for use before any non-demo environment.

## 11.6 Modalities

| Modality | Status | Detail |
| --- | --- | --- |
| Text | Full support | Lesson plans, worksheets, instructions, passport sections. |
| Text + Images | Full support | Image-generation prompts alongside text content (stored in differentiated_lesson_resources). |
| Audio | Very limited | TTS script generation only (stored in differentiated_lesson_resources). No audio file generation in MVP. |
| Video | Out of scope | Ruled out for this version. |

## 11.7 Lesson Structure — 5-Part Skeleton

The system uses a 5-part lesson skeleton as a structural best-practice guide for AI lesson generation. It is indexed as a pinned RAG document in doc_chunks and is always included in lesson generation prompts.

| Part | Stage | Purpose |
| --- | --- | --- |
| 1 | Starter | Brief activity to activate prior knowledge or engage attention (5–10 min). Adapted for SEND: sensory-based, visual, or movement-based options. |
| 2 | Teacher Modelling | Explicit instruction and demonstration. Adapted for SEND: chunked steps, visual supports, processing time built in. |
| 3 | Guided Practice | Teacher-led practice with scaffolding. Adapted for SEND: prompts, sentence starters, worked examples. |
| 4 | Independent / Group Work | Student application of learning. Adapted for SEND: differentiated task versions, alternative output formats. |
| 5 | Plenary | Consolidation, reflection, and check for understanding. Adapted for SEND: exit tickets, verbal check-ins, visual summaries. |

The teacher's lesson_content field (free text on the lesson record) provides the AI with the undifferentiated lesson as context. The AI applies the SEND adaptations on top of this structure. If lesson_content is blank, the AI uses curriculum_objective and context_notes only.

Lesson resources (uploaded documents, images, figures) are stored in lesson_resources. AI-generated resources (text, image prompts, audio scripts) are stored in differentiated_lesson_resources.

# 12. Security, Privacy, and Compliance

## 12.1 Data Protection and PII

- UK GDPR and DPA 2018 apply.

- PII vault: student_records holds real name, DOB, parent/carer details. Strictest RLS — no Admin, no Super Admin access.

- Student name is visible within the application on all relevant screens to authorised staff. It never leaves the system boundary (no LLM prompts, no external API calls, no exports in raw form).

- LLM prompts: student_reference + clinical data (send_categories[], diagnoses[], key_stage) only. No real name, DOB, or parent/carer data ever sent to the LLM.

- PII re-linking: AI outputs reference student_reference. Re-association to real student record uses student_id key lookup server-side.

- LLM DPA: OpenAI GPT-5 Data Processing Agreement for UK schools must be confirmed before Preview Release. Vendor must not use inputs for model training.

- HTTPS enforced. Secure httpOnly cookies for session tokens.

- Sensitive fields (specialist medical notes, medication) encrypted at rest where Supabase supports column-level encryption.

## 12.2 Role-Based Access and RLS

Supabase Auth JWT enriched with school_id and role via post-login hook. RLS policies enforce access at the database level — no application-layer bypass is possible.

- Super Admin and Admin: school and user management only. Zero access to student data.

- SENCO: all students in their school.

- Class Teacher, TA, Trusted Adult, Cover Teacher: assigned students only.

## 12.3 Audit Logs

- All critical actions written to audit_log: profile edits, lesson generation, passport generation, passport review, parent/carer sign-off recording, SENCO passport acceptance, APDR changes (including do_notes and do_notes_draft saves), EHCP referral triggers, exports, logins, status transitions, SENCO override of CT review gate.

- Append-only: only audit_writer DB user (INSERT only) may write. No UPDATE or DELETE by any user or process.

- Written synchronously from edge functions — not delegated to n8n.

- Fields: event_type, actor_user_id, school_id, student_id, object_type, object_id, diff_json, event_at.

## 12.4 WCAG 2.1 AA Compliance

Non-negotiable given the SEND context. Key requirements:

| Principle | Criterion | Requirement |
| --- | --- | --- |
| Perceivable | 1.1.1 Non-text content | All images and icons have descriptive alt text. |
| | 1.4.1 Use of colour | Colour never the sole means of conveying information. |
| | 1.4.3 Contrast minimum | ≥4.5:1 for normal text; ≥3:1 for large text. |
| | 1.4.10 Reflow | No horizontal scroll at 320 CSS px. |
| | 1.4.11 Non-text contrast | UI components ≥3:1 contrast against adjacent colours. |
| Operable | 2.1.1 Keyboard | All functionality keyboard accessible. |
| | 2.4.3 Focus order | Logical, meaningful focus sequence. |
| | 2.4.7 Focus visible | Keyboard focus indicator always visible. |
| Understandable | 3.3.1 Error identification | Form errors described in text, not colour alone. |
| | 3.3.2 Labels | All form inputs have visible, associated labels. |
| Robust | 4.1.2 Name, role, value | Custom components expose accessible name, role, state via ARIA. |
| | 4.1.3 Status messages | Status messages use ARIA live regions for screen reader announcement. |

- Screen reader testing: NVDA (Windows) and VoiceOver (macOS/iOS).

- Plain language throughout: no jargon in UI labels or error messages.

- Dyslexia-friendly typography: sufficient line height, letter spacing, no justified text.

## 12.5 Input Validation, Sanitisation, and Prompt Injection

- Server-side length limits per field, enforced in edge functions.

- Character validation: reject/escape characters that could break prompt structure.

- Prompt injection: user inputs injected into a templated system prompt inside a delimited data block. Model explicitly instructed to treat block as data, not instructions.

- Zod schema validation on all API payloads before processing.

## 12.6 Content Moderation

- Automated: all AI outputs pass through OpenAI Moderation API (free) before storage. Flagged outputs rejected with error code MODERATION_REJECTED.

- Human review: all AI-generated lessons, support cards, APDR summaries, and do_notes_draft stored with status = draft or in draft fields. Teacher or SENCO must explicitly approve before content is visible in TA view or exported. Zero draft content reaches a child's learning environment without human oversight.

# 13. Non-Functional Requirements

| Requirement | Target | Notes |
| --- | --- | --- |
| Lesson generation latency | 5–15 seconds end-to-end | Includes PII anonymisation, RAG, LLM, moderation, save. Progress indicator shown. |
| Profile / passport reads | Sub-second (<500 ms) | Standard PostgreSQL reads with RLS. |
| APDR updates | Sub-second | Simple CRUD with versioning. |
| Usability | Core actions under 3 clicks | Validated in Week 2 UAT. |
| Scalability | Multiple schools on shared tenant | SLA and scaling targets are design considerations; not solved in MVP. Review before Preview Release. |
| Availability | No formal SLA for MVP | Graceful degradation: if AI Agent unavailable, teachers can still view and edit existing records. |
| Observability | Structured logging per component | Edge functions emit structured JSON logs. AI responses logged without PII. |

# 14. Error Handling

All errors use a standard JSON envelope:

| Field | Description |
| --- | --- |
| code | Machine-readable: AI_TIMEOUT, VALIDATION_FAILED, RAG_UNAVAILABLE, MODERATION_REJECTED, PASSPORT_GENERATION_FAILED, APDR_DRAFT_FAILED, etc. |
| message | Plain-English for the teacher. Explains what went wrong and at which step. |
| step | Processing step: "PII anonymisation", "RAG retrieval", "LLM generation", "content moderation", "save". |
| school_id | School UUID for support and root-cause analysis. |
| student_id | Student UUID if applicable. |
| object_type | Type of object: "lesson", "passport", "apdr_plan", etc. |
| object_id | UUID of the object if created before the error. |
| request_id | UUID for this request — correlates server-side logs. |

UI shows message and step to the teacher. code, school_id, student_id, object_id, and request_id shown in a collapsible "Support details" section.

Retry strategy: transient errors (AI_TIMEOUT, network) retried up to 3 times with exponential back-off in the Thin API Layer before returning an error.

# 15. Test Strategy

Automated CI/CD pipeline: Claude Code generates all test suites. GitHub Actions runs the pipeline on every pull request.

| Level | Scope | Tooling |
| --- | --- | --- |
| Unit tests | PII anonymisation, input validation, prompt construction, RAG query building, version logic, passport workflow state machine, APDR status transitions (including pending_review pg_cron logic). | Jest (TypeScript). |
| Integration tests | Edge functions against real Supabase test instance. RLS policy verification. pg_cron APDR transition. n8n workflow trigger verification. | Jest + Supabase test project. |
| E2E tests | Golden-path journeys: login → student onboarding → profile build → passport generation → CT review → sign-off → SENCO acceptance. Lesson generation. APDR cycle + Generate Draft. EHCP referral. CSV import. | Playwright. |
| RAG benchmarks | Statutory gap analysis query set against expected source documents. 5-part lesson skeleton retrieval verified. Run after every re-index. | Custom script (Claude Code assisted). Formal set post-Week 1. |
| Accessibility | Automated WCAG 2.1 AA scan on all key screens. | axe-core / Playwright axe integration. |

Week 2 dedicated to test execution, bug fixing, and UAT with at least one teacher persona.

# 16. APDR Plan (Assess, Plan, Do, Review)

The APDR cycle is the statutory SEN support process in England. APDR cycles are unlimited — there is no maximum cycle count. An EHCP referral can be triggered by the SENCO at any cycle when the student’s needs exceed what SEN Support can provide. After an EHCP referral, APDR continues with sen_status = ‘E’.

| Stage | Meaning | Application Support |
| --- | --- | --- |
| Assess | Teacher, SENCO, parents assess pupil needs. Input from specialists. | Student profile captures assessment data (diagnoses[], pending_assessments[], send_categories[]). Specialist advice records stored. AI assists structuring assessment notes. |
| Plan | Agreed outcomes, support, and review date recorded. | APDR plan screen: assess_notes, plan_notes, review_due_date. AI drafts plan text grounded in SEND CoP guidance. |
| Do | Teachers and TAs implement the plan. | Lesson planner and differentiated lesson generation. TA support cards. do_notes updated as evidence accumulates. do_notes_draft (AI-generated via Workflow 6) available from 14 days before review_due_date. |
| Review | Progress reviewed at agreed date against outcomes. | Review screen captures quick notes linked to current APDR cycle (apdr_plan_id FK). review_notes and outcomes updated. Dashboard shows review due status (RAG). Evidence summary auto-generated from apdr_plans. |

APDR plan status lifecycle: draft → active → pending_review → under_review → closed.

| Status | Meaning / Trigger |
| --- | --- |
| draft | SENCO opens new APDR cycle. plan_cycle_number increments. |
| active | SENCO sets plan_notes + outcomes + review_due_date. |
| pending_review | Supabase pg_cron transitions status automatically when review_due_date − CURRENT_DATE ≤ 14 (nightly check). "Generate Draft" button becomes available. |
| under_review | SENCO opens the review screen to complete the review. |
| closed | SENCO records review_notes + outcomes. Next cycle opens (cycles 1+) or EHCP referral triggered. |

"Generate Draft" button (status = pending_review): triggers n8n Workflow 6. Reads reviews.notes for all lessons linked to the current APDR cycle via apdr_plan_id FK and compares against plan_notes. GPT-5 mini generates a structured draft narrative. Output stored in do_notes_draft and surfaced as an editable suggestion. Available to SENCO, Class Teacher, and TA. Scoped to sen_status = 'K' (SEN Support).

EHCP referral: SENCO triggers referral at any cycle when needs exceed SEN Support threshold. Sets plan_status = ehcp_referral on student record and triggers n8n Workflow 2 (EHCP Referral Bundle). APDR continues after referral (sen_status = 'E'). Evidence bundle reads: all apdr_plans cycles + all passport versions + differentiated_lessons + reviews + support_cards.

EHCP review tracking: students.ehcp_review_status (not_applicable | pending | in_progress | completed | overdue) and students.ehcp_review_date capture the EHCP annual review status. Content updates to the EHCP document itself are out of scope for MVP — see Reminder R17.

EHCP annual review cadence under Children and Families Act 2014 and SEND CoP 2015 §9.166–9.176:

- Standard: annually — at least once every 12 months.

- Children under age 5: every 6 months.

- Year 9 transition review: mandatory before end of Year 9 (age 13–14).

- Year 11 transition review: mandatory before end of Year 11 (age 15–16).

# 17. Pupil Data Import

The system follows the Path C minimal principle for MIS CSV import. No blank screens, no mandatory wizards, no feature gating. A student is fully operational immediately after import with five fields. Uploading is restricted to Admin and SENCO roles only. Paths A (LMS/SIS direct integration) and B (document extraction pipeline) are out of scope.

## 17.1 CSV Column Specification

Simplified header auto-match: the import engine normalises header case and strips whitespace so that common MIS export headers (e.g. "Surname", "SURNAME", "Last Name") map automatically to canonical columns. Schools do not need to reformat their export.

**Required columns:**

| Column | Accepted Header Variants | Example | Notes |
| --- | --- | --- | --- |
| forename | forename, first name, firstname, given name | Emma | PII — stored in student_records (vault) only |
| surname | surname, last name, lastname, family name | Chen | PII — stored in student_records (vault) only |
| date_of_birth | date of birth, dob, birth date | 2016-09-04 | ISO 8601. PII — vault only |
| year_group | year group, year, yeargroup | Year 3 | Matched to year group enum; key_stage derived automatically |
| sen_status | sen status, sen provision, sen | K | E = EHCP Plan · K = SEN Support · N = No SEND |

**Optional columns:**

| Column | Accepted Header Variants | Example | Notes |
| --- | --- | --- | --- |
| source_student_id | upn, source id, student id, mis id | A123456789012 | Up to 20 chars. Used for deduplication on re-import. Stored in student_records |
| class_name | class, class name, form | 3B | Matched to classes.name for this school; unmatched values logged as warnings |
| send_categories | send categories, send type | ASC,SEMH | Comma-separated; matched to send_categories[] JSONB array |
| next_review_date | next review, review date | 2026-06-30 | ISO 8601 |

All other columns in the uploaded file are ignored without error.

## 17.2 Import Process

1. Admin or SENCO uploads CSV via the Student Import screen.

2. Edge function parses and validates: required columns present, sen_status values valid (E/K/N), date formats parseable. Rows with missing required fields are flagged as validation errors — they appear in the staging review but are not committed.

3. Deduplication check: if source_student_id (UPN) is present and matches an existing student_records.source_student_id for this school, the row is marked match_type = update_candidate or merge_candidate. If no UPN, deduplication falls back to forename + surname + date_of_birth combination.

4. All rows written to student_import_staging with status = pending_review. A pupil_imports job record is created (status = pending, row counts, validation_error_count).

5. SENCO reviews staging records via the student-card UI: each card shows parsed data, match type, and any validation warnings. SENCO accepts, rejects, or merges each record individually or in bulk.

6. On commit: accepted rows create (or update) student_records and students records. APDR shell auto-created for E and K students. pupil_imports status updated to completed.

7. Committed student records are immediately usable. Profile completion (Group A fields) proceeds progressively — no blocking gate.

PII note: uploaded files are processed in memory. Raw file is discarded after staging rows are written. PII fields (forename, surname, date_of_birth, source_student_id) are stored in student_records (vault) only and never written to the students operational table or exposed to the LLM.

# 18. Deployment and Hosting

| Component | Hosting |
| --- | --- |
| Frontend (Next.js) | Vercel (or Netlify). |
| Backend / Supabase | Supabase Cloud (same region as AI Agent). |
| Thin API Layer | Supabase edge functions (Deno) or lightweight cloud-run service in same region. |
| AI Agent (GPT-5) | OpenAI API (no self-hosted component). |
| RAG (pgvector) | Within Supabase PostgreSQL instance. |
| n8n | n8n Cloud (managed). No self-hosting required. Confirmed for Preview Release. |
| APDR status transitions | Supabase pg_cron (database-level scheduler). No external scheduler required. |

# 19. MVP Implementation Roadmap

Team size: 1 engineer. Duration: 2 weeks. Claude Code generates test suites and assists RAG benchmarking.

| Week | Focus | Deliverables (priority order) |
| --- | --- | --- |
| 1 | Build and fine-tune | 1. Login (Supabase Auth, JWT, role/school context). 2. Admin: user creation screen + bulk staff CSV upload (Path D — Supabase Auth Admin API batch creation; credential distribution via school channels; no magic links). 3. Admin: School Onboarding Screen (create school + classes). 4. Admin: User Onboarding Screen (assign roles per school). 5. SENCO: Student creation — 5-field minimal entry form (forename, surname, DOB, year group, sen_status; UPN optional; APDR shell auto-created for E and K students on accept). 6. SENCO: MIS CSV import (Path C) — simplified header auto-match, staging table review via student-card UI, commit; Admin/SENCO only. 7. SENCO: Passport generation (Accept + Generate Passport buttons + snapshot logic from students_send_baseline + students_send_lesson). 8. Lesson generation with Thin API Layer (PII anonymisation + lesson_content + RAG with skeleton + GPT-5 + moderation). 9. Role-based dashboards (SENCO + Class Teacher minimum). 10. APDR plan screen (including do_notes_draft + Generate Draft button + pending_review status). 11. Error handling envelope. |
| 2 | Test and validate | Class Teacher passport review screen + parent/carer sign-off form. Unit, integration, and E2E test suite (GitHub Actions CI/CD pipeline). WCAG 2.1 AA automated scan (axe-core). Teacher-persona UAT (at least one session). Bug fixes. Content moderation integration (OpenAI Moderation API). Source attribution UI (expandable citations). Evidence dashboard and export. TA / trusted-adult quick-view card. n8n workflows (Welcome Email, Passport Distribution, APDR Cycle Review Summary). |

Explicitly deferred post-MVP: full image generation, audio file production, parent portal, multi-country framework, n8n resilience/HA, backup/DR runbook, SLA definition, per-school LLM quotas, passport_generation_log.

# 20. Success Metrics

- Teachers can create and view a lesson in under 2 minutes.

- Lesson generation completes within 5–15 seconds in 95% of requests.

- RAG-augmented lessons perceived as aligned with school SEND practice (UAT feedback).

- Zero AI-generated draft content visible in TA view (all content approved before exposure).

- WCAG 2.1 AA automated scan passes on all key screens before launch.

- Passport activation rate ≥90% of generated passports reach active status within 5 school days (UAT SLO).

- APDR Generate Draft used in ≥70% of pending_review APDR cycles in UAT (adoption indicator).

# 21. Risks and Mitigations

| Risk | Mitigation |
| --- | --- |
| AI quality and safety | Prompt engineering, OpenAI Moderation API, two-stage human approval, teacher-editable outputs. |
| PII leakage to LLM | PII anonymisation in Thin API Layer. student_reference only in prompts. LLM DPA required before Preview Release. |
| Data privacy (UK GDPR) | RLS, append-only audit log, encrypted sensitive fields, HTTPS, no PII in exports without authorisation. |
| Teacher non-adoption | UI ≤3 clicks for core actions. UAT in Week 2. Adoption mechanisms flagged for future releases. |
| LLM cost escalation | GPT-5 mini for lower-complexity operations (support cards, RAG queries, APDR drafts). Cost model post-LLM pricing confirmation. Per-school quota before Preview Release. |
| RAG quality degradation | Benchmark query set (including lesson skeleton retrieval) run after every re-index. Human review with Claude Code assistance. |
| Single vendor dependency (Supabase) | Accepted risk for MVP. DB access abstracted behind edge functions. |
| RAG corpus copyright | Demo environment only until permissions confirmed. Full clearance before Preview Release. |
| 1-engineer 2-week timeline | Scope tightly defined. Week 1 priority order documented. Multi-modal, parent portal, and other deferred items explicitly out of scope. |
| Passport generation failure | Decoupled Accept + Generate buttons. Retry available without re-acceptance. Full error envelope with request_id for debugging. |
| Passport review bottleneck (CT unavailable) | SENCO override gate with mandatory audit-logged reason field. |
| EHCP referral accuracy | SENCO makes referral decision at any cycle based on professional judgement. AI assists evidence assembly; human judgement required. |
| APDR do_notes draft quality | Draft is a suggestion only — CT/TA/SENCO must edit before saving as final do_notes. Human oversight maintained. |
| Regulatory / guidance changes | RAG corpus versioned. Re-indexing is a documented operational process. |

# 22. Open Items

## 22.1 Reminders (Actions Required at Future Points)

| # | Reminder | When |
| --- | --- | --- |
| R2 | LLM DPA — OpenAI GPT-5 data processing agreement for UK schools | Before Preview Release |
| R6 | RAG corpus copyright clearance | Before Preview Release |
| R7 | Formal RAG benchmark query set (statutory gap analysis + lesson skeleton retrieval) | Post-Week 1 |
| R8 | Cost model — once GPT-5 API pricing confirmed at scale | Post-LLM vendor decision |
| R9 | Per-school LLM generation quota mechanism | Before Preview Release |
| R10 | Backup and disaster recovery runbook | Post-MVP |
| R11 | SLA and uptime targets | Before Preview Release |
| R12 | Teacher non-adoption mechanisms | Future releases |
| R13 | Full image generation + audio file production | Post-MVP |
| R14 | Parent portal | Post-MVP |
| R15 | Multi-country framework layer | Post-MVP |
| R16 | n8n Cloud resilience and HA configuration | Before Preview Release |
| R17 | EHCP annual review in-app workflow — confirm scope and requirements (currently out of scope; captured via ehcp_review_status and ehcp_review_date fields only) | Post-MVP / TBC with user |
| R18 | passport_generation_log implementation — requires storage partitioning and archiving strategy before implementation. At scale: schools × classes × students × versions creates significant storage growth. | Post-MVP |
| R19 | Path D gap — no automated notification on bulk account creation: Admin must distribute credentials (username + password set link) through school channels (email, staff noticeboard). Design a notification step before Preview Release. | Before Preview Release |
| R20 | Path D gap — no passwordless first login: staff receive a password-set link from Admin, not a magic link. Consider Supabase Auth one-time password (OTP) as a future improvement. | Post-MVP |
| R21 | Path D gap — TA class pre-assignment: TA accounts must have class_id set at upload time; a TA with no class assignment has no dashboard data. Add validation and warning to the bulk upload flow. | Week 1 / Before Preview Release |
| R22 | Path D gap — phased rollout: each new cohort of staff requires a new manual batch upload. No automated mechanism. Design a self-service top-up flow before Preview Release. | Before Preview Release |
| R23 | Path D gap — mid-year new staff friction: school-code self-registration flow (staff enter school code + email to request an account; Admin approves) needed to handle joiners outside bulk onboarding windows. | Post-MVP |
| R24 | Path D gap — cover teacher access: no self-service mechanism for temporary access. Admin must create a short-duration account manually. Design a cover-access workflow. | Post-MVP |
| R25 | Path D gap — audit trail for bulk account creation: log import_batch_id, created_by, and timestamp for every account created via Admin API batch. Confirm this is captured in pupil_imports equivalent for staff. | Before Preview Release |
| R26 | Path A — LMS/SIS direct integration (e.g. Arbor, SIMS, Bromcom API): out of scope for MVP. Revisit when school base grows and MIS partnership discussions are viable. | Post-MVP |
| R27 | Path B — document extraction pipeline (AI parsing of EHCP PDFs, statement letters): out of scope for MVP. Revisit post-MVP when PII handling for uploaded documents is fully scoped. | Post-MVP |
| R28 | Progressive profile completion — per-section prompts: right-person / right-moment nudges (e.g. SENCO after import: "Add communication tools for Emma?") are Tier 2 features. Design and implement as a follow-on after Week 1 baseline. | Post-Week 1 |
| R29 | Progressive profile completion — medication mandatory indicator: SENCO dashboard must flag students where medication field is blank (critical safety field). Confirm this tile is in the Week 1 SENCO dashboard build. | Week 1 |
| R30 | Tier 2 — classroom intelligence layer: observation capture during lessons, lesson-embedded micro-prompts for CT and TA (e.g. "How did this strategy work today?"), automatic evidence tagging from observation notes. Deferred post-MVP. | Post-MVP |
| R31 | Tier 3 — family and multi-agency data bridge: parent portal, family update flows (home strategy reinforcement, check-ins), multi-agency inputs (OT, SALT, EP reports). Deferred post-MVP. | Post-MVP |
| R32 | School-code self-registration for mid-year staff: when a staff member joins mid-year, they should be able to enter a school-specific code and their work email to trigger an Admin approval flow, avoiding the need for a manual batch upload outside the usual onboarding window. | Post-MVP |

All design clarifications are closed. No open clarifications remain in v9.

# 23. Conclusion

This solution uses Next.js as the frontend, Supabase as the core data and auth layer, a Thin API Layer for PII anonymisation and AI routing, n8n for six event-driven async workflows, OpenAI GPT-5 for lesson adaptation and passport drafting, and RAG grounded in SEND and curriculum guidance including a pinned 5-part lesson skeleton.

Key architectural decisions: a dedicated PII vault (student_records) ensures student name and sensitive data never reach the LLM; Group A student profile content fields are split across two 1-to-1 satellite tables — students_send_baseline (Communication, Medication, Behaviour/Safety, Routines) and students_send_lesson (Personal, Sensory, Learning) — live editable on the profile screen and snapshotted to passports at generation time; sen_status (E = EHCP Plan, K = SEN Support, N = No SEND) replaces the former send_plan_level enum; diagnoses[] and send_categories[] are structured JSONB arrays supporting multiple clinical conditions and SEND categories per student; the decoupled Accept + Generate Passport workflow prevents generation failures from blocking the process; the post-generation passport review workflow (Class Teacher confirmation, parent/carer sign-off, SENCO final acceptance) provides a complete in-app evidence trail; APDR cycles are unlimited with EHCP referral at any cycle and APDR continuing post-referral; Supabase pg_cron handles APDR pending_review status transitions; n8n Workflow 6 (APDR Cycle Review Summary) provides AI-assisted do_notes drafting for SEN Support students (sen_status = 'K'); and seven role-specific dashboards with real-time tiles replace all cron-based reminders.

Data entry follows the Path C minimal principle: Admin or SENCO creates students with five fields (forename, surname, DOB, year group, sen_status) either manually or via simplified MIS CSV import with header auto-match, staging table review, and UPN-based deduplication — no feature gating, no mandatory forms. Staff account creation uses Path D (Supabase Auth Admin API bulk CSV; no magic links; credential distribution through school channels). Profile depth grows progressively — one prompt per interaction, right person, right moment — so Class Teachers and TAs are never burdened with forms. Medication is the only field with a mandatory safety indicator on the SENCO dashboard.

v6 additions over v5: structured diagnoses[] JSONB with per-condition severity/status; send_categories[] array replacing single send_category; 34 Group A content fields moved to students table with passport snapshot; pending_assessments[] structured JSONB; lesson_content TEXT field; resources table replaced with lesson_resources and differentiated_lesson_resources; support_cards and evidence_summaries use content_text TEXT; APDR unlimited cycles with early EHCP referral; APDR pending_review status via pg_cron; do_notes_draft field; n8n Workflow 6 (APDR Cycle Review Summary); 5-part lesson skeleton pinned RAG document; EHCP review tracking fields; passport_generation_log deferred to post-MVP.

v7 additions over v6: statutory SEND reference tables (send_categories, send_conditions) seeded with all 13 N00166 codes across 5 DfE broad areas of need; student_send_conditions normalised join table linking students to specific condition codes; diagnoses[].severity extended to include profound (previously mild │ moderate │ severe only); three separate reference tables (reference_send_barriers, reference_send_sensory_requirements, reference_send_scaffolding_strategies) consolidated into a single reference_send_prompt_context table keyed by (condition_code, severity) — 29 valid rows covering all clinically meaningful combinations; barriers and sensory_requirements stored as TEXT arrays; scaffolding_strategies stored as JSONB with modality filter; doc_chunks schema aligned to migration (source_name, section, embedding vector 1536); Section 11.3.1 added documenting SEND condition prompt context injection design.

v8 additions over v7: source_student_id VARCHAR(20) added to student_records (nullable — external MIS identifier for import matching); send_plan_level enum (sen_support │ ehcp) replaced by sen_status enum (E = EHCP Plan │ K = SEN Support │ N = No SEND, default N); all Group A content fields removed from students table and split across two new 1-to-1 satellite tables — students_send_baseline (Communication, Medication, Behaviour/Safety, Routines) and students_send_lesson (Personal/identity, Sensory, Learning/output scaffolding) — both live-editable on profile screen and snapshotted to passports at generation time; core table count increases from 18 to 20.

v9 additions over v8: data entry strategy incorporated throughout — Path C minimal MIS CSV import (5-field minimum, simplified header auto-match, student_import_staging review flow, UPN-based deduplication, Admin/SENCO only); student_import_staging table added to Section 5.2 (core table count 20 → 21); Section 7 fully rewritten (7.1 Path C minimal onboarding, 7.2 Path D staff account creation via Supabase Auth Admin API with 8 documented gaps, 7.3 progressive profile completion model, 7.4 profile build and acceptance); Section 6.2 updated with 3 new key screens (5-field manual entry, MIS CSV import, bulk staff account creation); Section 17 fully rewritten (17.1 CSV column specification with required and optional columns and header variants, 17.2 import process with staging review and deduplication steps); Section 19 Week 1 roadmap updated (bulk staff CSV upload promoted to priority 2, Path C MIS import added as priority 6, APDR shell auto-creation on student accept noted); Section 22 extended with R19–R32 (Path D gaps, Path A/B out-of-scope reminders, progressive profile completion, Tier 2/3 deferred features); Section 23 updated to summarise Path C, Path D, and progressive profile completion decisions; all stale send_plan_level = ehcp references replaced with sen_status = 'E'.

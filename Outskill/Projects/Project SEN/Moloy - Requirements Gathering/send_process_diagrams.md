# SEND Teacher Support MVP — Business Process & Architecture Diagrams
**Version 3.0 · April 2026**

> Swim lanes use sequence diagrams (each actor = one lane).
> Technical layer shown as `Note over` blocks beneath business steps.
> Gaps annotated as `Note right of` callouts.
> Block diagram shows full system architecture.

---

## Diagram 1 — School & User Onboarding

### Narrative
The Super Admin creates a school record and the initial Admin user. Admin then builds out the school: classes first, then user accounts for all staff. Every user receives a welcome email via n8n Cloud. On first login, Supabase Auth enriches the JWT with school_id and role, and RLS becomes active immediately — no student data is accessible until profiles exist.

```mermaid
sequenceDiagram
    participant SA as Super Admin
    participant SYS as System (Supabase + n8n)
    participant ADM as School Admin
    participant STF as SENCO / Staff

    SA->>SYS: Create school record (name, URN, local authority)
    SYS-->>SA: School created. student_reference sequence initialised.
    SA->>SYS: Create Admin user (email + temporary password)
    SYS-->>ADM: Welcome email via n8n Cloud

    ADM->>SYS: Log in. Set permanent password.
    ADM->>SYS: Create classes (name, year group, academic year)
    ADM->>SYS: Create user accounts. Assign roles (SENCO, Teacher, TA, etc.)
    SYS-->>STF: Welcome emails via n8n Cloud

    STF->>SYS: Log in. JWT enriched with school_id + role.
    SYS-->>STF: Role-based dashboard displayed. RLS active.

    Note over SA,SYS: TECHNICAL: schools + classes + users + user_roles tables in Supabase.<br/>RLS enforces school_id isolation from first login.<br/>n8n_user (restricted DB account) used for welcome email trigger only.

    Note right of SA: GAP: No MIS integration (SIMS, Arbor, Bromcom).<br/>School and class data entered manually or via CSV only.
    Note right of ADM: GAP: No automated school domain or URN verification<br/>against DfE register.
```

---

## Diagram 2 — Student Profile Creation & Acceptance

### Narrative
The SENCO initiates every student record — either manually or by CSV import. All school staff with the student assigned collaborate to build the profile including the 34 Group A content fields (communication, sensory, behaviour, learning, routine, contacts). Real name and PII live only in `student_records` and are never used outside that screen. The Class Teacher sends the completed profile for SENCO review; the SENCO accepts, which unlocks passport generation. Every field change is audit-logged.

```mermaid
sequenceDiagram
    participant SENCO
    participant CT as Class Teacher
    participant TA
    participant SYS as System (Supabase)

    SENCO->>SYS: Initiate student profile (manual entry or CSV import)
    SYS-->>SENCO: Skeleton record created. student_reference auto-generated (e.g. Student 001).

    SENCO->>SYS: Enter PII — full name, DOB, parent/carer details (student_records table)
    SENCO->>SYS: Enter send_categories[], diagnoses[], pending_assessments[], plan cycle (students table)

    CT->>SYS: Add classroom observations, strategies, early warning signs (Group A fields)
    TA->>SYS: Add support notes, sensory toolkit observations (Group A fields)

    CT->>SYS: Click Send for Review. plan_status: pending_review.
    SYS-->>SENCO: Dashboard tile flagged — profile pending review.

    SENCO->>SYS: Review all sections. Click Accept. plan_status: accepted.
    SYS-->>SENCO: Generate Passport button unlocked.

    Note over SENCO,SYS: TECHNICAL: student_records (PII vault) — strictest RLS.<br/>No Admin or Super Admin access. All 34 Group A content fields on students table (non-PII).<br/>diagnoses[] = structured JSONB per condition. send_categories[] = multiple CoP categories.<br/>Every field save written to audit_log via audit_writer DB user (INSERT only).

    Note right of SENCO: GAP: Specialist reports (EP, SALT, CCT) typed manually by SENCO.<br/>No document ingestion or parsing from PDF reports.
    Note right of CT: GAP: No parent/carer input portal.<br/>Parent and carer input collected entirely offline.
    Note right of TA: GAP: No student voice capture workflow in-app.<br/>Student voice recorded offline and entered by SENCO.
```

---

## Diagram 3 — Passport Generation, Review & Activation

### Narrative
Generation is triggered separately from acceptance — the two are deliberately decoupled so a failed generation never locks the process. The Thin API Layer anonymises all inputs before anything leaves the system. GPT-5 drafts all 8 passport sections grounded in retrieved SEND guidance, with mandatory source attribution. At generation, all 34 Group A content fields, send_categories[], diagnoses[], pending_assessments[], and medication are snapshotted from the students table. Content moderation runs automatically before saving. After generation, the passport enters a structured review workflow: Class Teacher confirms review (with optional notes), parent/carer sign-off is recorded in-app, and the SENCO gives final acceptance before the passport goes live to all staff.

```mermaid
sequenceDiagram
    participant SENCO
    participant CT as Class Teacher
    participant TA
    participant API as Thin API Layer
    participant RAG as RAG (pgvector)
    participant AI as GPT-5 (full)
    participant MOD as Moderation API
    participant SYS as Supabase
    participant N8N as n8n Cloud

    SENCO->>API: Click Generate Passport
    API->>API: Validate inputs. Replace name with student_reference. Strip all PII.
    API->>RAG: Query pgvector — send_categories[] + diagnoses[] + key stage
    RAG-->>API: Top-k guidance chunks + source metadata (framework, section)
    API->>AI: Prompt: student_reference + clinical data + RAG chunks
    AI-->>API: Draft 8 passport sections with source attribution per section
    API->>MOD: Content moderation check (OpenAI Moderation API — free)
    MOD-->>API: Pass or Fail

    alt Generation succeeds
        API->>SYS: Save passport (status: generated, version++, snapshot all Group A fields + send_categories[] + diagnoses[])
        SYS-->>CT: Dashboard tile: "Passport pending your review"
        SYS-->>SENCO: Dashboard tile: "Passport generated — awaiting CT review"

        rect rgb(230, 244, 255)
            Note over CT,SYS: CLASS TEACHER REVIEW
            CT->>SYS: Read all 8 passport sections
            CT->>SYS: Click "Confirm Review". Optionally add free-text review notes.
            SYS-->>SYS: passport.status = class_teacher_reviewed
            SYS-->>SENCO: Dashboard tile: "Passport ready for acceptance"
        end

        rect rgb(230, 255, 230)
            Note over CT,SYS: PARENT/CARER SIGN-OFF (not a gate — can be any time after generation)
            CT->>SYS: Record sign-off — parent/carer name, confirmation date, contact notes
            Note over CT,SYS: OR TA or SENCO records sign-off
            SYS-->>SYS: parent_carer_name + confirmation_date + contact_notes + recorded_by stored
        end

        rect rgb(255, 255, 220)
            Note over SENCO,SYS: SENCO FINAL ACCEPTANCE
            SENCO->>SYS: Review passport + CT notes + sign-off details
            SENCO->>SYS: Click "Accept Passport"
            SYS-->>SYS: passport.status = active. Archive previous version.
            SYS-->>SENCO: Passport active — visible to all authorised staff.
        end

    else Generation fails
        SYS-->>SENCO: Error envelope shown — code, step, request_id. Retry button active.
    end

    SENCO->>N8N: Mark passport ready for distribution
    N8N-->>N8N: Generate print-ready PDF
    N8N-->>SENCO: PDF emailed to cover and supply staff

    Note over API,AI: TECHNICAL: student_reference only ever reaches GPT-5.<br/>PII re-linked via student_id key lookup server-side after generation.<br/>All 34 Group A fields + clinical data snapshotted to passport at generation time.<br/>Up to 3 retries with exponential back-off on timeout.<br/>All review and sign-off events written to audit_log.

    Note right of SENCO: GAP: No in-app PDF preview before email distribution.
    Note right of CT: NOTE: CT review is a gate. SENCO can override if CT unavailable<br/>(override audit-logged with mandatory reason).
```

---

## Diagram 4 — Lesson Generation & Approval

### Narrative
The teacher defines the lesson objective and optionally provides their undifferentiated lesson content (lesson_content field). The Thin API Layer handles all PII stripping and prompt construction, including injecting the 5-part lesson skeleton from RAG as structural guidance. GPT-5 full is used for the differentiated lesson itself; GPT-5 mini handles the simpler support card. All AI output is moderated before it is saved. Teacher-uploaded resources are stored in lesson_resources; AI-generated resources (text, image prompts, audio scripts) are stored in differentiated_lesson_resources. The teacher reviews and approves the draft before the TA can see it — zero unreviewed AI content reaches a child's learning environment.

```mermaid
sequenceDiagram
    participant CT as Class Teacher
    participant API as Thin API Layer
    participant RAG as RAG (pgvector)
    participant AI as GPT-5
    participant MOD as Moderation API
    participant SYS as Supabase
    participant TA

    CT->>SYS: Create lesson record (subject, key stage, curriculum objective, optional lesson_content)
    CT->>SYS: Upload lesson resources to lesson_resources (documents, images, figures)
    CT->>API: Request AI lesson generation
    API->>API: Validate. Strip PII. Build templated prompt with student_reference + clinical context.
    API->>RAG: Query — subject + key stage + send_categories[] + 5-part lesson skeleton (pinned)
    RAG-->>API: SEND guidance chunks + lesson skeleton + source attribution
    API->>AI: GPT-5 full — generate differentiated lesson + image prompts using skeleton structure
    AI-->>API: Draft lesson + resources (text + image prompts)
    API->>MOD: Content moderation check
    MOD-->>API: Pass or Fail
    API->>SYS: Save differentiated_lesson (status: draft). Store rag_chunk_ids.
    API->>SYS: Save AI resources to differentiated_lesson_resources (text, image_prompt, audio_script)
    SYS-->>CT: Lesson displayed with source citations. Status: DRAFT — approval required.

    CT->>SYS: Review lesson. Edit if needed. Click Approve.
    SYS-->>SYS: differentiated_lesson.status = approved
    SYS-->>TA: Approved lesson and support card visible on TA dashboard.

    Note over API,AI: TECHNICAL: GPT-5 full for lesson generation.<br/>GPT-5 mini for support card generation (separate, cheaper call).<br/>5-part skeleton always pinned in RAG retrieval for lesson generation.<br/>lesson_resources = teacher uploads. differentiated_lesson_resources = AI outputs.<br/>rag_chunk_ids stored on differentiated_lessons for audit traceability.

    Note right of CT: GAP: No curriculum planning integration.<br/>Lesson objectives entered manually — no MIS or curriculum map link.
    Note right of TA: GAP: No TA feedback loop.<br/>TA cannot flag lesson issues back to teacher within the app.
```

---

## Diagram 5 — APDR Cycle (Assess, Plan, Do, Review)

### Narrative
The APDR cycle is the statutory SEN support process. APDR cycles are unlimited — there is no maximum. The SENCO owns the cycle; the Class Teacher, TA, and SENCO all contribute at the Do stage. 14 days before the review_due_date, Supabase pg_cron automatically transitions apdr_plans.status to pending_review — enabling the "Generate Draft" button. When clicked, n8n Workflow 6 reads all lesson reviews linked to the current APDR cycle (via apdr_plan_id FK on reviews) and compares against plan_notes to draft do_notes. The SENCO can trigger an early EHCP referral at any cycle when the student's needs exceed SEN Support. APDR continues after EHCP referral (send_plan_level = ehcp).

```mermaid
sequenceDiagram
    participant SENCO
    participant CT as Class Teacher
    participant TA
    participant SYS as System (Supabase + pg_cron + Dashboard)
    participant N8N as n8n Cloud
    participant LA as Local Authority (External)

    SENCO->>SYS: Open new APDR cycle. plan_cycle_number increments.

    rect rgb(230, 244, 255)
        Note over SENCO,SYS: ASSESS
        SENCO->>SYS: Enter assess_notes (specialist input, EP/SALT summaries)
        CT->>SYS: Contribute classroom assessment observations
    end

    rect rgb(230, 255, 230)
        Note over SENCO,SYS: PLAN
        SENCO->>SYS: Set plan_notes, agreed outcomes, review_due_date
        SYS-->>CT: APDR plan visible. Dashboard APDR tile turns Green.
    end

    rect rgb(255, 255, 220)
        Note over CT,SYS: DO
        CT->>SYS: Generate lessons. Log evidence. Update do_notes.
        CT->>SYS: Create review (linked to lesson + apdr_plan_id)
        SYS-->>CT: Dashboard "APDR evidence to log" tile appears if no do_notes update in 4+ weeks.
    end

    rect rgb(255, 245, 220)
        Note over SYS,N8N: PENDING REVIEW (auto — 14 days before review_due_date)
        SYS->>SYS: pg_cron nightly: review_due_date - today <= 14. Status → pending_review.
        SYS-->>CT: Dashboard APDR tile turns Amber. "Generate Draft" button enabled.
        CT->>N8N: Click "Generate Draft" button
        N8N->>SYS: Read reviews.notes (linked via apdr_plan_id) + plan_notes
        N8N-->>SYS: GPT-5 mini: write do_notes_draft (planned vs observed narrative)
        SYS-->>CT: do_notes_draft surfaced as editable suggestion
        CT->>SYS: Edit draft. Save as final do_notes.
        Note over CT,SYS: OR TA or SENCO edits and saves do_notes
    end

    rect rgb(255, 235, 230)
        Note over SENCO,SYS: REVIEW
        CT->>SYS: Submit review_notes and outcomes
        SYS-->>SENCO: Dashboard APDR tile turns Red if overdue.
        SENCO->>SYS: Complete review. Set outcomes. Status → closed.
    end

    alt Needs exceed SEN Support threshold (any cycle)
        SENCO->>SYS: Trigger early EHCP referral
        SYS->>SYS: plan_status = ehcp_referral. ehcp_referral_triggered_at + by recorded.
        SYS->>N8N: Trigger EHCP Referral Bundle workflow (Workflow 2)
        N8N->>SYS: Read all APDR cycles + all passport versions + differentiated_lessons + reviews + support_cards
        N8N-->>SENCO: Statutory evidence bundle assembled and delivered
        SENCO->>LA: Submit EHCP referral package to Local Authority
        Note over SENCO,SYS: APDR continues after referral (send_plan_level = ehcp)
    else Needs met — continue SEN Support
        SENCO->>SYS: Open next cycle (cycle_number++)
    end

    Note over SYS,N8N: TECHNICAL: apdr_plans versioned (append-only). Unlimited cycles. No maximum.<br/>pg_cron: Supabase database-level nightly scheduler (not n8n).<br/>Workflow 6 scoped to send_plan_level = sen_support.<br/>EHCP Bundle (Workflow 2) reads: apdr_plans + passports + differentiated_lessons + reviews + support_cards.<br/>n8n_user SELECT only on specific tables. Dashboard RAG: Green >14 days, Amber ≤14 days, Red = overdue.

    Note right of SENCO: GAP: No parent/carer involvement in APDR cycle within the app.<br/>All parent input collected and recorded offline.
    Note right of LA: GAP: No direct LA system integration.<br/>Evidence bundle delivered by email only — no portal upload.
```

---

## Diagram 6 — Evidence Export & EHCP Referral Bundle

### Narrative
Two distinct workflows share the evidence assembly pattern. On-demand export is triggered by the SENCO for any purpose (annual reviews, governor reports, specialist referrals). The EHCP Referral Bundle is triggered by the SENCO at any cycle when needs exceed threshold — not limited to a specific cycle number. It assembles the full statutory evidence trail: all APDR cycles, all passport versions, differentiated lessons, reviews, and support cards. In both cases, n8n uses only a restricted read-only database account — it never touches the PII vault.

```mermaid
sequenceDiagram
    participant SENCO
    participant SYS as Supabase
    participant N8N as n8n Cloud
    participant LA as Local Authority (External)

    rect rgb(230, 244, 255)
        Note over SENCO,N8N: ON-DEMAND EVIDENCE PACK EXPORT (Workflow 1)
        SENCO->>SYS: Request evidence pack for a student
        SYS->>N8N: Trigger Evidence Pack Export workflow
        N8N->>SYS: Query lessons + reviews + passport + specialist advice (n8n_user account)
        SYS-->>N8N: Records returned
        N8N->>SYS: Fetch PDFs from Supabase Storage
        N8N->>N8N: Bundle into ZIP
        N8N-->>SENCO: ZIP delivered by email to school admin
    end

    rect rgb(255, 235, 230)
        Note over SYS,LA: EHCP REFERRAL BUNDLE — Triggered by SENCO at any cycle (Workflow 2)
        SENCO->>SYS: Trigger EHCP referral (plan_status = ehcp_referral)
        SYS->>N8N: plan_status = ehcp_referral event fires
        N8N->>SYS: Query all APDR cycles + all passport versions + differentiated_lessons + reviews + support_cards
        SYS-->>N8N: Full statutory evidence set returned
        N8N->>N8N: Assemble EHCP evidence bundle
        N8N-->>SENCO: Bundle delivered — SENCO reviews before submission
        SENCO->>LA: Submit to Local Authority
    end

    Note over N8N,SYS: TECHNICAL: n8n Cloud managed — no self-hosted infra.<br/>n8n_user has SELECT only on: apdr_plans, passports, differentiated_lessons, reviews, support_cards, lessons.<br/>No access to student_records (PII vault) — PII never in export bundle.<br/>EHCP referral can be triggered at any cycle — no cycle cap.

    Note right of N8N: GAP: No direct LA portal integration.<br/>No EHCP form pre-population from system data.
    Note right of SENCO: GAP: No in-app tracking of LA decision timeline<br/>(statutory 4-week window post-referral).
```

---

## Diagram 7 — System Architecture Block Diagram

### Narrative
Six layers: Users → Frontend → Thin API Layer (security boundary) → AI Layer + Data Layer → Workflow Layer. The Thin API Layer is the critical security and compliance boundary — nothing reaches the AI layer without passing through it. The PII vault (`student_records`) is isolated within the data layer with the strictest RLS. Supabase pg_cron handles time-based APDR status transitions at the database level. n8n Cloud operates event-driven only (6 workflows), using a restricted read-only database account.

```mermaid
flowchart TD
    USERS["USERS\nSuper Admin · Admin · SENCO\nClass Teacher · TA · Trusted Adult · Cover Teacher"]

    subgraph FE["FRONTEND — Next.js on Vercel"]
        UI["Role-Based Dashboards\nProfile · Passport · Lesson\nAPDR (Generate Draft) · Review · Evidence Export\nPassport Review · Sign-Off Form"]
    end

    subgraph THIN["THIN API LAYER — Supabase Edge Functions (Deno)"]
        direction LR
        VAL["Zod\nValidation"] --> ANON["PII\nAnonymisation"] --> PC["Prompt\nConstruction"] --> ROUTE["AI Router\n+ Retry (3x)"]
    end

    subgraph AILAY["AI LAYER — OpenAI"]
        direction LR
        GPT5F["GPT-5 Full\nLesson · Passport · APDR Evidence"]
        GPT5M["GPT-5 Mini\nSupport Cards · APDR Draft · RAG Queries"]
        MODAPI["Moderation API\nFree · All AI outputs"]
        EMBED["text-embedding-3\nRAG Corpus Indexing"]
    end

    subgraph DATA["DATA LAYER — Supabase Cloud"]
        direction TB
        AUTH["Auth + JWT\n+ RLS Policies"]
        PG["PostgreSQL\nAll App Tables"]
        PIIV["student_records\nPII Vault\nStrictest RLS"]
        VEC["pgvector\nSEND Guidance Corpus\n+ 5-Part Lesson Skeleton\n(pinned RAG doc)"]
        STOR["Storage\nPDFs · Images · Assets"]
        CRON["pg_cron\nAPDR pending_review\ntransition (nightly)"]
    end

    subgraph WF["WORKFLOW LAYER — n8n Cloud (Managed)"]
        N8N["6 Event-Driven Workflows\n1. Evidence Pack Export\n2. EHCP Referral Bundle (any cycle)\n3. New User Welcome Email\n4. Passport Distribution to Cover Staff\n5. Specialist Advice Sync\n6. APDR Cycle Review Summary (do_notes_draft)"]
    end

    USERS --> FE
    FE -->|"CRUD via Supabase client"| DATA
    FE -->|"AI generation requests"| THIN
    THIN -->|"Lesson / Passport / APDR Evidence"| GPT5F
    THIN -->|"Support cards / APDR draft / queries"| GPT5M
    THIN -->|"Corpus indexing"| EMBED
    GPT5F & GPT5M -->|"All outputs moderated"| MODAPI
    MODAPI -->|"Pass — save to DB"| DATA
    EMBED -->|"Vectors stored"| VEC
    VEC -->|"Top-k chunks + skeleton"| THIN
    DATA -->|"Events trigger workflows"| WF
    WF -->|"Read-only queries (n8n_user)"| DATA
    CRON -->|"Nightly APDR status transition"| PG
```

---

## Gap Summary

| # | Gap | Process | Severity | Notes |
|---|---|---|---|---|
| G1 | No MIS integration (SIMS, Arbor, Bromcom) | Onboarding | High | Manual CSV only for MVP. Major adoption friction for schools already using MIS. |
| G2 | No school URN / domain verification | Onboarding | Low | Admin could enter incorrect school details. No DfE register check. |
| G3 | Specialist reports not ingested | Profile | High | EP, SALT, CCT reports typed manually by SENCO. High effort, error-prone. |
| G4 | No parent/carer input portal | Profile / APDR | High | All parent input offline. CoP requires parent involvement — no digital audit trail. |
| G5 | No student voice capture workflow | Profile | Medium | Offline. CoP §6.65 requires documented student voice every term. |
| G6 | No in-app PDF preview before distribution | Passport | Medium | SENCO cannot preview print-ready passport before n8n emails it. |
| G7 | Parent/carer sign-off recorded in-app but consent is offline | Passport | Low | Sign-off name, date, and contact notes recorded by CT/TA/SENCO in app. Physical or verbal consent remains offline — no digital signature or portal confirmation from parent/carer. |
| G8 | No curriculum / MIS integration for lesson objectives | Lesson | Medium | Teachers enter objectives manually. No link to class curriculum plan. |
| G9 | No TA feedback loop | Lesson | Low | TA cannot flag lesson issues back to teacher within the app. |
| G10 | No direct LA system integration | APDR / Evidence | High | Evidence bundle emailed only. No portal upload or EHCP form pre-population. |
| G11 | No LA decision timeline tracker | EHCP | Medium | 4-week statutory LA decision window not tracked in-app. |
| G12 | No EHCP in-app review workflow | EHCP | Low | EHCP annual review managed entirely outside the app for MVP. Captured via ehcp_review_status and ehcp_review_date fields only. |

### Priority for Post-MVP Roadmap
- **G1** (MIS integration) and **G4** (parent portal) are the highest-value gaps for adoption and CoP compliance.
- **G3** (report ingestion) is the highest effort-saver for SENCOs.
- **G10** (LA integration) unlocks full statutory workflow digitisation.
- **G7** downgraded to Low — in-app sign-off record provides audit trail for consent details.
- **G12** downgraded to Low — EHCP review status and date captured in students table; full in-app workflow deferred to post-MVP (Reminder R17).

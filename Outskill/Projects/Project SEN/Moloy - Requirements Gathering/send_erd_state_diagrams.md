# SEND Teacher Support MVP — ERD & State Diagrams
**Version 4.0 · May 2026**

> All diagrams are Mermaid — render in any Mermaid-compatible viewer (VS Code, GitHub, Obsidian, etc.).
> ERD shows key fields only; full field list is in the Solution Design §5.2.
> State diagrams cover entity states (data model) and screen/business-process flows (user perspective).

---

## 1. Entity Relationship Diagram

### Narrative
Three tiers of isolation: **Schools → Users/Classes** (setup, no student data); **Students + Student_Records** (PII vault separated from operational data — students table holds clinical profile, EHCP fields, and home/emergency fields; Group A content fields split across two 1-to-1 satellite tables: students_send_baseline and students_send_lesson); **Generated artefacts** (passports, lessons, APDR, support cards — all scoped to school and student via RLS). The `audit_log` receives events from every entity but is written exclusively by the `audit_writer` DB role. `lesson_resources` and `differentiated_lesson_resources` replace the former `resources` table.

**SEND reference tables** (`send_categories`, `send_conditions`) hold the 5 DfE broad areas of need and all 13 statutory N00166 condition codes — seeded at deployment, never edited by users. `student_send_conditions` is the normalised join table linking a student to their specific condition codes; it complements `students.send_categories[]` JSONB (denormalised snapshot kept for LLM prompt performance). `reference_send_prompt_context` holds one row per `(condition_code, severity)` combination (29 rows total) and is queried by the Thin API Layer at lesson generation time to inject condition-specific barriers, sensory requirements, and scaffolding strategies into the LLM prompt. `doc_chunks` is the pgvector store for the SEND guidance corpus and pinned 5-part lesson skeleton. All reference/RAG tables are lookup-only from the application perspective.

```mermaid
erDiagram
    SCHOOLS {
        uuid id PK
        string name
        string urn
        string local_authority
        timestamp created_at
    }
    CLASSES {
        uuid id PK
        uuid school_id FK
        string name
        string year_group
        string academic_year
        uuid lead_teacher_id FK
    }
    USERS {
        uuid id PK
        uuid school_id FK
        string full_name
        string email
        timestamp created_at
    }
    USER_ROLES {
        uuid id PK
        uuid user_id FK
        uuid school_id FK
        enum role
        uuid class_id FK
    }
    STUDENT_RECORDS {
        uuid id PK
        uuid school_id FK
        uuid student_id FK
        string source_student_id
        string full_name
        date date_of_birth
        string parent_1_name
        string parent_1_contact
        string parent_1_preferred_channel
        timestamp updated_at
    }
    STUDENTS {
        uuid id PK
        uuid school_id FK
        uuid class_id FK
        string student_reference
        string year_group
        string key_stage
        jsonb send_categories
        int plan_cycle_number
        enum plan_status
        enum sen_status
        jsonb diagnoses
        jsonb pending_assessments
        timestamp ehcp_referral_triggered_at
        uuid ehcp_referral_triggered_by FK
        enum ehcp_review_status
        date ehcp_review_date
        array emergency_contact_roles
        text home_school_communication_channel
        int version
        timestamp version_at
    }
    STUDENTS_SEND_BASELINE {
        uuid id PK
        uuid student_id FK
        uuid school_id FK
        text communication_critical_note
        array accepted_response_methods
        array communication_tools_on_desk
        jsonb wristband_system
        array aac_tools
        int processing_time_seconds
        text medication
        array de_escalation_steps
        boolean physical_intervention_permitted
        array safe_adult_contact_order
        text restorative_method
        int restorative_wait_time_minutes
        array early_warning_signs
        array safe_adults
        array adults_to_avoid
        text arrival_protocol
        text carpet_transition_steps
        text pre_break_routine
        text reentry_process
        text end_of_day_checkin
        timestamp updated_at
    }
    STUDENTS_SEND_LESSON {
        uuid id PK
        uuid student_id FK
        uuid school_id FK
        array interests
        array motivators
        array strengths
        array aspirations
        array sensory_tools_on_desk
        text self_selection_rule
        array lesson_non_negotiables
        array heavy_work_activities
        text heavy_work_frequency
        array accepted_output_formats
        array scaffold_types
        int task_max_steps
        text timer_type
        timestamp updated_at
    }
    PASSPORTS {
        uuid id PK
        uuid student_id FK
        uuid school_id FK
        int version
        timestamp version_at
        enum status
        jsonb send_categories_snapshot
        jsonb diagnoses_snapshot
        jsonb pending_assessments_snapshot
        text medication_snapshot
        text communication_critical_note
        text medication
        jsonb wristband_system
        array accepted_response_methods
        array communication_tools_on_desk
        array aac_tools
        int processing_time_seconds
        array de_escalation_steps
        boolean physical_intervention_permitted
        array safe_adult_contact_order
        text restorative_method
        int restorative_wait_time_minutes
        array early_warning_signs
        array interests
        array motivators
        array strengths
        array aspirations
        array safe_adults
        array adults_to_avoid
        array sensory_tools_on_desk
        text self_selection_rule
        array lesson_non_negotiables
        array heavy_work_activities
        text heavy_work_frequency
        text arrival_protocol
        text carpet_transition_steps
        text pre_break_routine
        text reentry_process
        text end_of_day_checkin
        array accepted_output_formats
        array scaffold_types
        int task_max_steps
        text timer_type
        array emergency_contact_roles
        text home_school_communication_channel
        uuid class_teacher_reviewed_by FK
        timestamp class_teacher_reviewed_at
        text class_teacher_review_notes
        uuid parent_carer_signoff_recorded_by FK
        string parent_carer_name
        date parent_carer_confirmation_date
        text parent_carer_contact_notes
        uuid created_by FK
    }
    LESSONS {
        uuid id PK
        uuid school_id FK
        uuid student_id FK
        uuid class_id FK
        string subject
        string key_stage
        text curriculum_objective
        text context_notes
        text lesson_content
        uuid created_by FK
        timestamp created_at
    }
    LESSON_RESOURCES {
        uuid id PK
        uuid lesson_id FK
        uuid school_id FK
        enum resource_type
        text content_text
        string storage_url
        timestamp created_at
    }
    DIFFERENTIATED_LESSONS {
        uuid id PK
        uuid lesson_id FK
        uuid school_id FK
        uuid student_id FK
        int version
        timestamp version_at
        enum modality
        array rag_chunk_ids
        enum status
        uuid reviewed_by FK
        timestamp reviewed_at
    }
    DIFFERENTIATED_LESSON_RESOURCES {
        uuid id PK
        uuid differentiated_lesson_id FK
        uuid school_id FK
        enum resource_type
        text content_text
        string storage_url
        timestamp created_at
    }
    SUPPORT_CARDS {
        uuid id PK
        uuid student_id FK
        uuid school_id FK
        int version
        timestamp version_at
        text content_text
        enum status
        uuid reviewed_by FK
        timestamp reviewed_at
    }
    APDR_PLANS {
        uuid id PK
        uuid student_id FK
        uuid school_id FK
        int cycle_number
        date cycle_date
        text assess_notes
        text plan_notes
        text do_notes
        text do_notes_draft
        text review_notes
        text outcomes
        date review_due_date
        enum status
        uuid created_by FK
        int version
        timestamp version_at
    }
    REVIEWS {
        uuid id PK
        uuid student_id FK
        uuid school_id FK
        uuid lesson_id FK
        uuid apdr_plan_id FK
        date review_date
        text notes
        uuid created_by FK
    }
    EVIDENCE_SUMMARIES {
        uuid id PK
        uuid student_id FK
        uuid school_id FK
        enum summary_type
        text content_text
        timestamp generated_at
        uuid reviewed_by FK
        timestamp reviewed_at
    }
    AUDIT_LOG {
        uuid id PK
        string event_type
        uuid actor_user_id FK
        uuid school_id FK
        uuid student_id
        string object_type
        uuid object_id
        json diff_json
        timestamp event_at
    }
    PUPIL_IMPORTS {
        uuid id PK
        uuid school_id FK
        enum import_type
        enum status
        json error_log
        uuid imported_by FK
        timestamp imported_at
    }
    STUDENT_IMPORT_STAGING {
        uuid id PK
        uuid import_batch_id FK
        uuid school_id FK
        jsonb raw_row
        jsonb parsed
        string upn
        string surname
        string forename
        date dob
        string year_group
        enum sen_provision
        string sen_type_primary
        enum match_type
        uuid matched_student_id
        jsonb diff
        enum status
        jsonb validation_errors
        timestamp created_at
        uuid reviewed_by FK
        timestamp reviewed_at
    }
    SEND_CATEGORIES {
        serial id PK
        string name
        timestamp created_at
    }
    SEND_CONDITIONS {
        serial id PK
        string code
        string description
        int category_id FK
        string notes
        timestamp created_at
    }
    STUDENT_SEND_CONDITIONS {
        serial id PK
        uuid student_id FK
        int condition_id FK
        date identified_date
        text notes
        timestamp created_at
    }
    REFERENCE_SEND_PROMPT_CONTEXT {
        serial id PK
        string condition_code FK
        enum severity
        array barriers
        array sensory_requirements
        jsonb scaffolding_strategies
        timestamp created_at
    }
    DOC_CHUNKS {
        uuid id PK
        string source_name
        string section
        text content
        vector embedding
        timestamp created_at
    }

    SCHOOLS ||--o{ CLASSES : "contains"
    SCHOOLS ||--o{ USERS : "has staff"
    SCHOOLS ||--o{ USER_ROLES : "scopes"
    SCHOOLS ||--o{ STUDENTS : "has"
    SCHOOLS ||--o{ STUDENT_RECORDS : "holds PII for"
    SCHOOLS ||--o{ PUPIL_IMPORTS : "logs"
    SCHOOLS ||--o{ STUDENT_IMPORT_STAGING : "stages imports for"

    PUPIL_IMPORTS ||--o{ STUDENT_IMPORT_STAGING : "batches"

    CLASSES ||--o{ STUDENTS : "groups"
    CLASSES ||--o{ USER_ROLES : "scoped to"
    CLASSES ||--o{ LESSONS : "has"
    USERS ||--o{ USER_ROLES : "has role via"
    USERS ||--o{ LESSONS : "creates"
    USERS ||--o{ DIFFERENTIATED_LESSONS : "approves"
    USERS ||--o{ SUPPORT_CARDS : "approves"
    USERS ||--o{ APDR_PLANS : "creates"
    USERS ||--o{ REVIEWS : "creates"
    USERS ||--o{ EVIDENCE_SUMMARIES : "reviews"
    USERS ||--o{ PASSPORTS : "reviews / signs off / creates"
    USERS ||--o{ AUDIT_LOG : "actor in"
    USERS ||--o{ PUPIL_IMPORTS : "imports"

    STUDENTS ||--|| STUDENT_RECORDS : "has PII vault"
    STUDENTS ||--|| STUDENTS_SEND_BASELINE : "has baseline profile"
    STUDENTS ||--|| STUDENTS_SEND_LESSON : "has lesson profile"
    STUDENTS ||--o{ PASSPORTS : "has"
    STUDENTS ||--o{ LESSONS : "has"
    STUDENTS ||--o{ DIFFERENTIATED_LESSONS : "has"
    STUDENTS ||--o{ SUPPORT_CARDS : "has"
    STUDENTS ||--o{ APDR_PLANS : "has"
    STUDENTS ||--o{ REVIEWS : "has"
    STUDENTS ||--o{ EVIDENCE_SUMMARIES : "has"

    LESSONS ||--o{ DIFFERENTIATED_LESSONS : "produces"
    LESSONS ||--o{ LESSON_RESOURCES : "has resources"
    LESSONS ||--o{ REVIEWS : "reviewed via"
    DIFFERENTIATED_LESSONS ||--o{ DIFFERENTIATED_LESSON_RESOURCES : "has AI resources"
    APDR_PLANS ||--o{ REVIEWS : "scopes"

    SEND_CATEGORIES ||--o{ SEND_CONDITIONS : "groups"
    STUDENTS ||--o{ STUDENT_SEND_CONDITIONS : "has conditions"
    SEND_CONDITIONS ||--o{ STUDENT_SEND_CONDITIONS : "identified in"
    SEND_CONDITIONS ||--o{ REFERENCE_SEND_PROMPT_CONTEXT : "has prompt context"
```

> **SEND reference tables** (`send_categories`, `send_conditions`) are seeded at deployment and never edited by users. `student_send_conditions` is the normalised operational join table (FK-connected). `reference_send_prompt_context` is a lookup store keyed by `(condition_code, severity)` — 29 rows; FK on `condition_code → send_conditions.code`. `doc_chunks` is the pgvector store; `differentiated_lessons.rag_chunk_ids[]` stores the chunk UUIDs used at generation time as a denormalised audit array.

> **passport_generation_log** is out of scope for MVP. At scale, generation history across schools × classes × students × versions creates significant storage requirements. See Reminder R18 in the Solution Design.

---

## 2. Entity State Diagrams

---

### 2.1 Student Profile — `students.plan_status`

**Narrative:** The SENCO initiates all profiles. Editing is collaborative (SENCO, CT, TA) across all fields including Group A content fields. The Class Teacher's "Send for Review" is the handoff to the SENCO. Any post-acceptance edit reverts to `pending_review` — protecting the SENCO's accepted baseline. `ehcp_referral` is set by the SENCO at any cycle when the student's needs exceed SEN Support.

```mermaid
stateDiagram-v2
    direction LR

    [*] --> draft : SENCO initiates profile\n(manual or CSV import)

    draft --> in_progress : Any field saved\n(SENCO / CT / TA)

    in_progress --> pending_review : Class Teacher clicks\n"Send for Review"

    pending_review --> accepted : SENCO clicks "Accept"\n[profile edited since last\npassport generation]

    pending_review --> in_progress : Profile returned\nfor further editing

    accepted --> pending_review : Any field edited\nafter acceptance\n[auto-revert]

    accepted --> ehcp_referral : SENCO triggers early\nEHCP referral\n[any cycle — needs exceed\nSEN Support threshold]

    ehcp_referral --> [*] : EHCP referral bundle\ntriggered (n8n Workflow 2)\nAPDR continues (sen_status = 'E')

    note right of draft
        Skeleton record only.
        student_reference auto-generated.
        PII entered on profile screen.
        send_categories[], diagnoses[],
        pending_assessments[] entered here.
    end note

    note right of accepted
        "Generate Passport" button unlocked.
        All Group A content fields
        (students_send_baseline +
        students_send_lesson) snapshotted
        to passport at generation.
        Profile edit after acceptance
        auto-reverts to pending_review.
    end note

    note right of ehcp_referral
        Triggered at any cycle — no cap.
        APDR continues post-referral
        (sen_status = E).
        EHCP review tracked via
        ehcp_review_status + ehcp_review_date.
    end note
```

---

### 2.2 Passport — `passports.status`

**Narrative:** Generation and profile acceptance are decoupled — a generation failure never locks the process. At generation, all Group A content fields (from students_send_baseline and students_send_lesson), send_categories[], diagnoses[], pending_assessments[], and medication are snapshotted. After generation, the passport is not yet live: it requires Class Teacher review (a gate) and SENCO final acceptance. Parent/carer sign-off can be recorded by CT, TA, or SENCO at any point from `generated` onwards — it is evidence only, not a gate.

```mermaid
stateDiagram-v2
    direction TB

    [*] --> generated : SENCO clicks "Generate Passport"\n[plan_status = accepted]\nAI drafts 8 sections · moderation passes\nAll Group A fields + clinical data snapshotted

    generated --> class_teacher_reviewed : Class Teacher clicks "Confirm Review"\n[optional free-text notes added]

    generated --> active : SENCO override\n[CT unavailable — mandatory reason\naudit-logged]

    class_teacher_reviewed --> active : SENCO clicks "Accept Passport"

    active --> archived : New passport generated\nand accepted by SENCO

    generated --> archived : New generation\nsupersedes this version

    class_teacher_reviewed --> archived : New generation\nsupersedes this version

    active --> [*]

    note right of generated
        Visible: SENCO + assigned Class Teacher only.
        CT dashboard tile: "Passport pending my review".
        SENCO tile: "Passport generated — awaiting CT review".
        Parent/carer sign-off can be recorded
        at any time from this state onwards
        (by CT, TA, or SENCO — not a gate).
        Snapshot: send_categories[], diagnoses[],
        pending_assessments[], medication,
        all Group A fields from
        students_send_baseline +
        students_send_lesson.
    end note

    note right of class_teacher_reviewed
        CT review notes visible to SENCO.
        SENCO tile: "Passport ready for acceptance".
        "Accept Passport" button enabled.
        Sign-off may or may not be recorded yet.
    end note

    note right of active
        Visible: all authorised staff.
        Previous version → archived.
        Distribution to cover staff
        triggered via n8n on SENCO action.
    end note
```

---

### 2.3 APDR Plan — `apdr_plans.status`

**Narrative:** Each APDR cycle is a separate versioned record. Cycles are unlimited — there is no maximum. The cycle progresses Assess → Plan → Do → Review. At 14 days before review_due_date, Supabase pg_cron automatically transitions status to `pending_review` — enabling the "Generate Draft" button (n8n Workflow 6). The SENCO can trigger an early EHCP referral at any cycle. After referral, APDR continues with sen_status = 'E'.

```mermaid
stateDiagram-v2
    direction LR

    [*] --> draft : SENCO opens new APDR cycle\n[plan_cycle_number increments]

    draft --> active : SENCO sets plan_notes\n+ agreed outcomes\n+ review_due_date

    active --> pending_review : pg_cron nightly check\n[review_due_date - today ≤ 14 days]\n"Generate Draft" button enabled

    pending_review --> under_review : SENCO opens\nreview screen

    active --> under_review : SENCO triggers\nearly review (any time)

    under_review --> closed : SENCO records\nreview_notes + outcomes

    state closed <<choice>>

    closed --> draft : Next cycle\n[cycle_number++]

    closed --> ehcp_terminal : SENCO triggers\nEHCP referral\n[plan_status = ehcp_referral\non student record]

    ehcp_terminal --> [*] : EHCP Referral Bundle (Workflow 2)\ntriggered · SENCO submits to LA\nAPDR continues (sen_status = 'E')

    note right of active
        CT / TA / SENCO can update do_notes.
        CT dashboard: "APDR evidence to log"
        tile (Amber) appears if no do_notes
        update in 4+ weeks.
        APDR evidence tile trigger: 4 weeks
        with no do_notes activity.
    end note

    note right of pending_review
        "Generate Draft" button available.
        n8n Workflow 6: reads reviews.notes
        (via apdr_plan_id FK) + plan_notes.
        GPT-5 mini → do_notes_draft.
        CT / TA / SENCO edit draft → save
        as final do_notes.
        Scoped to sen_status = 'K'.
    end note

    note right of under_review
        RAG colour:
        Green  = review_due_date > 14 days
        Amber = ≤ 14 days / pending_review
        Red    = overdue (CoP breach risk)
    end note

    note right of ehcp_terminal
        Triggered by SENCO at any cycle.
        No cycle cap — referral when needs
        exceed SEN Support threshold.
        Evidence bundle: all APDR cycles
        + all passport versions
        + differentiated_lessons
        + reviews + support_cards.
    end note
```

---

### 2.4 Differentiated Lesson — `differentiated_lessons.status`

**Narrative:** All AI-generated lesson content enters as `draft`. Zero draft content reaches a TA or child's learning environment without explicit teacher approval. The teacher can edit the draft before approving. AI-generated resources (text, image prompts, audio scripts) are stored in differentiated_lesson_resources. Teacher-uploaded resources are in lesson_resources.

```mermaid
stateDiagram-v2
    direction LR

    [*] --> draft : Thin API Layer saves\nAI-generated lesson\n[moderation passed]\nAI resources → differentiated_lesson_resources

    draft --> draft : Teacher edits content\nor resources\n[version stays draft]

    draft --> approved : Teacher clicks "Approve"\n[reviewed_by + reviewed_at recorded]

    approved --> [*]

    note right of draft
        Visible: Class Teacher and SENCO only.
        5-part skeleton applied by AI.
        lesson_content (if provided)
        used as undifferentiated context.
        differentiated_lesson_resources
        holds text, image_prompt, audio_script.
    end note

    note right of approved
        Visible: TA, Trusted Adult,
        Cover Teacher, all authorised staff.
        TA dashboard: "Lesson approved for delivery".
        rag_chunk_ids stored for audit traceability.
    end note
```

---

### 2.5 Support Card — `support_cards.status`

**Narrative:** Generated by the Class Teacher via the Thin API Layer (GPT-5 mini). Content stored as content_text TEXT. Same two-stage human approval pattern as differentiated lessons — no AI content reaches a TA without teacher sign-off.

```mermaid
stateDiagram-v2
    direction LR

    [*] --> draft : AI generates support card\n[GPT-5 mini · moderation passed]\ncontent_text TEXT stored

    draft --> draft : Teacher edits content

    draft --> approved : Teacher / SENCO clicks "Approve"\n[reviewed_by + reviewed_at recorded]

    approved --> [*]

    note right of approved
        TA dashboard: "New approved support card".
        Trusted Adult: visible on quick-view card.
    end note
```

---

## 3. Screen / Business Process State Diagrams

These diagrams show the **user-facing state** of key screens — what a user sees, what actions are available, and how the screen transitions between states.

---

### 3.1 Profile Build & Acceptance — Screen Flow

**Actors:** SENCO (initiates, accepts), Class Teacher (edits, sends for review), TA (edits assigned fields)

```mermaid
stateDiagram-v2
    direction TB

    state "Skeleton Profile\n[plan_status: draft]" as SKELETON
    state "Profile In Progress\n[plan_status: in_progress]" as WIP
    state "Awaiting SENCO Review\n[plan_status: pending_review]" as PENDING
    state "Profile Accepted\n[plan_status: accepted]" as ACCEPTED
    state "Generate Passport\nUnlocked" as GENERATE

    [*] --> SKELETON : SENCO: Initiate profile\n(manual entry or CSV import)

    SKELETON --> WIP : SENCO / CT / TA: Edit any field\n[audit_log entry on every save]

    WIP --> WIP : Collaborative editing continues\n[Group A content fields,\ndiagnoses[], send_categories[]]

    WIP --> PENDING : Class Teacher: "Send for Review"\n[SENCO dashboard tile fires]

    PENDING --> ACCEPTED : SENCO: "Accept"\n[profile must have been edited\nsince last passport generation]

    PENDING --> WIP : Profile returned for\nfurther editing

    ACCEPTED --> GENERATE : Accept unlocks\n"Generate Passport" button

    ACCEPTED --> PENDING : Any field edited after\nacceptance [auto-revert]\n[CT / TA notified on dashboard]

    note right of SKELETON
        student_reference auto-assigned.
        PII (name, DOB, parent/carer)
        entered on this screen by SENCO.
        Not visible to Admin or Super Admin.
    end note

    note right of WIP
        All edits version-stamped.
        Every save → audit_log.
        CT sees student on
        "My students" dashboard list.
        Group A fields (students_send_baseline
        + students_send_lesson) editable by
        SENCO, CT, and TA.
    end note

    note right of PENDING
        SENCO dashboard:
        "Profiles pending SENCO acceptance"
        tile (Amber).
    end note

    note right of ACCEPTED
        At generation: all Group A fields
        (students_send_baseline +
        students_send_lesson),
        send_categories[], diagnoses[],
        pending_assessments[], medication
        snapshotted to passport.
    end note
```

---

### 3.2 Passport Generation → Review → Activation — Screen Flow

**Actors:** SENCO (generates, accepts), Class Teacher (reviews), CT / TA / SENCO (records sign-off)

```mermaid
stateDiagram-v2
    direction TB

    state "Passport Not Yet Generated\n[plan_status: accepted]" as NOT_GEN
    state "Generation In Progress\n[spinner / loading state]" as GENERATING
    state "Generation Failed\n[error envelope shown]" as FAILED
    state "Passport: Generated\n[status: generated]" as GEN
    state "CT Review Screen\n[CT reads all 8 sections]" as CT_REVIEW
    state "CT Review Complete\n[status: class_teacher_reviewed]" as CT_DONE
    state "Sign-Off Recording\n[CT / TA / SENCO]" as SIGNOFF
    state "Passport: Active\n[status: active]" as ACTIVE

    [*] --> NOT_GEN : Profile accepted\nby SENCO

    NOT_GEN --> GENERATING : SENCO: clicks\n"Generate Passport"

    GENERATING --> GEN : Generation succeeds\n[8 sections drafted · moderation passed\n· Group A fields + clinical data snapshotted]

    GENERATING --> FAILED : Generation fails\n[error_code + step recorded]

    FAILED --> GENERATING : SENCO: clicks\n"Retry"\n[plan_status unchanged: accepted]

    GEN --> CT_REVIEW : CT: opens passport\nfrom dashboard tile\n"Passport pending my review"

    CT_REVIEW --> CT_DONE : CT: clicks\n"Confirm Review"\n[optional free-text notes added]

    GEN --> SIGNOFF : CT / TA / SENCO:\nopens sign-off form\n[independent of CT review]

    CT_DONE --> SIGNOFF : CT / TA / SENCO:\nrecords parent/carer sign-off\n[name + confirmation date +\nfree-text contact notes]

    SIGNOFF --> CT_DONE : Sign-off saved\n[recorded_by + recorded_at stored]

    CT_DONE --> ACTIVE : SENCO: clicks\n"Accept Passport"\n[CT review is gate —\nor SENCO override with reason]

    GEN --> ACTIVE : SENCO override\n[CT unavailable —\nreason audit-logged]

    ACTIVE --> [*]

    note right of NOT_GEN
        SENCO dashboard:
        "Profile accepted but no passport
        yet generated" tile (Red).
    end note

    note right of GEN
        Visible: SENCO + Class Teacher only.
        Snapshot at generation: all Group A fields
        (students_send_baseline +
        students_send_lesson),
        send_categories[], diagnoses[],
        pending_assessments[], medication.
        Sign-off can be recorded from
        this state onwards (no gate).
    end note

    note right of ACTIVE
        Visible: all authorised staff.
        Previous passport version archived.
        SENCO can trigger n8n distribution
        to cover/supply staff as next action.
    end note
```

---

### 3.3 APDR Cycle — Screen Flow (Assess → Plan → Do → Review)

**Actors:** SENCO (owns cycle), Class Teacher (contributes at every stage), TA (updates do_notes)

```mermaid
stateDiagram-v2
    direction LR

    state "New Cycle\n[apdr_plans.status: draft]" as DRAFT
    state "Plan Active\n[apdr_plans.status: active]" as ACTIVE_PLAN
    state "DO Phase\n[CT / TA logging evidence]" as DO_PHASE
    state "Pending Review\n[status: pending_review]\n[14 days before review_due_date]" as PENDING_REVIEW
    state "Under Review\n[apdr_plans.status: under_review]" as REVIEWING
    state "Review Overdue\n[dashboard RAG: Red]" as REVIEW_RED
    state "Cycle Closed" as CLOSED
    state "EHCP Referral\n[plan_status: ehcp_referral]" as EHCP_REF

    [*] --> DRAFT : SENCO opens new APDR cycle\n[plan_cycle_number++, unlimited]

    DRAFT --> ACTIVE_PLAN : SENCO sets assess_notes +\nplan_notes + review_due_date\n[CT dashboard: APDR tile turns Green]

    ACTIVE_PLAN --> DO_PHASE : CT / TA log lessons,\ngenerate resources,\nupdate do_notes

    DO_PHASE --> DO_PHASE : CT / TA / SENCO adds evidence\n[reviews linked via apdr_plan_id FK]

    DO_PHASE --> PENDING_REVIEW : pg_cron nightly:\nreview_due_date - today ≤ 14\n[dashboard tile turns Amber]

    ACTIVE_PLAN --> PENDING_REVIEW : pg_cron nightly\nautotransition

    PENDING_REVIEW --> PENDING_REVIEW : CT / TA / SENCO:\nclicks "Generate Draft"\n[n8n Workflow 6 →\ndo_notes_draft written]\nEdits and saves do_notes

    PENDING_REVIEW --> REVIEW_RED : review_due_date passed\n[dashboard tile turns Red]

    PENDING_REVIEW --> REVIEWING : SENCO opens\nreview screen

    REVIEW_RED --> REVIEWING : SENCO opens\nreview screen

    DO_PHASE --> REVIEWING : SENCO triggers\nearly review

    REVIEWING --> CLOSED : SENCO records\nreview_notes + outcomes

    CLOSED --> DRAFT : Next cycle\n[cycle_number++ — unlimited]

    CLOSED --> EHCP_REF : SENCO triggers\nEHCP referral\n[any cycle — needs\nexceed threshold]

    EHCP_REF --> [*] : n8n EHCP Referral Bundle (Wf 2)\ntriggered · SENCO submits to LA\nAPDR continues (sen_status = 'E')

    note right of DO_PHASE
        CT dashboard: "APDR evidence to log"
        tile (Amber) if no do_notes update
        in 4+ weeks.
        Reviews created here:
        reviews.lesson_id + apdr_plan_id.
    end note

    note right of PENDING_REVIEW
        "Generate Draft" button visible.
        Workflow 6: reads reviews.notes
        (linked via apdr_plan_id)
        vs apdr_plans.plan_notes.
        Output: do_notes_draft (editable).
        Scoped to sen_status = 'K'.
    end note

    note right of EHCP_REF
        Triggered at any cycle.
        No maximum cycle count.
        Evidence bundle:
        all APDR cycles + all passport versions
        + differentiated_lessons + reviews
        + support_cards.
    end note
```

---

## Diagram Index

| # | Diagram | Type | Entity / Screen |
|---|---------|------|-----------------|
| 1 | Entity Relationship Diagram | ERD | 21 core tables + 5 SEND reference/RAG tables (v5: student_import_staging added as staging layer for Path C MIS CSV import; relationships to pupil_imports and schools added) |
| 2.1 | Student Profile | Entity state | `students.plan_status` |
| 2.2 | Passport Lifecycle | Entity state | `passports.status` |
| 2.3 | APDR Plan | Entity state | `apdr_plans.status` (v2: unlimited cycles, pending_review, early EHCP referral) |
| 2.4 | Differentiated Lesson | Entity state | `differentiated_lessons.status` |
| 2.5 | Support Card | Entity state | `support_cards.status` |
| 3.1 | Profile Build & Acceptance | Screen / process flow | Profile screen (SENCO · CT · TA) |
| 3.2 | Passport Generation → Review → Activation | Screen / process flow | Passport screen (SENCO · CT · TA) |
| 3.3 | APDR Cycle | Screen / process flow | APDR screen (SENCO · CT · TA — v2: pending_review, Generate Draft) |

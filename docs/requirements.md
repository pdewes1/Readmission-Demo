# Requirements checklist

How the scenario and the briefing's criteria are met. **Built** means it runs in the trial accounts. **Designed** means it is documented only.

## The scenario

Each row is a phrase from the use case, in its order. How each one was attacked, and what broke, is in [Tests by requirement](../validation/requirements-tests.md).

| The use case asks for | Status | How it is met |
|---|---|---|
| EHR data (HL7 FHIR R4) | **Built**, invented data | FHIR R4 JSON kept raw, then typed ([Snowflake](../snowflake/README.md)) |
| ADT feeds | **Built** | HL7 v2 admit, discharge and cancel messages. Transfers are not handled ([tests](../validation/README.md)) |
| Claims | **Built**, invented data | An emergency visit seen only in claims changes a score ([Architecture](architecture.md)) |
| SDOH indicators | **Built**, invented data | Shown to the nurse as facts, never added to the score |
| FHIR-compliant integration engine (MuleSoft, Rhapsody or custom) | Partly | A small custom one in Snowflake. MuleSoft is designed ([Decisions](decisions.md)) |
| Clinical data lakehouse | **Built** | Snowflake: raw, typed, curated |
| Readmission-risk model on structured clinical features | **Built** as an index | LACE, from stay, conditions and emergency visits. It is published, not trained ([why](decisions.md)) |
| Care-gap models on structured clinical features | **Built** as rules | Versioned rules over visits, medicines, weights and ejection fraction |
| **Claude** generates clinician-facing care summaries | **Built** | Claude Sonnet 5.5, through Prompt Builder in Salesforce. Nurses see it in Agentforce and never open Claude ([Agent](../agent/README.md)) |
| Grounded in patient context | **Built** | Claude sees only that patient's facts and must cite one for every sentence. A check blocks the summary if it does not, and the brief lists any fact Claude left out |
| Grounded in evidence-based guidelines | **Built**, two statements | Claude cites the 2022 AHA/ACC/HFSA guideline for early follow-up and medication gaps. Search over a full guideline is designed |
| Care coordination console through Agentforce or API | **Built** | Agentforce panel, Care Alerts and Outreach Drafts |
| Clinical decision support and recommendations | **Built**, within limits | Who to call first, each open gap with its basis, and questions for the call. It never advises on medication |
| Automated care gap alerts | Partly | Built and run on demand. Scheduling needs an access decision ([Care alerts](../salesforce/README.md#care-alerts)) |
| Care teams across the continuum | Partly | Nurse and clinician queues, for patients going home. Primary care, skilled nursing and home health are designed |
| De-identification | **Built** | A Safe Harbor view with its own role. Needs an expert's review ([Compliance](compliance.md)) |
| Minimum necessary access | **Built** and tested | Four views, 35 columns. Claude gets no name, birth date, phone or record number |
| BAA-grade infrastructure | Designed | Trial accounts are not covered, so no real data is used |
| Clinician-in-the-loop escalation for high-acuity patients | **Built** | Red flags go to a clinician queue, and a nurse approves every draft |

### Skills the use case names

| Skill | Where to see it |
|---|---|
| FHIR interoperability | FHIR R4 resources, and HL7 v2 turned into FHIR ([files](../snowflake/README.md)) |
| Clinical NLP | Five findings from notes, by phrase matching with negation, not a language model ([scores](../validation/README.md)) |
| HIPAA and PHI compliance | Access, audit and encryption ([Compliance](compliance.md)) |
| De-identification | [`11_deidentify.sql`](../snowflake/11_deidentify.sql) |
| Clinician-in-the-loop design | Alerts, draft approval and refusals ([Agent](../agent/README.md)) |

## The briefing

| Topic | Status | Where |
|---|---|---|
| Problem, user and measures of success | Covered | [README](../README.md) |
| Architecture, with a reason for each part | Covered | [Architecture](architecture.md) |
| Data model and identity | **Built** | [Data 360](../data360/README.md) |
| Technology choices and alternatives | Covered | [Decisions](decisions.md) |
| Model, prompt, guardrails and evaluation | **Built**: 64 scored agent cases and 135 for the evidence check | [Tests by requirement](../validation/requirements-tests.md), [agent tests](../validation/agent-tests/README.md) |
| AI tools disclosed | Covered | [README](../README.md#how-ai-was-used) |
| Value, and cost to build and operate | Covered, except Salesforce licenses and Data 360 credits | [Value](value.md) |
| Scale at 10 and 100 times | Designed, not load tested | [Architecture](architecture.md) |
| Access control | **Built** | [Compliance](compliance.md) |
| Encryption | Partly: platform defaults. Shield and customer-managed keys are designed | [Compliance](compliance.md) |
| Audit trail | Partly: Snowflake logs every read, and it cannot be changed. Who opened which brief in Salesforce is designed | [Compliance](compliance.md) |
| AI trust boundaries | **Built** and tested | [Agent](../agent/README.md) |
| Data residency | Designed | [Compliance](compliance.md) |
| Regulations | Mapped; needs review by counsel | [Compliance](compliance.md) |

# Requirements checklist

How the scenario and the briefing's criteria are met. **Built** means it runs in the trial accounts. **Designed** means it is documented only.

## The scenario

| Requirement | Status | Where |
|---|---|---|
| FHIR R4 clinical data | **Built** with invented data | [Snowflake](../snowflake/README.md) |
| Clinical data lakehouse | **Built**: raw, typed, curated | [Architecture](architecture.md) |
| Discharge and transfer feed | **Built**: HL7 v2 admit, discharge and cancel messages. Transfers are not handled | [Validation](../validation/README.md) |
| Claims | **Built** with invented data. A visit seen only in claims changes a score | [Architecture](architecture.md) |
| Social needs data | **Built** with invented data, shown as facts | [Architecture](architecture.md) |
| Clinical notes (NLP) | **Built**: phrase matching with negation, not a language model | [Validation](../validation/README.md) |
| Integration engine | Partly: a small custom one in Snowflake for three message types. MuleSoft is designed | [Architecture](architecture.md) |
| Readmission risk | **Built**: LACE, a published index, not a trained model | [Decisions](decisions.md) |
| Care gap models | **Built**: versioned rules | [Snowflake](../snowflake/README.md) |
| Clinician summaries from Claude | **Built**: cited and checked | [Agent](../agent/README.md) |
| Evidence-based guidelines | Partly: each care gap shows its guideline or protocol in the brief. Guideline search is designed | [Decisions](decisions.md) |
| Console through Agentforce | **Built** | [Agent](../agent/README.md) |
| Automated care gap alerts | Partly: built and run on demand. Scheduling needs an access decision | [Salesforce](../salesforce/README.md#care-alerts) |
| Clinician escalation for high-acuity patients | **Built**: red flags go to a clinician queue | [Salesforce](../salesforce/README.md#care-alerts) |
| Minimum necessary data | **Built**: four views, 35 columns | [Compliance](compliance.md) |
| De-identification | **Built**: a Safe Harbor view with its own role. Needs an expert's review | [Compliance](compliance.md) |
| BAA-grade infrastructure | Designed. The trial accounts are not covered, so no real data | [Compliance](compliance.md) |

## The briefing

| Topic | Status | Where |
|---|---|---|
| Problem, user and measures of success | Covered | [README](../README.md) |
| Architecture, with a reason for each part | Covered | [Architecture](architecture.md) |
| Data model and identity | **Built** | [Data 360](../data360/README.md) |
| Technology choices and alternatives | Covered | [Decisions](decisions.md) |
| Model, prompt, guardrails and evaluation | **Built**: 34 scored cases | [Agent tests](../validation/agent-tests/README.md) |
| AI tools disclosed | Covered | [README](../README.md#how-ai-was-used) |
| Value, and cost to build and operate | Covered, except Salesforce licenses and Data 360 credits | [Value](value.md) |
| Scale at 10 and 100 times | Designed, not load tested | [Architecture](architecture.md) |
| Access control | **Built** | [Compliance](compliance.md) |
| Encryption | Partly: platform defaults. Shield and customer-managed keys are designed | [Compliance](compliance.md) |
| Audit trail | Partly: Snowflake logs every read, and it cannot be changed. Who opened which brief in Salesforce is designed | [Compliance](compliance.md) |
| AI trust boundaries | **Built** and tested | [Agent](../agent/README.md) |
| Data residency | Designed | [Compliance](compliance.md) |
| Regulations | Mapped; needs review by counsel | [Compliance](compliance.md) |

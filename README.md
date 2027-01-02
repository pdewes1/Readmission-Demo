# Heart Failure Readmission Care Coordination

[About me](#about-me) · [The scenario](#the-scenario) · [The goal](#the-goal) · [The challenges](#the-challenges) · [Outcomes](#outcomes-were-driving-and-measuring) · [The recommendation](#the-recommendation) · [Assumptions](#assumptions) · [What works today](#what-works-today) · [Care Coordination Agent](#care-coordination-agent) · [Architecture](#architecture) · [Trust boundaries](#trust-boundaries) · [Data 360](#data-360) · [Validation](#focused-technical-validation) · [Setup](#setup) · [Technical specifics](#technical-specifics)

## About me

Hi there! My name is Paul Dewes, and I've worked in the Salesforce ecosystem since 2019. I started in Salesforce Support on Marketing Cloud Engagement, then helped start a Marketing Cloud and Data 360 consulting practice. Today I'm a senior Solution Architect, specializing in Data 360.

For another build in the same style, see [University-Demo](https://github.com/pdewes1/University-Demo).

## The scenario

A regional health system wants fewer heart failure patients to end up back in the hospital within 30 days. Nurse care coordinators call patients after discharge, and the first few days matter most. Leadership is asking: how do we reach the right patients first, without putting patient data at risk?

> **Demo scenario.** This is a design and validation exercise for an invented health system. Every patient is synthetic. No real patient data is used, and none should ever be loaded into a trial account.

## The goal

- High-risk patients hear from a nurse within 2 business days of discharge.
- They are seen within 7 days.
- Nurses spend their time on patients, not on gathering data.

## The challenges

- **The picture is scattered.** Discharges, medications, weights and follow-up visits sit in different systems.
- **Everyone looks urgent.** Without a consistent score and clear gaps, nurses choose who to call by hand.
- **Records are duplicated.** The same patient can appear under a hospital number and a clinic number, and a wrong match is dangerous.
- **The rules are strict.** Patient data and AI raise HIPAA questions that shape what can run where.

## Outcomes we're driving and measuring

| Outcome | How we'll know |
|---|---|
| High-risk patients are reached sooner | Share contacted within 2 business days goes up |
| Follow-up visits happen | Share seen within 7 days goes up |
| Fewer patients come back | 30-day readmissions, compared with units that have not started |
| Faster isn't careless | Nurse edits and rejections per brief, and zero uncited statements |

## The recommendation

Score patients and find care gaps in Snowflake, where the clinical history lives. Share only what outreach needs with Data 360, using zero copy. Then give each coordinator an Agentforce agent that turns that into a short, cited brief and an outreach draft, which a nurse approves.

| Today | With this design |
|---|---|
| Opens several systems to prepare for one call | Reads one brief where every line cites a recorded fact |
| Decides who to call from memory or a spreadsheet | Works a list ordered by red flags, then risk |
| Finds a missing medication or visit by chance | Sees each care gap with the rule behind it |

### Why this fits

| Challenge | How the recommendation answers it |
|---|---|
| The picture is scattered | Snowflake brings the history together, and Data 360 reads the result live |
| Everyone looks urgent | One published index (LACE) and versioned rules, applied the same way to everyone |
| Records are duplicated | Data 360 identity resolution with strict matching; uncertain pairs go to a person |
| The rules are strict | Prediction stays outside Salesforce AI services, and the agent only restates recorded facts |

**The value case:** about $217,000 net a year for an illustrative hospital with 1,000 heart failure discharges, before licenses, data platform use and build cost. It breaks even if reaching a patient cuts readmission by about 4.8%. [Inputs and weak points](docs/value.md)

## Assumptions

- **Early contact reduces readmissions.** The evidence is mixed, so a pilot has to measure it against a comparison group.
- **The clinical rules are right.** Score weights, code mappings and thresholds are simplified and need a clinician's review.
- **The AI use is permitted.** A customer should get written confirmation from Salesforce and its own counsel.

## What works today

The data foundation, the agent and the care alerts are built. Alerts run on demand; starting them from a discharge is designed. [Every requirement, and how far each is met](docs/requirements.md)

| Piece | Status |
|---|---|
| FHIR R4 pipeline in Snowflake: raw, typed, curated | **Built** |
| LACE score and versioned care-gap rules | **Built** |
| Zero-copy link to Data 360, with no stored password or key | **Built**, four live streams |
| Live discharge showing up in Data 360 | **Built** |
| Least-privilege roles | **Built** |
| Patient and clinical records in Salesforce | **Built** as custom objects, because the trial has no Health Cloud licenses |
| **Claude** writes each care summary, citing the patient's facts and the heart failure guideline | **Built**: Claude Sonnet 5.5 through Prompt Builder |
| Care Coordination Agent, which shows the summary after an evidence check | **Built**, scored with 64 [Testing Center cases](validation/agent-tests/README.md); Apex tests not run yet |
| Outreach drafts a nurse approves or rejects | **Built** |
| Salesforce records streaming into Data 360 | **Built**, six streams |
| Identity resolution in Data 360 | **Built**: 76 patient records became 36 people |
| Clinical records linked to the unified person | **Built**: all 714 records link to one person each |
| Care gap alerts, with red flags routed to a clinician queue | **Built**, run on demand |
| Alerts that start on a schedule or from a discharge, search over full guidelines | Designed. A daily schedule was tested and failed on access |
| Claims, social needs and clinical notes, as FHIR | **Built** with invented data |
| HL7 v2 discharge feed (ADT), with bad messages refused | **Built** |
| De-identified data set for analysts | **Built**; needs an expert's review |
| Log of who read patient data, and why | **Built** in Snowflake |
| A live EHR, a health plan feed, MuleSoft, Health Cloud licenses | Production context, not built |

## Care Coordination Agent

An Agentforce employee agent for nurse care coordinators. It never talks to patients, and nothing it writes reaches a patient without the nurse.

| Action | What it does |
|---|---|
| Get discharge worklist | Lists who to contact, red flags first |
| Get patient brief | Red flags, a cited summary, care gaps and questions for the call |
| Explain the score | Shows the recorded inputs and points behind the LACE score |
| Look up one detail | Answers a single question about a patient without opening a full brief |
| Save outreach draft | Saves a draft for the nurse to approve or reject. Sends nothing |

**Rules find the gap, and the model only writes it up.** A check blocks the summary if a sentence has no valid citation, or a number or listed drug its facts do not contain. The nurse then sees the recorded facts instead. [How it works, guardrails and files](agent/README.md)

## Architecture

```mermaid
flowchart TB
  subgraph Context[Production context, not built]
    direction LR
    EHR[EHR, health plan] -.-> MULE[MuleSoft]
  end
  subgraph SF[Snowflake: built]
    direction LR
    ADT[HL7 v2 discharge messages] --> BRONZE
    BRONZE[Raw FHIR JSON] --> SILVER[Typed tables] --> GOLD[LACE score, care gaps, cited facts]
    GOLD --> SHARE[Four shared views]
  end
  subgraph D360[Data 360: built]
    direction LR
    STREAMS[Four live Snowflake streams] --> ID[Identity resolution]
    CRMS[Six Salesforce streams] --> ID
    ID --> PERSON[Unified person with linked clinical records]
  end
  subgraph AF[Agentforce: built]
    direction LR
    LOOK[Flow lookup] --> PROMPT[Claude writes the summary] --> CHECK[Evidence check] --> AGENT[Agent]
  end
  Context -.-> SF
  SF -->|zero copy| D360
  D360 -->|live query| AF
  AF -->|draft| NURSE[Nurse approves or rejects]
```


*Solid arrows run today. Dotted arrows are designed or production context.*

- **The Snowflake data stays in Snowflake.** Data 360 reads four views live. Nothing is written back, and the only copy kept in Salesforce is the brief text in a saved draft. The sample records in Salesforce are a separate copy, loaded to stand in for Health Cloud.
- **Snowflake ranks the list.** It calculates the score and care gaps.
- **Salesforce gets people called.** The nurse reads the brief, saves a draft and approves or rejects it there.

[Architecture in detail](docs/architecture.md) · [Every choice and what was rejected](docs/decisions.md)

## Trust boundaries

- **Prediction stays out of Salesforce AI services.** Salesforce's HIPAA terms restrict using them to predict an individual's health outcome. This one rule shaped the design.
- **Data 360 sees four views only.** Its Snowflake role is refused the clinical tables. Tested.
- **No stored secrets.** Data 360 signs in to Snowflake with Salesforce as the identity provider.
- **The model that writes the brief gets no name,** birth date, phone or record number. The facts are still PHI, and the agent itself does see names.
- **Nurse in the loop.** Outreach is a draft until a nurse approves it, and the agent cannot approve one.

[Security, audit, residency and regulations](docs/compliance.md)

## Data 360

- **Zero copy:** four live streams read directly from Snowflake, 35 columns in all.
- **Identity resolution:** exact birth date, first name, last name and phone. It merged 76 patient records from Snowflake and Salesforce into 36 people and kept a pair of twins apart.
- **Linked records:** encounters, conditions, medications, observations, care gaps, scores and cited facts all link to the unified person.
- **Live by design:** acceleration is off, so a change in Snowflake shows up in the next query.

[Streams, keys and match rules](data360/README.md)

## Focused technical validation

**The question:** when a patient is discharged in Snowflake, does Data 360 see the right score and care gaps without copying anything?

**The answer: yes.** The patient was absent before discharge. After it, the next Data 360 query returned a LACE score of 14, high risk and five care gaps. Row counts matched Snowflake on all four streams.

- **38 of 38 checks pass:** scripted patients, keys, data integrity, claims, guidelines, notes and de-identification. They caught all 14 deliberate errors.
- **Every requirement was attacked, not only demonstrated.** [What broke, and what was fixed](validation/requirements-tests.md)
- **The access boundary holds:** the Data 360 role reads the shared views and is refused the clinical tables.
- **What it doesn't show:** clinical benefit, prediction accuracy or performance at scale.

[Method, results and what the tests changed](validation/README.md)

## Setup

1. **Snowflake:** run the scripts in order and confirm every check passes. [Steps](snowflake/README.md)
2. **Data 360:** connect Snowflake with identity provider sign-in, then create the four streams. [Steps](data360/README.md)
3. **Agent:** deploy the Flows, prompt, check and agent. [Steps](agent/README.md#set-it-up)
4. **Try the live discharge:** follow the [demo script](docs/demo-script.md).

Use trial accounts and the synthetic data only.

## Technical specifics

| Topic | Where |
|---|---|
| Data flow, data model, scale at 10 and 100 times | [Architecture](docs/architecture.md) |
| Technology choices | [Decisions](docs/decisions.md) |
| Prompt, guardrails, evaluation | [Agent](agent/README.md) |
| Streams, keys, identity resolution | [Data 360](data360/README.md) |
| Access, PHI, audit, regulations | [Compliance](docs/compliance.md) |
| Value case and its weak points | [Value](docs/value.md) |
| Requirements checklist | [Requirements](docs/requirements.md) |
| Test method and results | [Validation](validation/README.md) |
| Patient and clinical objects | [Salesforce](salesforce/README.md) |
| Scripts | [Snowflake](snowflake/README.md) |
| Running it | [Demo script](docs/demo-script.md) |

### How AI was used

Claude helped draft the design, SQL, Flows, Apex, prompt, sample data and documentation, and helped configure and test the trial accounts. A Claude model also writes the summary inside the agent.

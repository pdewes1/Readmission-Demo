# Architecture

## Principle

Clinical data stays in one governed store. Salesforce receives only what a coordinator needs to act. Prediction happens outside Salesforce, because Salesforce's HIPAA terms restrict using its AI services to predict an individual's health outcome (see [Decisions](decisions.md)).

## Data flow

| Step | Production | This build |
|---|---|---|
| Intake | MuleSoft validates HL7 v2 and FHIR, and drops unneeded PHI | Invented FHIR R4 JSON loaded by script. HL7 v2 discharge messages are checked and turned into FHIR by a [procedure](../snowflake/10_adt_feed.sql) |
| Raw | Append-only JSON with source and load time | Same (`BRONZE`) |
| Typed | Latest version of each resource | Same (`SILVER`) |
| Curated | LACE, care gaps, worklist, cited facts | Same (`GOLD`), refreshed by one procedure |
| Share | Zero copy to Data 360 | Same: four views, direct access, acceleration off |
| Identity | Match rules with a human review queue | One strict match rule, run on demand. The review queue is designed |
| Linked records | Clinical records on the unified person | Built: 714 records, using standard objects where they exist ([details](../data360/README.md)) |
| Action | Discharge event starts a Flow | Built on demand: a Flow raises [care alerts](../salesforce/README.md#care-alerts) and the nurse asks the agent. Starting it from a discharge is designed |
| Brief | Agent with guideline search | Built: Flow reads Data 360, Claude writes a summary that cites patient facts and guideline statements, a small Apex check verifies it ([details](../agent/README.md)) |
| Console | Health Cloud | Custom patient and clinical objects, because the trial org has no Health Cloud licenses ([details](../salesforce/README.md)) |
| Feedback | Contact and visit outcomes return to Snowflake | Designed |

## Shared data

| View | Primary key | Rows | Purpose |
|---|---|---|---|
| `SHARE.PATIENT` | `PATIENT_ID` | 41 | Identity and contact details for people being worked, plus clinic registrations to match |
| `SHARE.WORKLIST` | `ENCOUNTER_ID` | 34 | Who to call, by when, and in what order |
| `SHARE.CARE_GAP` | `CARE_GAP_ID` | 96 | Each gap with its rule ID, version and basis |
| `SHARE.FACT` | `FACT_ID` | 515 | One citable sentence per recorded fact, including the points behind each score |

## What each source adds

| Source | Used for |
|---|---|
| EHR (FHIR R4) | LACE, care gaps and most facts |
| Discharge feed (HL7 v2 ADT) | Admissions, discharges and cancelled discharges |
| Claims (FHIR ExplanationOfBenefit) | Emergency visits elsewhere, which count toward LACE, and pharmacy fills |
| Social needs (FHIR Condition, Z codes) | Facts for the brief. They do not change the score |
| Clinical notes (FHIR DocumentReference) | Five coded findings. The note text stays in Snowflake |

**Claims changed a decision.** Minh Tran scores 9 from hospital data. A claim shows an emergency visit at another hospital, which makes it 10, the high-risk line. Claims often arrive weeks late, so a missing claim is never treated as proof that something did not happen.

## Identity resolution

Match on exact birth date, first name, last name and normalized phone.

- Five clinic registrations merge with their hospital record.
- One pair of twins shares a surname, birth date and phone. They stay apart because first name is required.
- A missed match costs a duplicate. A false match shows one patient's record as another's. Uncertain pairs go to a person.

**Known limit:** scores run before identity resolution, so an emergency visit recorded under a clinic number does not count toward LACE. In production, a master patient ID has to reach Snowflake before scoring.

## Late and corrected data

Every change arrives as a new version and the old one is kept. Cancelling a discharge removes the patient from the worklist. This is tested in `snowflake/09_live_demo.sql`.

## Measured in this build

| Step | Time |
|---|---|
| Recalculate all tables after a discharge | 9 to 16 seconds |
| Check a discharge message and write it as FHIR | 3 to 4 seconds, once 11 |
| Query the worklist from Data 360 | About 1 second |
| Agent reply | About 15 to 30 seconds |

These come from a handful of runs on 168 invented patients. They are not a load test.

## At 10 and 100 times the volume

| Area | Now | 10 times | 100 times |
|---|---|---|---|
| Sharing | Query federation | File federation for large tables | File federation, partitioned, with summary tables |
| Scoring | Full refresh | Only changed patients | Changed patients, plus an event path for discharges |
| Events | Alert Flow, run on demand | Queue with retry | Partitioned by facility, replay tested |
| AI | A brief for each flagged patient | Smaller model where tests allow | Redraft only when facts change |
| What limits it | Build time | Identity review queue | Nurse capacity: raise the threshold, not the alert count |

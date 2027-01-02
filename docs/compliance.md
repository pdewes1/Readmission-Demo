# Security and compliance

This is a design position, not legal advice. Rows about regulation come partly from general knowledge and need review by counsel.

## Built today

- **Access.** Two narrow Snowflake roles. The Data 360 role reads four views and is refused the clinical tables. The agent does not sign in to Snowflake at all: it reads through Data 360 as the nurse. A second role, limited to one function, is unused.
- **No stored secret.** Data 360 signs in to Snowflake through Salesforce as identity provider.
- **Minimum data.** Four views of 35 columns. Free-text notes are not shared.
- **Agent.** Five actions, no delete, no way to approve its own draft. Drafts are private to their owner, and status changes are kept in field history.
- **Care alerts.** Red flags go to a clinician queue and care gaps to a coordination queue. The bell notification carries counts, never patient details.
- **History.** Raw records are append-only by design. The demo reset script deletes its own rows, which production would not allow.

## PHI by zone

| Zone | Holds | Control |
|---|---|---|
| Snowflake | Full record | Role-based access; row and column policies in production |
| Data 360 | What outreach needs, including name and phone | Tag-based policies (designed) |
| Summary model | Facts and fact IDs, no name, birth date, phone or MRN | Built in Flow |
| Agent model | The nurse's questions and the brief, including names | Salesforce Trust Layer. Salesforce states masking is off for agents |
| Saved draft | A copy of the brief, with the name | Private sharing, field history |

A record with a patient key is pseudonymized. It is **still PHI**. Safe Harbor de-identification would require removing all 18 identifier types.

## Encryption

| Where | In transit | At rest |
|---|---|---|
| Snowflake | TLS | Encrypted by default. Customer-managed keys are designed and need the Business Critical edition |
| Salesforce and Data 360 | TLS | Shield Platform Encryption on briefs, drafts and alerts is designed, not turned on |

A production account holding PHI needs Snowflake Business Critical or higher and a signed BAA with each vendor. The trial accounts have neither, which is one reason no real data may be loaded.

## Audit trail (designed)

Field history on drafts works today. There is no single, unchangeable log yet.

Record who, which patient, why, which fact IDs, prompt and model version, output, and the nurse's decision. Combine Trust Layer audit data with Shield event logs and export them to write-once storage.

## Data residency (designed)

Keep Salesforce, Snowflake and MuleSoft in the same US region. For EU patients, deploy a separate regional stack and confirm where the model is served first.

## Regulations

| Framework | Asks for | Where the design answers |
|---|---|---|
| HIPAA Privacy Rule | Minimum necessary use, with a treatment exception | Data is trimmed anyway |
| HIPAA Security Rule | Access control, audit, encryption | Roles, tag policies, Shield, TLS, customer-managed keys |
| Breach Notification, HITECH | Notice after a breach of unsecured PHI | Encryption, and per-patient logs to scope an incident |
| BAAs | An agreement with each vendor touching PHI | Salesforce, Snowflake, and MuleSoft on its covered infrastructure |
| FDA decision support guidance | Clinicians can review the basis of a recommendation | Citations and visible score drivers; counsel to confirm non-device status |
| Section 1557 | No discrimination through care decision tools | Compare missed cases by race, sex, age, language and payer |
| 42 CFR Part 2 | Extra consent for substance use records | Excluded at intake in version one |
| 21 CFR Part 11 | Controls on records used for FDA requirements | Likely out of scope: this is not an FDA-regulated record |
| State and exchange laws | Consent rules that vary by state | Consent checked before sharing across organizations |

# Decisions

| Need | Choice | Rejected, and why |
|---|---|---|
| Clinical storage | Snowflake with SQL | Loading everything into Data 360: more PHI copies and higher credit use. Databricks: equally valid, better if heavy machine learning is planned |
| Share with Salesforce | Data 360 zero copy | Nightly ETL: stale copies and a second place to secure |
| Sign-in between them | Salesforce as identity provider, no stored secret | Password or key pair: something to store, rotate and leak |
| Readmission risk | LACE in SQL | Einstein Prediction Builder: restricted by Salesforce's HIPAA terms. A trained model: synthetic data gives it nothing real to learn |
| Care gaps | Versioned SQL rules | Gaps found by a language model: not repeatable, hard to audit |
| One patient record | Data 360 identity resolution | Custom matching or an enterprise MDM: justified only if one already exists |
| Care summary | Prompt Builder with Claude on Bedrock | Direct model API: masking and audit would need rebuilding, plus another agreement |
| Assistant | Agentforce with fixed steps | LangGraph: flexible, but we would own permissions, hosting and logs |
| Guideline search | Data 360 retriever | A separate vector store: another system to secure for a few dozen passages |
| Intake | MuleSoft (production) | Custom HL7 parser: edge cases are not worth owning |

## The decision that shaped the rest

Salesforce's Business Associate Addendum restrictions (page updated November 30, 2026) say customers may not use Einstein Services "to infer, predict or interpret an individual's medical or health diagnosis, condition, status, program eligibility, or outcome." The list includes Prompt Builder, Prediction Builder and Agentforce Employee Agent.

- **Prediction runs in Snowflake.** Salesforce receives a finished score.
- **The agent restates recorded facts and drafts outreach.** It does not score, diagnose or decide eligibility.
- **One question stays open.** Summarizing could be argued to "interpret" a condition. A real customer should clear this with Salesforce and its own counsel.

Source: <https://www.salesforce.com/company/legal/business-associate-addendum-restrictions>

## Views and saved tables

Rules live in views. Each is also saved as a table that the next step reads. With views alone, reading the four shared views took about 30 seconds, almost all of it query planning; with saved tables, about 1 second. The cost is that new data appears only after a refresh. In production a scheduled task or dynamic tables would do that.

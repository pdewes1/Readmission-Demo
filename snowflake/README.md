# Snowflake setup for the readmission demo

All patients are invented. Never load real patient data into a trial account.

**Tested in Snowflake on December 29, 2026:** scripts 01 to 06, all 23 checks in `08`, the score-driver function under its own role, the discharge, cancel and reset steps in `09`, and the Data 360 connection with four live streams. **Rerun on December 30, 2026** after score facts were added: all 23 checks pass, with 41 patients, 34 worklist rows, 96 care gaps and 475 facts. **January 2, 2027:** claims, social needs, notes, the discharge feed, the de-identified view and the audit view were added. Guideline statements followed. All 38 checks pass and facts are now 515. Weights in pounds, readings entered in error, cancelled visits and impossible dates are now handled, after [boundary tests](../validation/requirements-tests.md) found they were not. **Not run:** the MCP server and token options in `07`, which the agent does not need.

## Run order

Paste each file into a SQL file in Snowsight Workspaces and choose **Run all** (Cmd+Shift+Return). For `08`, run one statement at a time, since only the last result is shown.

| File | What it does |
|---|---|
| `01_setup.sql` | Warehouse, spending limit, schemas, two narrow roles |
| `02_sample_data.sql` | 12 scripted patients, 6 clinic registrations, 150 background patients |
| `03_bronze_fhir.sql` | Builds FHIR R4 JSON and lands it raw |
| `04_silver.sql` | Typed views, a saved table of each, and the pseudonymous patient key |
| `04b_clinical_notes.sql` | Finds five coded findings in note text |
| `05_gold.sql` | LACE, care gaps, worklist, cited facts (including the points behind each score), and the refresh command |
| `06_share_with_data360.sql` | Four views for Data 360, plus the login (commented out) |
| `10_adt_feed.sql` | HL7 v2 discharge feed: checks each message, then writes FHIR |
| `11_deidentify.sql` | De-identified view and its analyst role |
| `12_audit.sql` | Who read patient data, and why |
| `08_checks.sql` | Every row should say PASS. Stop here if one doesn't |
| `07_agent_tool.sql` | Unused alternative: a score-driver function and MCP server. The agent reads score facts through Data 360 instead |
| `09_live_demo.sql` | Discharge, cancel and reset. Run one block at a time |

On the day of a demo, rerun `02` and `03`, then run `call READMIT.GOLD.REFRESH_TABLES();` and `08`. All dates move up to today.

## Views and saved tables

Each step is a view that holds the logic, plus a saved table ending in `_t` that the next step reads. With views alone, Snowflake spent about 30 seconds planning a read of the four shared views. With saved tables it takes about 1 second.

The trade-off: new data shows up only after `gold.refresh_tables()` runs. In production, a scheduled task or dynamic tables would do this.

## Connect Data 360

1. Data Cloud Setup > External Integrations > Other Connectors > **New** > Snowflake.
2. Choose **Identity Provider Based** and copy the external ID. **Keep the form open**: reopening it creates a new ID, and the Snowflake user must then be updated to match.
3. Fill in the user block at the end of `06`, run it, then enter `DATA360_SVC` as the username, with your Snowflake account URL. Choose `READMIT_WH`, test, then save.
4. Create one data stream for each view:

| View | Category | Primary key |
|---|---|---|
| `SHARE.PATIENT` | Profile | `PATIENT_ID` |
| `SHARE.WORKLIST` | Other | `ENCOUNTER_ID` |
| `SHARE.CARE_GAP` | Other | `CARE_GAP_ID` |
| `SHARE.FACT` | Other | `FACT_ID` |

5. **Turn off Enable acceleration** on each stream. Acceleration caches data on a schedule, so your live discharge might not show up.

If `READMIT_WH` is missing from the warehouse list, check its type. The trial first created it as an adaptive warehouse, which the list left out; `01` now asks for a standard one. The form also keeps its first list, so start a new form after changing the warehouse.

## Identity resolution

Match on exact birth date, first name, last name and normalized phone.

- `P901` to `P905` should merge with `P001` to `P005`.
- `P906` (Dora Whitfield) must **not** merge with `P009` (Dana). They are twins with the same surname, birth date and phone. Leave first name out of the rule and they merge, which makes a strong demo moment.

## Who shows what

| Patient | Demonstrates |
|---|---|
| P001 Rosa Alvarez | High risk, three care gaps. Main demo patient |
| P002 James Okafor | Red flag: up 3.1 kg since discharge |
| P003 Helen Park | Low risk, nothing to do |
| P004 Irene Novak | Preserved ejection fraction, so the medication rule stays silent |
| P005 Carl Bennett | Missing drug class with a recorded reason, so no gap |
| P006 Samir Haddad | Red flag: diuretic stopped and not replaced |
| P007, P008 | Hospice, and discharged 45 days ago: both left off the list |
| P009 Dana Whitfield | No weight recorded, and a note says there is no scale at home |
| P010 Minh Tran | LACE 9 becomes 10 because of an emergency visit seen only in claims |
| P011 Samuel Reed | Goes home during the live demo |
| P012 Marta Castillo | No ejection fraction: reports missing data instead of guessing |

## If you ever connect the agent directly

**Not used in this build.** Score facts reach the agent through zero copy, so it needs no Snowflake sign-in or token. Salesforce's example registers MCP servers with an OAuth client ID and secret and no user sign-in. Snowflake's built-in OAuth signs in a user. They may not fit without a separate identity provider.

If it isn't working in two hours, use Option B in `07`. The Apex callout is a POST to `/api/v2/statements`:

```json
{
  "statement": "select READMIT.AGENT.SCORE_DRIVERS(?)",
  "bindings": {"1": {"type": "TEXT", "value": "PATIENT_KEY"}},
  "warehouse": "READMIT_WH",
  "role": "AGENT_TOOL_CALLER"
}
```

## Known limits

- **Scores run before identity resolution.** An emergency visit recorded under a clinic number would not count toward LACE. In production, a master patient ID has to reach Snowflake before scoring.
- **Clinical content is unreviewed.** LACE weights, code mappings and thresholds are from general knowledge and simplified.
- **A patient key is still PHI.** It is pseudonymized, not de-identified.
- **Due dates skip weekends but not holidays.**
- **"Active" means ordered,** not that the patient is taking the medication.
- **This proves the pipeline, not patient benefit.** Do not quote accuracy or outcomes from it.

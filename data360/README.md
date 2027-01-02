# Data 360

## Streams

Four streams read Snowflake views live. All use direct access with **acceleration off**, so nothing is cached.

| Stream | Snowflake view | Category | Primary key | Rows |
|---|---|---|---|---|
| Readmit Patient | `SHARE.PATIENT` | Profile | `PATIENT_ID` | 41 |
| Readmit Worklist | `SHARE.WORKLIST` | Other | `ENCOUNTER_ID` | 34 |
| Readmit Care Gap | `SHARE.CARE_GAP` | Other | `CARE_GAP_ID` | 96 |
| Readmit Fact | `SHARE.FACT` | Other | `FACT_ID` | 490 |

## Connect to Snowflake

1. In Data Cloud Setup, open **Other Connectors > New > Snowflake**.
2. Choose **Identity Provider Based** and copy the external ID. **Keep the form open:** reopening it creates a new ID.
3. Fill in the user block at the end of [`06_share_with_data360.sql`](../snowflake/06_share_with_data360.sql) and run it.
4. Enter `DATA360_SVC` and your account URL, choose `READMIT_WH`, test, then save.
5. Create the streams above.

No password or key is stored on either side.

## Check it

```sql
SELECT 'patient' AS v, COUNT(*) AS n FROM Readmit_Patient__dll
UNION ALL SELECT 'worklist', COUNT(*) FROM Readmit_Worklist__dll
UNION ALL SELECT 'care_gap', COUNT(*) FROM Readmit_Care_Gap__dll
UNION ALL SELECT 'fact', COUNT(*) FROM Readmit_Fact__dll
```

## Salesforce streams

Six streams bring in the [Salesforce records](../salesforce/README.md): `CRM_Patient`, `CRM_Encounter`, `CRM_Condition`, `CRM_Medication`, `CRM_Observation` and `CRM_Care_Gap`. They copy the records into Data 360, unlike the Snowflake streams, which read live. All 144 records are loaded and the counts match Salesforce.

## Identity resolution

The `Patient Matching` ruleset requires all four to match: birth date, first name, last name and normalized phone. It runs on demand.

| Source | Individual | Contact Point Phone |
|---|---|---|
| `Readmit_Patient` (41, Snowflake) | ID, name, birth date, language | Phone, linked by patient ID |
| `CRM_Patient` (35, Salesforce) | ID, name, birth date, language | Phone, linked by Salesforce record ID |

**Result:** 76 records became 36 people.

| Test | Expected | Result |
|---|---|---|
| `P901` to `P905` with `P001` to `P005` | Merge: the same people registered at a clinic | All five merged |
| `P906` with `P009` | Stay apart: twins with the same surname, birth date and phone | Stayed apart |

A missed match costs a duplicate. A false match shows one patient's record as another's. A review queue for uncertain pairs is designed, not built.

## Clinical records linked to the person

```mermaid
flowchart LR
  REC[Clinical records] --> PAT[Patient] --> IND[Individual] --> UNI[Unified person]
```

| Record | Data model object | From | Records |
|---|---|---|---|
| Encounter | Clinical Encounter (standard) | Salesforce | 19 |
| Condition | Patient Health Condition (standard) | Salesforce | 19 |
| Medication | Patient Medication Statement (standard) | Salesforce | 33 |
| Observation | Care Observation (standard) | Salesforce | 29 |
| Care gap | Care Gap (custom) | Both | 9 and 96 |
| Score and due date | Discharge Worklist (custom) | Snowflake | 34 |
| Cited fact | Clinical Fact (custom) | Snowflake | 490 |

All 714 records link to exactly one unified person.

- **Patient ID** is the patient key for Snowflake and the record ID for Salesforce. A custom `Individual_Id__c` field on Patient links it to Individual.
- **Dates** use custom date fields, such as `Start_Day__c`, because the standard fields only accept a date and time.
- **Filter care gaps by source.** The 9 Salesforce gaps are a loaded copy of gaps Snowflake also reports, so counting both double-counts them. Use `DataSourceObject__c = 'READMIT'` for the live ones.

### Check it

```sql
SELECT COUNT(*) AS records, COUNT(DISTINCT UnifiedRecordId__c) AS people
FROM UnifiedLinkssotIndividualPt01__dlm
```

### If Individual is missing

The standard objects come from the Salesforce Standard Data Model package, which did not install itself in this trial. Salesforce lists [install links](https://help.salesforce.com/s/articleView?id=002234049&type=1); version 1.132 worked here. Map phone to **Formatted E164 Phone Number**, or the ruleset is refused.

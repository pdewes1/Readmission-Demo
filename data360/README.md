# Data 360

## Streams

Four streams read Snowflake views live. All use direct access with **acceleration off**, so nothing is cached.

| Stream | Snowflake view | Category | Primary key | Rows |
|---|---|---|---|---|
| Readmit Patient | `SHARE.PATIENT` | Profile | `PATIENT_ID` | 41 |
| Readmit Worklist | `SHARE.WORKLIST` | Other | `ENCOUNTER_ID` | 34 |
| Readmit Care Gap | `SHARE.CARE_GAP` | Other | `CARE_GAP_ID` | 96 |
| Readmit Fact | `SHARE.FACT` | Other | `FACT_ID` | 305 |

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

## Identity resolution (designed, not configured yet)

Match on exact birth date, first name, last name and normalized phone.

| Test pair | Expected |
|---|---|
| `P901` to `P905` with `P001` to `P005` | Merge: the same people registered at a clinic |
| `P906` with `P009` | Stay apart: twins with the same surname, birth date and phone |

A missed match costs a duplicate. A false match shows one patient's record as another's. Uncertain pairs go to a person.

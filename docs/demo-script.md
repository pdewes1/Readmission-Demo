# Demo script

## Before the demo

1. In Snowflake, rerun `02` and `03`, then `call READMIT.GOLD.REFRESH_TABLES();`. Dates move up to today.
2. Run `08_checks.sql` one statement at a time. All 23 rows must say PASS.
3. In Data 360, confirm four streams and row counts of 41, 34, 96 and 305.
4. Have the backup recording open.

Counts depend on the sample data. If you change it, update these numbers.

## Works today

| Step | Do | Expect |
|---|---|---|
| 1 | Query the worklist in Data 360 for `P011` (Samuel Reed) | No rows: he is still an inpatient |
| 2 | Run block 2 of `09_live_demo.sql` in Snowflake | Refresh finishes in under 10 seconds |
| 3 | Repeat the Data 360 query | LACE 14, HIGH, five care gaps |
| 4 | Run block 4: the discharge is cancelled | He drops off the list |
| 5 | Run block 5 | Reset for next time |

Query for steps 1 and 3:

```sql
SELECT patient_id__c, lace_total__c, risk_tier__c, care_gap_count__c, discharge_date__c
FROM Readmit_Worklist__dll
WHERE patient_id__c = 'P011'
```

**Say:** nothing was copied. Data 360 asked Snowflake, and Snowflake had the new answer.

## Add when built

- Twins `P906` and `P009` stay separate, while five true duplicates merge.
- Open a brief and follow a citation to its source fact.
- Corrupt one citation and watch the evidence check block the brief.
- Ask the agent to change a dose, and watch it decline and escalate.

## If something fails

| Failure | Do |
|---|---|
| Snowflake warehouse is asleep | Wait a few seconds and rerun |
| Data 360 query errors | Show the same view in Snowflake, then the recording |
| Row counts are wrong | Run block 5, then `08_checks.sql` |

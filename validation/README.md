# Validation

Run on December 29 and 30, 2026, with synthetic data in trial accounts.

## Does a discharge reach Data 360 without copying data?

| Step | Data 360 result for the test patient |
|---|---|
| Before discharge | Not listed |
| After discharge | LACE 14, HIGH, 5 care gaps |
| After reset | Not listed |

Cancelling the discharge was tested in Snowflake: the patient left the worklist and the earlier version was kept.

## Does Data 360 match patients correctly?

One run of the `Patient Matching` ruleset on December 30, 2026:

| Check | Expected | Result |
|---|---|---|
| Patient records in | 76 (41 Snowflake, 35 Salesforce) | 76 |
| People out | 36 | 36 |
| Clinic duplicates `P901` to `P905` | Merge with `P001` to `P005` | All five merged |
| Twins `P906` and `P009` | Stay apart | Stayed apart |

**Linked records:** all 544 clinical, score, gap and fact records link to exactly one unified person, with none left over.

The duplicates were planted, so this shows the rule works as designed. It does not measure accuracy on real patient data. The run took about 15 minutes.

## Automated checks: 23 of 23 pass

[`08_checks.sql`](../snowflake/08_checks.sql) covers:

| Group | Checks | What they prove |
|---|---|---|
| Scripted patients | 12 | Expected score, tier and care gaps, including exclusions and missing data |
| Unique keys | 4 | Each shared view has a valid primary key |
| Data integrity | 7 | Nothing was lost between the sample rows, FHIR JSON and typed tables |

## Access

| Role | Shared views | Clinical tables |
|---|---|---|
| Data 360 role | Reads all four | Refused |
| Agent role | One function only, by grant | No grant |

The Data 360 result was tested by signing in to that role alone. For the agent role, the function call was tested; the lack of table access is by grant.

## Timing

| Step | Time |
|---|---|
| Refresh after a discharge | 7 to 9 seconds |
| Query the worklist from Data 360 | About 1 second |

A handful of runs on 168 patients, not a load test.

## What the tests changed

| Finding | Change |
|---|---|
| Reading the shared views took about 30 seconds, mostly query planning | Each step is now saved as a table; reads take about 1 second |
| The Data 360 role seemed able to read clinical tables | The test session was also using admin rights. It now turns off secondary roles, and access is refused |
| The warehouse was missing from Data 360's list | The trial had created an adaptive warehouse. The script now asks for a standard one |

## Not shown

- Clinical benefit or prediction accuracy
- Performance at scale
- Matching accuracy on real data, or a review queue for uncertain matches
- The brief, the evidence check or the agent, which are not built yet

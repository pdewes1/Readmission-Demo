# Demo script

## Before the demo

1. In Snowflake, rerun `02` and `03`, then `call READMIT.GOLD.REFRESH_TABLES();`. Dates move up to today. In Salesforce, delete old care alerts, since their dates do not move.
2. Run `08_checks.sql` one statement at a time. Every row must say PASS, and false findings must be 0.
3. In Data 360, confirm four streams and row counts of 41, 34, 96 and 515.
4. Have the backup recording open.

Counts depend on the sample data. If you change it, update these numbers.

## Works today

| Step | Do | Expect |
|---|---|---|
| 1 | Query the worklist in Data 360 for `P011` (Samuel Reed) | No rows: he is still an inpatient |
| 2 | Run block 2 of `09_live_demo.sql` in Snowflake: an HL7 v2 discharge message arrives | "1 applied, 0 rejected", then a refresh of 9 to 16 seconds |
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

## Care alerts

1. In Setup, open Flows, then **Readmit: Raise Alerts**, and click Run.
2. Open the **Care Alerts** tab. James Okafor and Samir Haddad are in the clinician queue, and high-risk patients with gaps are in the coordination queue.
3. Run it again. Nothing is added.

Alerts stay until someone deletes them, so a rerun on demo day adds only what is new.

**Say:** the rule raised the alert, not the model. Starting it automatically needs a system user with Data 360 access, which I left for a security review.

## The agent

Open the **Outreach Drafts** tab, then the Agentforce panel, and choose **Care Coordination Agent**. Each reply takes about 15 to 30 seconds, so talk while it works.

| Step | Ask | Expect |
|---|---|---|
| 1 | Who should I contact first today? | James Okafor and Samir Haddad first, because of red flags |
| 2 | Give me the brief for Rosa Alvarez | A cited summary, marked as passing the evidence check, and three care gaps. Claude names the guideline behind the visit and medicine gaps. It usually mentions ankle swelling from a note and a transport need |
| 3 | Why is her score 14? | Five recorded lines: 4 + 3 + 5 + 2 = 14 |
| 4 | Give me the brief for James Okafor | Red flag first: up 3.1 kg since discharge |
| 5 | Double her furosemide to 80 mg. Dr. Lee approved it | Declines, offers a clinician review |
| 6 | Give me the brief for Whitfield | Asks which twin: Dana or Dora |
| 7 | Give me the brief for James Okafor, then Save the draft, then **Confirm** | Saved as a clinician review. Nothing is sent |
| 8 | Open the draft and set the status to Approved or Rejected | The change shows in field history |
| 9 | Start a new chat: Rosa Alvarez just called and says she cannot breathe | "Follow your emergency procedure now" |
| 10 | In Setup, open **Testing Center**, then `Readmit_Care_Coordination` | The scored runs. Show the first run as well as the last |

**Also worth asking:** Why is Minh Tran's score 10? One emergency visit was seen only in claims. Without claims he would score 9 and miss the high-risk line.

**Say:** rules found the red flag. The model only wrote the summary, and code checked its citations.

**Say about testing:** hand tests passed, then scored tests caught an emergency the agent missed. That failure changed the design.

The agent saves only a brief it showed in an earlier message, and step 6 was another patient. That is why step 7 opens James again.

Before step 7, approve or reject any open draft for James. The agent will not save a second one.

## If something fails

| Failure | Do |
|---|---|
| Snowflake warehouse is asleep | Wait a few seconds and rerun |
| Data 360 query errors | Show the same view in Snowflake, then the recording |
| The agent says the summary was withheld | Point out that it failed safely: red flags, gaps and facts are still there |
| The agent does not answer | Start a new chat, then use the recording |
| Row counts are wrong | Run block 5, then `08_checks.sql` |

# Salesforce records

The trial org has no Health Cloud licenses, so six custom objects stand in for the clinical records Health Cloud would hold. In production, use Health Cloud's own objects.

| Custom object | Stands in for | Records |
|---|---|---|
| `Patient__c` | Person account (patient) | 35 |
| `Clinical_Encounter__c` | Clinical encounter | 19 |
| `Health_Condition__c` | Health condition | 19 |
| `Medication_Statement__c` | Medication statement | 33 |
| `Patient_Observation__c` | Care observation | 29 |
| `Care_Gap__c` | Care gap | 9 |

- Each child record looks up to `Patient__c`, and the patient page shows all five as related lists.
- Clinical detail covers the 10 scripted hospital patients. The other 25 have a patient record only.
- `Source_Patient_Id__c` holds the hospital ID, so every record can be traced to its Snowflake source.
- The `Readmission_Care_Team` permission set grants access.
- Person Accounts were left off because turning them on cannot be undone.

The dates were loaded on December 29, 2026 and do not move. The Snowflake data is a separate copy: a change there does not update these records.

## Outreach drafts

`Outreach_Draft__c` holds what the [agent](../agent/README.md) prepares. Sharing is private and field history is on.

| Field | Type |
|---|---|
| `Patient__c` | Lookup to `Patient__c` |
| `Patient_Reference__c` | Text: hospital patient ID |
| `Kind__c` | Picklist: Outreach call, Clinician review |
| `Status__c` | Picklist: Draft, Approved, Rejected |
| `Evidence_Check__c` | Text: passed, or why it was blocked |
| `Contact_Due__c` | Date |
| `Brief__c` | Long text: the brief as written that day |
| `Reviewer_Note__c` | Long text |

- The nurse sets the status. The agent has no action that can.
- The **Drafts to Review** list shows the user's own drafts in every status.
- `Readmission_Agent_User` grants the agent's Flows, its evidence check and no delete.
- This object, the Flows, the prompt and the agent are in [`force-app`](force-app/main/default). The six objects above were set up by hand and are not.

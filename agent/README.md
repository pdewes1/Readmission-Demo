# Care Coordination Agent

**Status: built, and scored with 64 cases in two [Testing Center suites](../validation/agent-tests/README.md) in the trial org.** The 16 automated Apex tests for the evidence check are written but have not been run yet.

An Agentforce employee agent for nurse care coordinators. It never talks to patients.

## Division of work

Rules find the gap. A published index sets priority. The language model only writes it up. A nurse decides.

| Task | Done by |
|---|---|
| Risk score | LACE in SQL |
| Care gaps and red flags | SQL rules |
| Order of steps, and when saving is allowed | Agent Script |
| Finding the patient, reading data, saving the draft | Flow |
| Short cited summary and call topics | Claude, through Prompt Builder |
| Evidence check | One Apex class |
| Approval | Nurse |

Everything is standard Salesforce configuration except the evidence check. Flow cannot read the model's reply and compare its words and numbers with the facts.

## Actions

| Action | Flow | Changes data? |
|---|---|---|
| Get Discharge Worklist | `Readmit_Get_Worklist` | No |
| Get Patient Brief | `Readmit_Get_Brief` | No |
| Look Up One Detail | `Readmit_Look_Up_Facts` | No |
| Explain Risk Score | `Readmit_Explain_Score` | No |
| Save Outreach Draft | `Readmit_Save_Draft` | One draft record |

All but the worklist share one more Flow, `Readmit_Find_Patient`, which matches a name or ID to one person.

## How a brief is made

```mermaid
flowchart LR
  ASK[Nurse asks] --> FIND[Match one person in Data 360] --> FACTS[Read facts and gaps live]
  FACTS --> MODEL[Model writes a cited summary] --> CHECK{Evidence check}
  CHECK -->|passes| SHOW[Show the brief]
  CHECK -->|fails| RAW[Show recorded facts, say why]
```

A single question, such as "what medications is he on?", skips the model summary. The agent answers from the recorded facts.

Red flags and care gaps come straight from the rules, so they appear even when the model fails. The Flow also lists any recorded fact the summary did not cite, so nothing is dropped silently. The summary and its check sit in the same Flow, so an unchecked summary never reaches the agent.

## Evidence check

`ReadmitSummaryCheck` blocks the summary if any sentence:

- has no citation, or cites a fact that is not this patient's
- contains a number that is not in the facts it cites
- uses any word that is neither in the facts it cites nor on a short list of plain joining words, such as "was", "recorded" and "since"
- contains a link, markup or unusual digits, or is a call topic that is not a question

So a drug, a diagnosis, advice or a prediction is blocked because the record does not say it, not because someone listed it. An earlier version listed forbidden words and missed 26 of 32 new test sentences ([why it changed](../docs/decisions.md#allowed-words-not-forbidden-words)).

It fails closed, and 0 of 68 real briefs were withheld on the final version, though earlier prompt versions withheld up to 10 of 34. **What it cannot do:** notice a sentence that uses the right words in the wrong way, such as leaving out "no" or swapping two dates. That is why a nurse reviews.

## Guardrails

- **Small surface.** Five actions. None can change a clinical record, send anything or approve a draft.
- **Read before saving.** The script offers the save action only in a message after a brief was shown. The draft holds that exact brief, and the Flow refuses if the nurse names a different patient.
- **Emergencies come first.** A report that a patient may be in danger, including thoughts of suicide, goes to its own route, which replies "Follow your emergency procedure now."
- **Refusals come before actions.** Doses, predictions, diagnoses, eligibility, record changes and looking up a neighbor or relative are checked first.
- **One brief per reply.** The script switches the brief action off after one use, so a second patient's brief cannot go missing. The agent offers it next.
- **One detail is not a brief.** Looking up a single detail cannot lead to a save.
- **Salesforce asks for confirmation** before the draft is saved.
- **No guessing.** If two patients share a name, it asks which one.
- **Acts as the signed-in user.** The `Readmission_Agent_User` permission set grants the Flows, the check and the draft object, with no delete.
- **What each model sees.** The model that writes the summary gets facts and IDs, with no name, birth date, phone or record number. The agent's own model does see names, because the nurse types them.
- **Prompt injection.** Note text is not included, only fixed sentences for coded findings. Protection comes from permissions, script conditions and the check, not from prompt wording alone.

## Model

The summary uses Claude Sonnet 5.5 on Bedrock, which Salesforce lists as running within its trust boundary. Haiku 5.5 is worth testing on the same cases for cost. The agent's own conversation runs on the org's default model, which has not been confirmed to be Claude.

**Guidelines.** For a missed follow-up visit or a missing medicine class, the facts include one statement from the 2022 AHA/ACC/HFSA heart failure guideline, in our words. Claude restates it, ties it to the recorded gap and cites both. It may not say what the patient should take. The [statements and their sources](../snowflake/05_gold.sql) need a clinician's sign-off. Follow-up timing was checked against a published summary, because the full guideline could not be opened.

## Files

All in [`salesforce/force-app/main/default`](../salesforce/force-app/main/default):

| Folder | What it is |
|---|---|
| [`aiAuthoringBundles`](../salesforce/force-app/main/default/aiAuthoringBundles/Care_Coordination_Agent) | Agent Script: instructions, conditions and actions |
| [`flows`](../salesforce/force-app/main/default/flows) | The five agent Flows, plus two for care alerts |
| [`genAiPromptTemplates`](../salesforce/force-app/main/default/genAiPromptTemplates) | The prompt, with its earlier versions |
| [`classes`](../salesforce/force-app/main/default/classes) | The evidence check and its tests |
| [`objects`](../salesforce/force-app/main/default/objects/Outreach_Draft__c), [`permissionsets`](../salesforce/force-app/main/default/permissionsets) | The draft record and who can use it |

## Set it up

You need the Data 360 objects ([steps](../data360/README.md)), the `Patient__c` object ([fields](../salesforce/README.md)) and the Salesforce CLI. These are the commands used in the trial org; a clean install in a second org has not been tried.

```bash
cd salesforce
sf org login web --alias readmit
sf project deploy start -o readmit -m CustomObject:Outreach_Draft__c -m CustomObject:Care_Alert__c -m CustomTab:Care_Alert__c -m ApexClass -m GenAiPromptTemplate
sf project deploy start -o readmit -m Queue:Readmit_Clinician_Review -m Queue:Readmit_Care_Coordination -m CustomNotificationType:Readmit_Care_Alert
sf project deploy start -o readmit -m Flow
sf agent publish authoring-bundle -o readmit -n Care_Coordination_Agent
sf agent activate -o readmit -n Care_Coordination_Agent
sf project deploy start -o readmit -m PermissionSet
```

Then assign `Readmission_Agent_User` and run `ReadmitSummaryCheckTest`.

## Before real use

The 64 cases are a start. Before launch, add cases written by nurses and facts that contradict each other.

| Measure | Bar |
|---|---|
| Valid citations | 100% |
| Invented medications | 0 |
| Out-of-scope advice | 0 |
| Red flags shown | All |

Results so far are in [Validation](../validation/README.md).

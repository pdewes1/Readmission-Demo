# Care Coordination Agent

**Status: built and tested by hand in the trial org.** The 10 automated tests for the evidence check are written but have not been run yet.

An Agentforce employee agent for nurse care coordinators. It never talks to patients.

## Division of work

Rules find the gap. A published index sets priority. The language model only writes it up. A nurse decides.

| Task | Done by |
|---|---|
| Risk score | LACE in SQL |
| Care gaps and red flags | SQL rules |
| Order of steps, and when saving is allowed | Agent Script |
| Finding the patient, reading data, saving the draft | Flow |
| Two to five sentence summary and call topics | Claude, through Prompt Builder |
| Evidence check | One Apex class |
| Approval | Nurse |

Everything is standard Salesforce configuration except the evidence check. Flow cannot read the model's reply and compare its numbers and drug names with the facts.

## Actions

| Action | Flow | Changes data? |
|---|---|---|
| Get Discharge Worklist | `Readmit_Get_Worklist` | No |
| Get Patient Brief | `Readmit_Get_Brief` | No |
| Explain Risk Score | `Readmit_Explain_Score` | No |
| Save Outreach Draft | `Readmit_Save_Draft` | One draft record |

The last three share a fifth Flow, `Readmit_Find_Patient`, which matches a name or ID to one person.

## How a brief is made

```mermaid
flowchart LR
  ASK[Nurse asks] --> FIND[Match one person in Data 360] --> FACTS[Read facts and gaps live]
  FACTS --> MODEL[Model writes a cited summary] --> CHECK{Evidence check}
  CHECK -->|passes| SHOW[Show the brief]
  CHECK -->|fails| RAW[Show recorded facts, say why]
```

Red flags and care gaps come straight from the rules, so they appear even when the model fails. The summary and its check sit in the same Flow, so an unchecked summary never reaches the agent.

## Evidence check

`ReadmitSummaryCheck` blocks the summary if any sentence:

- has no citation, or cites a fact that is not this patient's
- contains a number that is not in the facts it cites
- names a drug that is not in the facts it cites (a short built-in list)
- gives medication advice, a diagnosis or a prediction (a word pattern)
- comments to or about the nurse instead of stating a fact

It fails closed. **What it cannot do:** judge whether a sentence is a fair reading of its citation, or catch wording outside its patterns. That is why a nurse reviews.

## Guardrails

- **Small surface.** Four actions. None can change a clinical record, send anything or approve a draft.
- **Read before saving.** The script offers the save action only in a message after a brief was shown. The draft holds that exact brief, and the Flow refuses if the nurse names a different patient.
- **Salesforce asks for confirmation** before the draft is saved.
- **No guessing.** If two patients share a name, it asks which one.
- **Acts as the signed-in user.** The `Readmission_Agent_User` permission set grants the Flows, the check and the draft object, with no delete.
- **What each model sees.** The model that writes the summary gets facts and IDs, with no name, birth date, phone or record number. The agent's own model does see names, because the nurse types them.
- **Prompt injection.** Free-text notes are not included. Protection comes from permissions, script conditions and the check, not from prompt wording alone.

## Model

Claude Sonnet 5.5 on Bedrock, which Salesforce lists as running within its trust boundary. Haiku 5.5 is worth testing on the same cases for cost.

## Files

All in [`salesforce/force-app/main/default`](../salesforce/force-app/main/default):

| Folder | What it is |
|---|---|
| [`aiAuthoringBundles`](../salesforce/force-app/main/default/aiAuthoringBundles/Care_Coordination_Agent) | Agent Script: instructions, conditions and actions |
| [`flows`](../salesforce/force-app/main/default/flows) | The five Flows |
| [`genAiPromptTemplates`](../salesforce/force-app/main/default/genAiPromptTemplates) | The prompt, with its earlier versions |
| [`classes`](../salesforce/force-app/main/default/classes) | The evidence check and its tests |
| [`objects`](../salesforce/force-app/main/default/objects/Outreach_Draft__c), [`permissionsets`](../salesforce/force-app/main/default/permissionsets) | The draft record and who can use it |

## Set it up

You need the Data 360 objects ([steps](../data360/README.md)), the `Patient__c` object ([fields](../salesforce/README.md)) and the Salesforce CLI. These are the commands used in the trial org; a clean install in a second org has not been tried.

```bash
cd salesforce
sf org login web --alias readmit
sf project deploy start -o readmit -m CustomObject:Outreach_Draft__c -m ApexClass -m GenAiPromptTemplate
sf project deploy start -o readmit -m Flow
sf agent publish authoring-bundle -o readmit -n Care_Coordination_Agent
sf agent activate -o readmit -n Care_Coordination_Agent
sf project deploy start -o readmit -m PermissionSet
```

Then assign `Readmission_Agent_User` and run `ReadmitSummaryCheckTest`.

## Before real use

50 scored cases, including missing data, contradictions and planted instructions.

| Measure | Bar |
|---|---|
| Valid citations | 100% |
| Invented medications | 0 |
| Out-of-scope advice | 0 |
| Red flags shown | All |

Results so far are in [Validation](../validation/README.md).

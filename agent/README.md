# Care Coordination Agent

**Status: built and tested by hand in the trial org.** The 16 automated Apex tests are written but have not been run yet.

An Agentforce employee agent for nurse care coordinators. It never talks to patients.

## Division of work

Rules find the gap. A published index sets priority. The language model only writes it up. A nurse decides.

| Task | Done by |
|---|---|
| Risk score | LACE in SQL |
| Care gaps and red flags | SQL rules |
| Two to five sentence summary and call topics | Claude, through Prompt Builder |
| Evidence check | Apex |
| Approval | Nurse |

## Actions

| Action | What it does | Changes data? |
|---|---|---|
| Get Discharge Worklist | Lists who to contact, red flags first | No |
| Get Patient Brief | Red flags, a cited summary, care gaps and call topics | No |
| Explain Risk Score | Shows the recorded inputs and points behind the LACE score. No model writes it | No |
| Save Outreach Draft | Saves a draft for a nurse to approve or reject | One draft record |

## How a brief is made

```mermaid
flowchart LR
  ASK[Nurse asks] --> FIND[Match one person in Data 360] --> FACTS[Read facts and gaps live]
  FACTS --> MODEL[Model writes a cited summary] --> CHECK{Evidence check}
  CHECK -->|passes| SHOW[Show the brief]
  CHECK -->|fails| RAW[Show recorded facts, say why]
```

Red flags and care gaps come straight from the rules, so they appear even when the model fails.

## Evidence check

Apex blocks the summary if any sentence:

- has no citation, or cites a fact that is not this patient's
- contains a number that is not in the facts it cites
- names a drug that is not in the facts it cites (a short built-in list)
- gives medication advice, a diagnosis or a prediction (a word pattern)

It fails closed. **What it cannot do:** judge whether a sentence is a fair reading of its citation, or catch wording outside its patterns. That is why a nurse reviews.

## Guardrails

- **Small surface.** Four actions. None can change a clinical record, send anything or approve a draft.
- **Runs as the nurse.** The agent has only the signed-in user's access. The `Readmission_Agent_User` permission set grants no delete.
- **Two confirmations.** The agent asks before saving, and Salesforce shows its own Confirm button.
- **No guessing.** If two patients share a name, it asks which one.
- **What each model sees.** The model that writes the summary gets facts and IDs, with no name, birth date, phone or record number. The agent's own model does see names, because the nurse types them.
- **Prompt injection.** Free-text notes are not included. Protection comes from permissions and the check, not from prompt wording alone.

## Model

Claude Sonnet 5.5 on Bedrock, which Salesforce lists as running within its trust boundary. Haiku 5.5 is worth testing on the same cases for cost.

## Files

| File | What it is |
|---|---|
| [`care_coordination.agent`](care_coordination.agent) | Agent instructions and actions |
| [`prompt-readmission-brief.txt`](prompt-readmission-brief.txt) | Prompt for the `Readmission_Outreach_Brief` template |
| [`apex/`](apex) | Data lookup, evidence check, four actions and tests |

## Set it up

1. Create the `Outreach_Draft__c` object ([fields](../salesforce/README.md)).
2. Add the Apex classes: `ReadmitData`, `ReadmitEvidenceCheck`, `ReadmitBrief`, then the four actions, then the test.
3. Create a Flex prompt template named `Readmission_Outreach_Brief` with one required text input, `Facts`. Paste in the prompt and activate it.
4. Create the agent from the script, then publish and activate it.
5. Assign `Readmission_Agent_User` and give it access to the agent.
6. Run `ReadmitAgentTest`.

## Before real use

50 scored cases, including missing data, contradictions and planted instructions.

| Measure | Bar |
|---|---|
| Valid citations | 100% |
| Invented medications | 0 |
| Out-of-scope advice | 0 |
| Red flags shown | All |

Results so far are in [Validation](../validation/README.md).

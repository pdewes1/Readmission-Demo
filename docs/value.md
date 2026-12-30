# Business value

**Illustrative, not a real customer.** Every input is an assumption to replace with the customer's own number.

| Input | Value | Basis |
|---|---|---|
| Heart failure discharges a year | 1,000 | Assumption |
| 30-day readmission rate | 22.3% | HCUP figure, seen quoted by Vizient and not checked at the source |
| Discharges flagged high risk | 40% | Assumption |
| Readmissions among those flagged | 60% | Assumption |
| Flagged patients reached | 70% | Assumption |
| Reduction when reached | 20% | Assumption |
| Cost per readmission | $15,200 | HCUP, 2018, all conditions |
| Nurse time per reached patient | 4 hours at $60 | Assumption |
| AI use per flagged patient | 248 Flex Credits at $0.005 | Credits from the December 15, 2026 rate card; price from memory, to confirm |

| Result | A year |
|---|---|
| Readmissions avoided | 18.7 |
| Cost avoided | $284,726 |
| Nurse time | −$67,200 |
| Agent and prompt credits | −$496 |
| **Net, before licenses, data platform use and build cost** | **$217,030** |

It breaks even at a reduction of about 4.8%.

## Weak points to raise first

- **The effect is uncertain.** An AHRQ-sponsored review found home-visit programs cut all-cause readmission by about 25%, mostly over 3 to 6 months. A study of 26,128 patients found no 30-day benefit from an early home visit or call. Measure it with a comparison group.
- **Who keeps the savings.** Under fee-for-service, a hospital can lose revenue when readmissions fall. The case is clearest under risk contracts, when beds are scarce, and through Medicare's penalty of up to 3% of base operating payments.
- **AI is not the main cost.** Nurse time is.

## Measures

| Type | Measure | Target |
|---|---|---|
| Early signal | High-risk patients contacted within 2 business days | Every one |
| Early signal | Seen within 7 days of discharge | Every one |
| Outcome | 30-day readmission against a comparison group | Set with the customer |
| Quality | How often nurses edit or reject briefs | Set from the pilot |

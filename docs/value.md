# Business value

**Illustrative, not a real customer.** Every input is an assumption to replace with the customer's own number.

| Input | Value | Basis |
|---|---|---|
| Heart failure discharges a year | 1,000 | Assumption |
| 30-day readmission rate | 22.3% | HCUP figure, seen quoted by Vizient and not checked at the source. HCUP published 23.5% for 2013 |
| Discharges flagged high risk | 40% | Assumption |
| Readmissions among those flagged | 60% | Assumption |
| Flagged patients reached | 70% | Assumption |
| Reduction when reached | 20% | Assumption |
| Cost per readmission | $15,200 | HCUP, 2018, all conditions |
| Nurse time per reached patient | 4 hours at $60 | Assumption |
| AI use per flagged patient | 248 Flex Credits at $0.005 | Credits from the December 15, 2026 rate card; $500 per 100,000 at list price |

| Result | A year |
|---|---|
| Readmissions avoided | 18.7 |
| Cost avoided | $284,726 |
| Nurse time | −$67,200 |
| Agent and prompt credits | −$496 |
| **Net, before licenses, data platform use and build cost** | **$217,030** |

It breaks even at a reduction of about 4.8%.

## Cost to build and operate

| Item | Amount | Basis |
|---|---|---|
| Build | $252,000 once | Assumption: 3 people, 12 weeks, 40 hours a week, $175 an hour |
| Snowflake compute | $2,920 a year | Assumption: XS warehouse, 2 hours a day, $4 a credit (Business Critical, AWS US, seen on third-party price lists) |
| Agent and prompt credits | $496 a year | In the net above |
| Salesforce licenses and Data 360 credits | Not included | Needs a quote |

- **One hospital:** pays back in about 14 months.
- **Three hospitals on the same build:** about 5 months.

Both are before Salesforce licenses and Data 360 credits, which will lengthen them.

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

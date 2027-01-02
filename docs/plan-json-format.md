# Plan JSON format

MapleNest exports the plan as JSON (File > Export Plan as JSON…, ⇧⌘E) so the data outlives the app. The same document is stored inside the plan file, so the export always matches what MapleNest saved.

## Example

```json
{
  "format": "MapleNest plan",
  "formatVersion": 1,
  "plan": {
    "startYear": 2026,
    "province": "ON",
    "inflationRate": 0.021,
    "defaultReturn": 0.055,
    "volatility": 0.1,
    "stockShare": 0.6,
    "optimizationGoal": "leastLifetimeTax",
    "spouses": [
      { "name": "Alex", "birthYear": 1970, "birthDate": "1970-05-10", "retirementDate": "2032-07-01", "planEndAge": 95,
        "cppEstimate": 13500, "cppStartAge": 67, "oasStartAge": 67, "oasResidenceYears": 40 },
      { "name": "Spouse", "birthYear": 1976, "birthDate": "1976-09-03", "retirementDate": "2033-01-01", "planEndAge": 97,
        "cppEstimate": 9800, "cppStartAge": 65, "oasStartAge": 65, "oasResidenceYears": 34,
        "workplacePension": { "yearlyAmount": 18000, "startAge": 60, "indexed": false } }
    ],
    "accounts": [
      { "name": "Alex RRSP", "owner": "Alex", "type": "RRSP", "balance": 548200.25, "expectedReturn": 0.055, "usesDefaultReturn": true, "byHand": false },
      { "name": "Spouse TFSA", "owner": "Spouse", "type": "TFSA", "balance": 95000, "expectedReturn": 0.05, "usesDefaultReturn": false, "byHand": false },
      { "name": "Joint cash", "owner": "Alex", "type": "Non-registered", "balance": 12345.67, "expectedReturn": 0.03, "usesDefaultReturn": false, "byHand": false,
        "costBase": 10000 }
    ],
    "removedTrackerIDs": [],
    "recurringContributions": [
      { "name": "Alex's savings", "amount": 1500, "frequency": "monthly", "yearlyIncrease": 0.02, "spouse": "Alex" },
      { "name": "Spouse's TFSA top-up", "amount": 7000, "frequency": "yearly", "yearlyIncrease": 0, "spouse": "Spouse" }
    ],
    "oneTimeEvents": [
      { "name": "Inheritance", "date": "2030-06-15", "amount": 200000, "direction": "in" },
      { "name": "New car", "date": "2033-04-01", "amount": 45000, "direction": "out", "account": "Joint cash" }
    ],
    "spendingPhases": [
      { "name": "Go-go", "fromAge": 58, "toAge": 69, "yearlyTarget": 96000 },
      { "name": "Slow-go", "fromAge": 70, "toAge": 79, "yearlyTarget": 84000 },
      { "name": "No-go", "fromAge": 80, "toAge": 97, "yearlyTarget": 70000 }
    ],
    "spendingGoals": [
      { "name": "Travel", "amount": 15000, "fromAge": 60, "toAge": 75, "everyYears": 1 },
      { "name": "Car", "amount": 45000, "fromAge": 62, "toAge": 86, "everyYears": 8 },
      { "name": "Kitchen", "amount": 60000, "fromAge": 66, "toAge": 66 }
    ],
    "withdrawalOverrides": [ { "phase": "Go-go", "shares": { "registered": 0.6, "tfsa": 0.4 } } ],
    "legacyTarget": 500000,
    "contributionRoom": [
      { "spouse": "Alex", "rrspDeductionLimit": 22400, "tfsaRoom": 7000, "newRRSPRoomPerYear": 18000, "marginalRate": 0.4341 },
      { "spouse": "Spouse", "rrspDeductionLimit": 14100, "tfsaRoom": 7000, "newRRSPRoomPerYear": 12000, "fhsaRoom": 8000 }
    ],
    "contributionRoomUpdated": "2026-01-15",
    "allocationOrder": ["FHSA", "RRSP", "Spousal RRSP", "TFSA", "Non-registered"],
    "home": { "value": 950000, "growthRate": 0.03, "downsizing": { "age": 78, "amountReleased": 350000 } },
    "mortgage": { "balance": 180000, "rate": 0.045, "monthlyPayment": 3000 }
  }
}
```

MapleNest writes keys in alphabetical order with two-space indents. Readers should not depend on key order.

## Fields

| Field | Type | Meaning |
| --- | --- | --- |
| `format` | string | Always `"MapleNest plan"`. |
| `formatVersion` | integer | The format version, currently `1`. MapleNest refuses a file with a higher version than it knows. |
| `plan.startYear` | integer | Calendar year of the Snapshot, the first year of the Projection. |
| `plan.province` | string | The province both Spouses live in, `"ON"` or `"BC"`. Sets the provincial income tax and the LIF rules. Optional; `"ON"` if missing. |
| `plan.inflationRate` | number | The Inflation Rate, as a fraction per year (`0.021` is 2.1%). |
| `plan.defaultReturn` | number | The plan-wide Expected Return, as a fraction per year. Accounts with `usesDefaultReturn` follow it. Optional; `0.05` if missing. |
| `plan.volatility` | number | How far a year's return swings around each Account's Expected Return in the Stress Test: the standard deviation of yearly returns, as a fraction (`0.1` is 10%). Plan-wide. Optional; `0.1` if missing. |
| `plan.stockShare` | number | The share of investments in stocks, the rest in bonds, as a fraction (`0.6` is 60%). Used by the Bad Markets, and in the app to keep `volatility` in step. Plan-wide. Optional; `0.6` if missing. |
| `plan.spouses` | array | One or two Spouses (one for a single person). The first is the Reference Spouse. |
| `plan.spouses[].name` | string | The Spouse's name. Accounts and Recurring Contributions refer to a Spouse by this name. |
| `plan.spouses[].birthDate` | string | Date of birth, `YYYY-MM-DD`. Optional; if missing, 1 January of `birthYear`. |
| `plan.spouses[].birthYear` | integer | Year of birth, always the year of `birthDate`. Ages in the Projection are calendar year minus birth year. Kept so older versions can read the file. |
| `plan.spouses[].retirementDate` | string | The Retirement Date, `YYYY-MM-DD`. Optional; if missing, the Spouse's 65th birthday. MapleNest takes it as an age in years and months and derives the date from `birthDate` (the last day of the month when that month is shorter); only the date is stored. Any date is valid, and is shown as the completed years and months. |
| `plan.spouses[].planEndAge` | integer | The Plan End Age. Optional; `95` if missing. The Projection runs until both Spouses reach theirs. |
| `plan.spouses[].cppEstimate` | number | The CPP Estimate: yearly CPP retirement pension at 65 in today's dollars, from My Service Canada Account. Optional; `0` if missing. |
| `plan.spouses[].cppStartAge` | integer | The age CPP starts, 60 to 70. Optional; `65` if missing. |
| `plan.spouses[].oasStartAge` | integer | The OAS Start Age, 65 to 70. Optional; `65` if missing. |
| `plan.spouses[].oasResidenceYears` | integer | Years lived in Canada after 18. 40 or more earns full OAS, fewer than 10 none. Optional; `40` if missing. |
| `plan.spouses[].workplacePension` | object, optional | A Workplace Pension. Absent for none. |
| `plan.spouses[].workplacePension.yearlyAmount` | number | Yearly pension before tax: today's dollars if `indexed`, otherwise the fixed amount it pays. |
| `plan.spouses[].workplacePension.startAge` | integer | The Spouse's age when it starts. |
| `plan.spouses[].workplacePension.startRetirement`, `plan.spouses[].cppRetirement`, `.oasRetirement` | object, optional | A retirement link (below) that drives `startAge`, `cppStartAge` or `oasStartAge`. |
| `plan.spouses[].workplacePension.indexed` | boolean | Whether it rises with the Inflation Rate. |
| `plan.accounts` | array | Every Account, in display order. |
| `plan.accounts[].name` | string | The Account's name. One-time Events refer to an Account by this name. |
| `plan.accounts[].owner` | string | The `name` of the Spouse who owns it. |
| `plan.accounts[].type` | string | The Account Type: `"RRSP"`, `"Spousal RRSP"`, `"TFSA"`, `"FHSA"`, `"RRIF"`, `"Non-registered"`, `"LIRA"`, `"LIF"` or `"Cash"`. |
| `plan.accounts[].balance` | number | Snapshot balance in dollars. |
| `plan.accounts[].expectedReturn` | number | Expected Return, as a fraction per year. Always the rate the Projection uses. |
| `plan.accounts[].usesDefaultReturn` | boolean | Whether `expectedReturn` follows `plan.defaultReturn` when that changes. Optional; `false` if missing. |
| `plan.accounts[].costBase` | number, optional | For a Non-registered Account, the Cost Base of the Snapshot balance: the part not taxable when withdrawn. If missing, the whole balance counts as Cost Base. Ignored for other Account Types. |
| `plan.accounts[].tracker` | object, optional | The InvestmentTracker account this Account is mapped to. Absent for an Account not from the tracker. |
| `plan.accounts[].tracker.id` | string | InvestmentTracker's own account ID, which stays the same when the account is renamed there. |
| `plan.accounts[].tracker.name` | string | The account's name in InvestmentTracker at the last read. |
| `plan.accounts[].byHand` | boolean | Added or edited by hand: a Snapshot keeps the Account and its balance. Optional; `false` if missing. |
| `plan.removedTrackerIDs` | array of strings | InvestmentTracker account IDs removed from the plan, not offered as new again. Optional; empty if missing. |
| `plan.snapshotMonth` | string, optional | The InvestmentTracker month (`"YYYY-MM"`) the Snapshot balances come from: the latest complete month at the last read. Absent before the first read. |
| `plan.trackingStartMonth` | string, optional | The InvestmentTracker month (`"YYYY-MM"`) Plan-vs-Actual compares from. Set to the first Snapshot month and kept as later Snapshots move on; Alex can pick another complete month on the Monthly check-in. If missing, `snapshotMonth` is used until the next read sets it. |
| `plan.recurringContributions` | array | The Recurring Contributions. Optional; empty if missing. |
| `plan.recurringContributions[].name` | string | What Alex calls it. |
| `plan.recurringContributions[].amount` | number | Dollars saved each month or each year, as of the Snapshot year. |
| `plan.recurringContributions[].frequency` | string | `"monthly"` or `"yearly"`. |
| `plan.recurringContributions[].yearlyIncrease` | number | How much the amount grows each year, as a fraction (`0.02` is 2%). Optional; `0` if missing. |
| `plan.recurringContributions[].spouse` | string | The `name` of the Spouse saving it, whose Retirement Date ends it if it has no `end`. |
| `plan.recurringContributions[].start` | string, optional | Saving starts in this month, `YYYY-MM-DD`. If missing, from the start of the plan. |
| `plan.recurringContributions[].end` | string, optional | Saving stops before this month, `YYYY-MM-DD`. If missing, at the Spouse's Retirement Date. |
| `plan.recurringContributions[].startRetirement` | object, optional | A retirement link that drives `start`. |
| `plan.recurringContributions[].endRetirement` | object, optional | A retirement link that drives `end`. |
| `plan.oneTimeEvents` | array | The One-time Events. Optional; empty if missing. |
| `plan.oneTimeEvents[].name` | string | What Alex calls it. |
| `plan.oneTimeEvents[].date` | string | When the money moves, `YYYY-MM-DD`. |
| `plan.oneTimeEvents[].amount` | number | Dollars, always positive. |
| `plan.oneTimeEvents[].direction` | string | `"in"` (into the Household) or `"out"`. |
| `plan.oneTimeEvents[].account` | string | Optional. The `name` of the Account it is pinned to. If missing, MapleNest places it. |
| `plan.oneTimeEvents[].dateRetirement` | object, optional | A retirement link that drives `date`. |
| `plan.spendingPhases` | array | The Spending Phases, in display order. Optional; empty if missing. |
| `plan.spendingPhases[].name` | string | What Alex calls it, such as `"Go-go"`. |
| `plan.spendingPhases[].fromAge` | integer | The Reference Spouse's age in its first year. |
| `plan.spendingPhases[].toAge` | integer | The Reference Spouse's age in its last year (included). |
| `plan.spendingPhases[].yearlyTarget` | number | After-tax spending a year, in today's dollars. |
| `plan.spendingPhases[].fromRetirement`, `.toRetirement` | object, optional | Retirement links that drive `fromAge` and `toAge`. |
| `plan.spendingGoals` | array | The Spending Goals: extra after-tax spending on top of the Spending Phases. Optional; empty if missing. |
| `plan.spendingGoals[].name` | string | What Alex calls it, such as `"Travel"`. |
| `plan.spendingGoals[].amount` | number | After-tax dollars each time it lands, in today's dollars. |
| `plan.spendingGoals[].fromAge` | integer | The Reference Spouse's age the first time it lands. |
| `plan.spendingGoals[].toAge` | integer | The Reference Spouse's latest age it can land at (included). Ignored for a one-off. |
| `plan.spendingGoals[].everyYears` | integer, optional | How many years apart it repeats (`1` is every year). Absent for a one-off at `fromAge`. |
| `plan.spendingGoals[].fromRetirement`, `.toRetirement` | object, optional | Retirement links that drive `fromAge` and `toAge`. |
| `plan.optimizationGoal` | string | The Optimization Goal the Withdrawal Strategy is chosen for: `"largestEstate"`, `"leastLifetimeTax"` or `"highestSpending"`. Optional; `"largestEstate"` if missing. |
| `plan.withdrawalOverrides` | array | Withdrawal Overrides, at most one per Spending Phase. Optional; none if missing. |
| `plan.withdrawalOverrides[].phase` | string | The name of the Spending Phase it replaces the optimizer for. |
| `plan.withdrawalOverrides[].shares` | object | Each kind of Account's share, read as proportions, keyed `"cash"`, `"nonRegistered"`, `"registered"` (RRSP, Spousal RRSP, RRIF, LIF, FHSA) or `"tfsa"`, such as `{"registered": 0.6, "tfsa": 0.4}`. |
| `plan.legacyTarget` | number, optional | The Legacy Target: the after-tax estate to leave at the end of the plan, in today's dollars. Absent for none. |
| `plan.home` | object, optional | The Home. Absent for none. |
| `plan.home.value` | number | What the Home is worth in the Snapshot year. |
| `plan.home.growthRate` | number | How much its value grows each year, as a fraction. |
| `plan.home.downsizing` | object, optional | A planned downsizing. Absent for none. |
| `plan.home.downsizing.age` | integer | The Reference Spouse's age in the year of the move. |
| `plan.home.downsizing.amountReleased` | number | Dollars released that year (that year's dollars, like a One-time Event). |
| `plan.home.downsizing.ageRetirement` | object, optional | A retirement link that drives `age`. |
| `plan.mortgage` | object, optional | The Mortgage against the Home. Absent for none. |
| `plan.mortgage.balance` | number | What is owed in the Snapshot year. |
| `plan.mortgage.rate` | number | The yearly interest rate, as a fraction, compounded twice a year. |
| `plan.mortgage.monthlyPayment` | number | The payment each month. |
| `plan.contributionRoom` | array | Each Spouse's Contribution Room this year, from CRA My Account. Optional; empty if missing. A Spouse with no entry has no room except the TFSA limit added each January. |
| `plan.contributionRoom[].spouse` | string | The `name` of the Spouse. |
| `plan.contributionRoom[].rrspDeductionLimit` | number | This year's RRSP deduction limit. A Spousal RRSP uses its contributor's room. Optional; `0` if missing. |
| `plan.contributionRoom[].tfsaRoom` | number | This year's TFSA room. Optional; `0` if missing. |
| `plan.contributionRoom[].newRRSPRoomPerYear` | number | Expected new RRSP room each year while working, from the Notice of Assessment (ADR 0003). Optional; `0` if missing. |
| `plan.contributionRoom[].fhsaRoom` | number, optional | This year's FHSA participation room. Absent if the Spouse has no FHSA room; their FHSAs then take no money. |
| `plan.contributionRoom[].marginalRate` | number, optional | The Spouse's combined federal and provincial marginal rate while working, as a fraction. When present, the refund on RRSP and FHSA contributions is reinvested the next year. |
| `plan.contributionRoomUpdated` | string, optional | When Alex last changed Contribution Room, `YYYY-MM-DD`. MapleNest reminds Alex to update it once a new year starts. |
| `plan.allocationOrder` | array of strings | The Account Types the Allocation fills, first to last. Optional; `["FHSA", "RRSP", "Spousal RRSP", "TFSA", "Non-registered"]` if missing. Types left out are added at the end in that order, and `"RRIF"`, `"LIRA"`, `"LIF"` and `"Cash"` are ignored (Cash takes only what fits nowhere else). |

## How the Projection uses the saving years

- The first year of the Projection shows the Snapshot. Each later year grows the previous balances at each Account's Expected Return, then adds that year's Recurring Contributions and One-time Events at year end.
- A Recurring Contribution saves its amount (× 12 if monthly) grown by its yearly increase once for each year after the Snapshot year, for the months from its `start` and before its `end`, or its Spouse's Retirement Date. A Retirement Date of 1 July 2032 means six months of saving in 2032 and none after.
- A One-time Event lands in the year of its date. Events dated in the Snapshot year show in the first year; events dated earlier are ignored.
- The Allocation places each Recurring Contribution, last year's reinvested refunds and each incoming One-time Event, in that order (events by date). It fills each Account Type in `allocationOrder` up to its room before moving to the next; within a type, Accounts of the Spouse the contribution stops with come first (for a Spousal RRSP, the contributing Spouse), then the other Spouse's, in Account order. Non-registered has no limit; without such an Account the rest goes to the first Cash Account. Money that fits nowhere because there is neither is reported as unplaced and left out of the balances.
- A One-time Event pinned to an Account goes there up to that Account's room; the rest is allocated as above. Money out comes from the pinned Account, or the first Non-registered Account, else the first Cash Account, else the first Account.
- Room starts from `contributionRoom` in the Snapshot year and carries forward. Each January after it adds: new RRSP room for the share of last year worked before the Retirement Date, never more than the RRSP dollar limit; the TFSA limit (indexed by the Inflation Rate and rounded to the nearest $500) plus last year's TFSA withdrawals; and, for a Spouse with FHSA room, the $8,000 FHSA limit on top of at most $8,000 carried forward, until $40,000 has gone in during the plan. The limits are in the rules file with their sources.
- RRSP and Spousal RRSP contributions stop at the contributing Spouse's Retirement Date, or at the end of the year the owner turns 71, whichever comes first. FHSAs take nothing after the year their owner turns 71.
- With a `marginalRate`, each RRSP or FHSA contribution earns a refund at that rate, placed with the next year's savings.

## How the Projection handles the Home and Mortgage

- The first year shows the Home's value and the Mortgage balance as entered. Each later year the Home grows at `growthRate`, and the Mortgage is paid monthly: interest at the monthly rate (1 + `rate`/2)^(1/6) − 1, then the payment, the last one only what is left. A payment that does not cover the interest leaves the balance growing.
- Net worth is every Account plus the Home less the Mortgage. The estate at the end of the plan includes the Home tax-free (the principal residence exemption).
- Mortgage payments from the Reference Spouse's Retirement Date on (the months from that date in their retirement year) are funded after tax on top of the target, and any part not funded is Shortfall. Earlier payments come out of pay, which MapleNest never asks about. Cash Flow shows the funded payments as Mortgage money out.
- A retirement link is `{ "spouse": "Alex" }`: the value next to it follows that Spouse's `retirementDate` and is rewritten when the file is read. An end (`toRetirement`) is the year before the retirement year. CPP and OAS start ages stay within their limits.
- A downsizing happens on the Reference Spouse's birthday in the year they reach `age`: the Home's value drops by `amountReleased` (never below zero) and the same amount comes in as a One-time Event called "Downsizing", placed by the Allocation. The Mortgage is not paid off by it.

## How the Projection funds retirement

- Each year after the Snapshot year has a target: the Spending Phase covering the Reference Spouse's age, grown from today's dollars by the Inflation Rate. Spending starts at the Reference Spouse's Retirement Date (their retirement year gets the months from that date on). If phases overlap, the first one listed sets the target; gaps and overlaps are flagged on Spending and goals.
- CPP, OAS and Workplace Pensions start the month after the Spouse's birthday in the year they reach the start age. CPP is the CPP Estimate less 0.6% a month before 65 or plus 0.7% a month after, grown by the Inflation Rate. OAS is the indexed maximum from the rules file times residence years ÷ 40, plus 0.6% a month after 65 and 10% from 75. Each is taxable income for the Spouse who receives it.
- At the start of each year, an RRSP or Spousal RRSP whose owner turned 71 the year before becomes a RRIF. A LIRA becomes a LIF in the first year its owner has reached their Retirement Date and turns 55 (50 in British Columbia), or at the latest the year after they turn 71. RRIFs, LIRAs and LIFs take no new money.
- Every RRIF and LIF pays at least its minimum: CRA's prescribed factor for the owner's age on 1 January (1 ÷ (90 − age) below 71) times the 1 January balance. A LIF has no minimum in the year it opens. Minimums are taxable to the owner and count towards the target; any part the target doesn't need is surplus.
- If after-tax income still falls short of the target, the default Withdrawal Strategy draws on the Accounts of Spouses who have reached their Retirement Date: Cash first, then Non-registered, then RRSP, Spousal RRSP, RRIF, LIF and FHSA, then TFSA; Accounts of the same type in plan order. A LIRA is never drawn on. A LIF never pays more than the province's maximum: the greater of the rules file's table share for the owner's age on 1 January and the Account's return last year (its Expected Return, or the Stress Test's return for that year), times the 1 January balance. Registered withdrawals are taxable to the owner (RRIF and LIF income at 65 or over earns the pension income amount), and every withdrawal is grossed up so the amount left after tax meets the target.
- A Non-registered withdrawal is part Cost Base and part capital gain, in proportion to the Account's Cost Base and balance (average cost). Half the gain (the inclusion rate in the rules file) is taxable income for the owner, and the Cost Base falls by the withdrawn share of it. Money placed in a Non-registered Account adds to its Cost Base; growth does not. Money out through a One-time Event lowers the Cost Base the same way but is not taxed.
- Tax is worked out for the Household together. Up to half of a Spouse's eligible pension income (a Workplace Pension at any age, RRIF and LIF income from 65) is split to the other Spouse in any year it lowers their combined tax; of splits that tie, the smallest. The OAS recovery tax is 15% of a Spouse's income above the indexed threshold, never more than their OAS, and is deducted before the rest of their tax. A Spousal RRSP withdrawal is taxed to the contributing Spouse up to their Spousal RRSP contributions during the plan in that year and the two before, each contribution attributed once; the rest is taxed to the owner. Withdrawals are grossed up for the whole Household's extra tax. The rates and thresholds are in the rules file with their sources.
- Whatever is still missing is that year's Shortfall; targets are never lowered. After-tax income above the target is the year's surplus, saved through the Allocation at year end like incoming money (what fits nowhere is unplaced). Withdrawals from a TFSA come back as TFSA room the next January.
- Spending Goals land in full in each year the Reference Spouse reaches one of their ages (`fromAge`, then every `everyYears` up to `toAge`), grown from today's dollars by the Inflation Rate, and are added to that year's target. They count only from the Reference Spouse's retirement year on, like the Spending Phases; a goal before then is left out. Being part of the target, they are funded after tax and any part not funded is Shortfall.
- Funded Percent is the largest factor all Spending Phase targets and Spending Goals can be multiplied by with no Shortfall in any year.
- The after-tax estate is the net worth in the last year less the tax on the final return: everything left in RRSPs, Spousal RRSPs, RRIFs, FHSAs, LIRAs and LIFs is income on its owner's final return, on top of their income that year. If one Spouse reached their Plan End Age earlier, their Accounts rolled over to the other and are on the other's return. Non-registered Accounts are deemed sold, so half their net gain above Cost Base (losses taken off gains) is income on the same return. TFSAs and Cash pass on tax-free. Probate (Ontario's Estate Administration Tax, British Columbia's probate fees) is not taken off.
- The Legacy Target, grown from today's dollars by the Inflation Rate to the last year, is met when the after-tax estate reaches it.
- The Projection CSV export (File > Export Projection as CSV…) has one row per year: ages, each Account's balance, Saved, One-time events, each Spouse's CPP, OAS and workplace pension, each Account's withdrawal, each Spouse's taxable income (after pension splitting and attribution), federal and Ontario tax and OAS recovery, then Spending phase, Target, After-tax income, Shortfall, Surplus, Home (its value), Mortgage (still owed), Mortgage payments and Net worth (Accounts plus Home less Mortgage), to the cent in the dollars chosen in the header.

## How Plan-vs-Actual compares

- The baseline Projection starts from the balances of the tracking start month (`trackingStartMonth`) with the plan's current inputs, so a new Snapshot moves the plan's own Projection on but not the baseline.
- The baseline's first year is read as that month, its next year as the same month a year later, and so on. Months in between are interpolated in a straight line, per Account.
- Only Accounts mapped to InvestmentTracker are compared. Each complete month from the start month on gets a status: on track when Actuals are at or above the Projection, behind when below, with the difference in dollars and as a percent of the Projection. Incomplete months are flagged and left out.
- Amounts are always the tracker's own (future) dollars, whatever the dollars toggle shows.
- The CSV export (File > Export Plan-vs-Actual as CSV…, or Export CSV… on the Monthly check-in) has the columns `Month,Breakdown,Name,Actual,Projection,Difference,Difference %,Status`. Each month has a `Household` row, then one per `Spouse`, `Account Type` and `Account`; dollars are to the cent and `Difference %` is in percent (`1.00` is 1%). An incomplete month has a single row with status `Incomplete (left out)`.

## Changing the format

New plan inputs (contributions, Spending Phases, benefits and so on) are added as new fields under `plan`. Adding a field that older versions can safely ignore keeps `formatVersion` at 1; MapleNest reads a file without it using the default listed above (`@Defaulted` in the engine), so old plan files still open. Renaming, removing or changing the meaning of a field raises `formatVersion` and is recorded here. `Engine/Tests/MapleNestStoreTests/PlanJSONTests.swift` holds the example above and fails if the export stops matching it.

## The plan file

The plan file is a SQLite database, `~/Library/Application Support/MapleNest/Plan.maplenest` by default. MapleNest reopens the last file it used on launch and saves after every change. Its `plan` table has one row: `json` holds the document above and `saved_at` holds the time of the last save (ISO 8601, UTC). The mapping from InvestmentTracker accounts to a Spouse and Account Type is the `tracker` field on each Account.

Plan files from version 1.0 can also have a `scenarios` table. MapleNest no longer reads or changes it; the rows stay for when scenario planning returns ([issue 17](https://github.com/ronbuchanan77/MapleNest/issues/17)). Later versions add a table for cached Actuals.

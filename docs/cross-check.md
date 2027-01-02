# Cross-checking the Projection with an outside tool

MapleNest can write three files for any plan so that another tool (Gemini CLI, a
spreadsheet, a Python script) can rebuild the Projection's Account balances on its own and say
where they differ. The outside tool never reads the Swift engine: it works only from these files
and the rules they state.

| File | What it holds |
| --- | --- |
| `config.json` | Every assumption the Projection used: `inflationRate`; each Account's `startingBalance`, `expectedReturn`, type, owner and Cost Base; the tax rules year and the Withdrawal Strategy the optimizer chose; `spendingScale`, only when the highest-spending goal raised spending, which multiplies every Spending Phase and Goal; `conventions` (how the engine moves money); `plan` (every plan input: birth and Retirement Dates, Plan End Ages, Spending Phases and Goals, CPP and OAS inputs, Workplace Pensions, Recurring Contributions, One-time Events, Contribution Room, Home and Mortgage, as in [plan-json-format.md](plan-json-format.md)); and `rules` (the tax and benefit rules, with the plan's own province only). |
| `transactions.csv` | Every dollar in and out, by year. **Account rows** (`affects_balance` = `yes`) move one Account's balance, signed for the Account: `contribution`, `tax_refund`, `one_time_event_in`, `one_time_event_out`, `minimum_withdrawal`, `withdrawal`, `surplus_saved`. **Household rows** (`affects_balance` = `no`) are signed for the Household and never move a balance: `cpp`, `oas`, `workplace_pension` (in), `federal_tax`, `ontario_tax` or `british_columbia_tax`, `oas_recovery`, `spending`, `spending_goal`, `mortgage` (out) and `unplaced` (saved, but no Account had room). Columns: `year, date, account, owner, account_type, type, amount, affects_balance, label`. |
| `balances.csv` | Each Account's balance on 31 December of every year, and a `TOTAL` row per year, in nominal dollars (`balance`) and today's dollars (`balance_today_dollars`). Columns: `year, account, owner, account_type, balance, balance_today_dollars`. **This is the file the outside tool checks.** |

The Projection is yearly, not monthly, and all amounts are rounded to the cent.

## How the balances are built

These are the rules `config.json` repeats under `conventions`:

1. The first year (`startYear`) is the Snapshot: balance = `startingBalance` + that year's account rows. No growth.
2. Every later year: balance = last year's balance × (1 + `expectedReturn`) + the sum of that year's account rows for the Account.
3. Money lands after the year's growth, so it earns nothing in the year it lands, whatever its `date`.
4. An RRSP becomes a RRIF (and a LIRA a LIF) at the start of the year `account_type` changes in `balances.csv`. The conversion moves no money.
5. Spending targets, CPP, OAS and indexed pensions are in today's dollars in the plan and grow by `inflationRate` each year after `startYear`; tax rules grow the same way from `taxRulesYear`, except that British Columbia's stay put through `indexingPausedThrough` and grow from the year after.
6. `balance_today_dollars` = `balance` / (1 + `inflationRate`)^(`year` − `startYear`).

Rebuilding the balances from rules 1 to 3 is the first check: the engine's own test does exactly that
for every test household. The second, harder check is whether the transactions themselves are right
(contributions, RRIF minimums, CPP and OAS, tax, the money drawn to meet spending), which the prompt
below asks for as Part B.

## Getting the files

- **From the app:** File > Export Cross-check Files…, then pick a folder. MapleNest writes a folder
  named `MapleNest plan cross-check`. The files are always in nominal dollars, whatever the view shows.
- **From the command line**, for a plan exported with File > Export Plan as JSON…:

  ```bash
  swift run --package-path Engine maplenest-crosscheck "My plan.json" "out/My plan" "My plan"
  ```

- **Test households:** [`crosscheck/households/`](../crosscheck/households) holds seven made-up
  households, each a folder with `plan.json` and its three files:

  | Folder | Household |
  | --- | --- |
  | `1-single-saver` | Single, 41, RRSP and TFSA, monthly savings with refunds reinvested, no lump sum |
  | `2-single-lump-sum` | Single, 57, RRSP, TFSA and non-registered with a Cost Base; an inheritance in and a car out; CPP and OAS at 70 |
  | `3-couple-saving` | Couple in their 40s, two RRSPs, two TFSAs and a joint non-registered account, no lump sum |
  | `4-couple-lump-sum-lira` | Couple near retirement: RRSP, Spousal RRSP, LIRA, TFSAs, non-registered; inheritance, renovation, home downsizing, a Workplace Pension |
  | `5-couple-retired-rrif` | Retired couple in their 70s: RRIFs, a LIF, TFSAs, non-registered, a fixed pension, a car every 8 years |
  | `6-couple-early-mortgage` | Couple retiring at 56 and 59 with a Mortgage and a Withdrawal Override for one phase |
  | `7-couple-british-columbia` | British Columbia couple retiring at 60 and 52: RRSPs, a LIRA that becomes a LIF before 55, TFSAs, non-registered |

  A test (`CrossCheckTests`) fails when the checked-in files no longer match the engine. After an
  engine change that moves the numbers, regenerate them and review the diff:

  ```bash
  scripts/crosscheck-fixtures.sh
  ```

## Comparing

[`crosscheck/compare.py`](../crosscheck/compare.py) (Python 3, standard library only) diffs the
outside tool's balances against MapleNest's:

```bash
python3 crosscheck/compare.py crosscheck/households/4-couple-lump-sum-lira/balances.csv gemini/4-couple-lump-sum-lira/balances.csv
```

The outside file needs at least `year`, `account` and `balance` (plus `balance_today_dollars` if it
has one). Rows match on year and account, `TOTAL` included. Every gap over $1 is flagged, and a gap
that is also over 0.5% of MapleNest's balance (or a missing row) is marked MAJOR. It prints the first
year each Account drifts, which is the year to look at first, and exits 1 when anything is flagged.
Change the limits with `--abs` and `--rel`. Rounding each transaction to the cent leaves gaps of a
few cents over a 50-year plan, well under $1.

## The Gemini prompt

Run Gemini CLI from the repository root (so it can read `crosscheck/` and `CONTEXT.md`), and paste
this. Change the folder list to run it on your own exported plans instead.

````text
You are checking a retirement planner's projection engine. Build your OWN independent calculator
and compare its results with the planner's. Do not read, open, search or run anything under
Engine/ or App/ (the planner's Swift code), and do not copy logic from it: the point is an
independent check.

Inputs, for each folder in crosscheck/households/ (1-single-saver, 2-single-lump-sum,
3-couple-saving, 4-couple-lump-sum-lira, 5-couple-retired-rrif, 6-couple-early-mortgage,
7-couple-british-columbia):
- config.json: the assumptions. Read "conventions" first: it states exactly how balances are built
  (yearly; first year has no growth; later years grow last year's balance by the account's
  expectedReturn, then add that year's account rows; money earns nothing in the year it lands).
  "accounts" has each account's startingBalance and expectedReturn; "plan" has every input;
  "rules" has the 2026 federal and provincial tax and benefit rules, for the province in
  "plan" only.
- transactions.csv: every flow by year. Rows with affects_balance=yes move an account's balance
  (signed for the account). Rows with affects_balance=no are household income and spending
  (signed for the household) and never move a balance.
- docs/cross-check.md and CONTEXT.md describe the terms (RRIF, LIF, Spending Phase, and so on).
Do NOT open balances.csv until Part A step 3.

Part A (required): rebuild the balances.
1. Write a Python 3 script, crosscheck/independent/calc.py (standard library only), that reads one
   household folder's config.json and transactions.csv and writes
   crosscheck/independent/<household>/balances.csv with the columns
   year,account,balance,balance_today_dollars: one row per account per year from startYear to
   endYear, plus a row per year with account TOTAL (sum of the accounts). Round to the cent only
   when writing. balance_today_dollars = balance / (1 + inflationRate) ** (year - startYear).
2. Run it for every household.
3. For each household run:
   python3 crosscheck/compare.py crosscheck/households/<household>/balances.csv crosscheck/independent/<household>/balances.csv
   and report the result. If anything is flagged, find the first year and account that drifts,
   show the transactions for it, and explain whether the gap is in your calculator or in the
   planner's numbers. Fix your own bugs, but never change the planner's files to make them match.

Part B (second pass): check the transactions themselves, from config.json alone.
For each household, recompute these from the plan inputs and the rules, and list every year where
your figure differs from transactions.csv by more than $1 or 0.5%, with both figures:
- Recurring Contributions: monthly amounts × 12 (or yearly amounts), grown by yearlyIncrease each
  year after startYear, for the months of each year before the saving Spouse's retirementDate month.
  Compare with the year's contribution rows added together, plus any unplaced row (the account
  split is the planner's choice; check the total).
- One-time Events: each lands in its date's year for its amount (in = positive, out = negative).
- Start of retirement income: before the first Spouse's retirement year (the year of the first
  Spouse's retirementDate) there must be no withdrawal, minimum_withdrawal, cpp, oas,
  workplace_pension or tax rows at all, even if the other Spouse retired earlier. One-time Events
  (an inheritance) are never taxed.
- RRIF and LIF minimums (from that year on): the rules' RRIF minimum factor for the owner's age on 1 January (age at
  the end of the year minus 1) times the account's 1 January balance (last year's balance, before
  growth). A LIF has no minimum in the year it opens.
- CPP and OAS: from cppEstimate, cppStartAge, oasStartAge and oasResidenceYears with the rules'
  early, late and residence adjustments, grown by inflationRate.
- Spending: each retirement year's spending row should equal the Spending Phase target for the
  first Spouse's age, grown by inflationRate, times the share of the first retirement year from
  the Retirement Date's month on, unless there is a Shortfall.
- Cash: for each year after startYear, check that the money drawn (withdrawal and
  minimum_withdrawal rows, as positive amounts) + cpp + oas + workplace_pension - all tax rows -
  spending - spending_goal - mortgage equals the surplus_saved rows plus any unplaced row (within $1).
- Tax (best effort): recompute each Spouse's federal and provincial tax from the rules for their
  taxable income (withdrawals from RRSP, RRIF, LIF and LIRA, the taxable share of non-registered
  gains, CPP, OAS, pensions), and say which differences could come from pension splitting, the
  OAS recovery tax or Spousal RRSP attribution, which the planner applies.

Finish with a short summary table per household: Part A pass or fail with the largest gap, and
Part B the checks that agree and the ones that do not, each with one line on the likely reason.
````

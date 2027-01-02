# MapleNest

A personal retirement planner for one couple in Ontario or British Columbia. It projects whether their savings fund the after-tax income they want in retirement, and tracks actual balances against that plan each month.

## People

**Household**:
The couple the plan is for. Every plan has exactly two Spouses.
_Avoid_: Family, user, client

**Province**:
Where both Spouses live: Ontario (the default) or British Columbia. One for the whole plan. Sets the provincial income tax and the LIF rules, for a LIRA from another province too.
_Avoid_: Region, jurisdiction

**Spouse**:
One of the two people in the Household. Owns Accounts, and has a birth date, a Retirement Date, a Plan End Age, a CPP Estimate and CPP start age, an OAS Start Age and years of Canadian residence, and optionally a Workplace Pension.
_Avoid_: Partner, member, person

## Inputs

**Snapshot**:
The balance of every Account at one point in time, read from InvestmentTracker's latest complete month (a month where no open account's balance is missing).
_Avoid_: Portfolio, holdings

**Account**:
A single investment account owned by one Spouse, with one Account Type.
_Avoid_: Holding, position

**Account Type**:
The tax treatment of an Account: RRSP, Spousal RRSP, TFSA, FHSA, RRIF, Non-registered, LIRA, LIF or Cash. Cash has no Contribution Room limit, no Cost Base and is never taxed, not even on its growth. A LIRA is a locked-in RRSP-like Account that takes no new money and cannot be drawn on until it becomes a LIF, which pays between the RRIF minimum and the Province's LIF maximum each year. RRSPs become RRIFs by the end of the year their owner turns 71.
_Avoid_: Tax bucket (InvestmentTracker's term), wrapper

**Recurring Contribution**:
A household amount saved every month or year until one Spouse's Retirement Date, optionally growing by a yearly increase. The app decides which Accounts receive it.
_Avoid_: Savings, deposit

**One-time Event**:
A dated lump sum into or out of the Household, such as an inheritance or a house sale. It can be pinned to one Account; otherwise the app places it. Money in is entered on Saving as a "one-time deposit". Money out can no longer be added: new spending is a Spending Goal, and any a plan already has still counts and shows on Spending and goals as "one-time spending".
_Avoid_: Windfall, lump sum

**Contribution Room**:
How much a Spouse can still put into an Account Type this year, as reported by CRA. Alex types this year's figures from CRA My Account each January; later years are projected.
_Avoid_: Limit, headroom

**Marginal Rate**:
A Spouse's optional combined federal and provincial tax rate on their last dollar of income while working. Used only to reinvest RRSP and FHSA refunds.

**Retirement Date**:
The date a Spouse stops contributing. Recurring Contributions tied to them stop in the month it falls in. The plan draws on a Spouse's Accounts only once they have reached their Retirement Date and spending has started (the First Spending Year). Entered as an age in years and months, from which the date is derived.

**Spending Phase**:
A named range of the Reference Spouse's ages (such as go-go, slow-go, no-go), both ages included, each age being the one they reach during that year (so a phase from a retirement in May, before a September birthday, starts at the age they turn later that year), with a yearly after-tax spending target in today's dollars. A plan has any number of them; a retirement age covered by none (a gap) or by more than one (an overlap) is flagged. Spending starts at the Reference Spouse's Retirement Date.
_Avoid_: Income Band, goal, budget

**Spending Goal**:
Extra after-tax spending on top of the Spending Phases, in today's dollars, one-off or repeating every N years between two of the Reference Spouse's ages (both included), such as travel or replacing the car. Funded by the Withdrawal Strategy from the Reference Spouse's retirement year on.
_Avoid_: Expense, wish

**Legacy Target**:
The after-tax estate the Household wants to leave at the end of the plan, in today's dollars, shown as met or missed. The after-tax estate is the net worth in the last year less the tax on the final return, where registered money left counts as income.
_Avoid_: Inheritance goal, bequest

**Estate Value**:
What heirs would receive if both Spouses died at the end of a given year: that year's net worth less the tax on their final returns, one each. A Spouse past their Plan End Age has already left everything to the other. In the last year it is the after-tax estate. Before the First Spending Year it is high, because salary is not modelled and so not counted in that tax. A Household figure, so it is not shown for one Spouse.
_Avoid_: Inheritance (that is money coming in), estate balance

**Home**:
The Household's residence: its value, growth, and any planned downsizing. Counts in net worth and estate, never as spendable until sold.
_Avoid_: Property, real estate

**Mortgage**:
The debt against the Home, with a balance, rate and monthly payment. It reduces net worth, and its payments from the Reference Spouse's Retirement Date on are money out the plan funds until it is paid off.
_Avoid_: Loan, debt

**First Spending Year**:
The year of the Reference Spouse's Retirement Date, when the first Spending Phase starts. Before it the plan only saves: no withdrawals (not even an RRSP meltdown for a Spouse who retired earlier), no CPP, OAS or Workplace Pension, and no tax, because MapleNest never models Work Income. One-time Events are never taxed, and neither is growth inside a Non-registered Account before it is withdrawn.

**Reference Spouse**:
The Spouse whose age defines Spending Phases (Alex).

**Plan End Age**:
The age of each Spouse at which the Projection stops. Defaults to 95. The Projection runs until both Spouses reach theirs.

**Expected Return**:
The yearly nominal growth rate assumed for one Account. An Account can follow the plan-wide default return instead of its own rate.

**Volatility**:
How far a year's return can swing around each Account's Expected Return in the Stress Test: the standard deviation of yearly returns, one rate for the whole plan. Every Account but Cash swings together each year. Follows the Stock Share until it is set by hand: 7% for all bonds, 10% at 60% stocks (the default), 16% for all stocks.
_Avoid_: Risk, standard deviation (in the UI)

**Stock Share**:
The share of the Household's investments in stocks, the rest in bonds. One rate for the whole plan, used by the Bad Markets and to match the Volatility. Defaults to 60%.
_Avoid_: Asset allocation, equity mix

**Inflation Rate**:
The single yearly rate that turns today's dollars into future dollars across the whole plan.

**Cost Base**:
The part of a Non-registered Account's balance that is not taxable when withdrawn; the rest is treated as capital gain.
_Avoid_: ACB, book value

**CPP Estimate** / **OAS Start Age**:
Government benefit amounts and start ages a Spouse types in. They are benefits, not work income. The CPP Estimate is the yearly pension at 65 in today's dollars, from My Service Canada Account; OAS comes from the rules file, scaled by years of Canadian residence after 18 (40 is full).

**Workplace Pension**:
An optional pension amount and start age for a Spouse, typed in because InvestmentTracker cannot see it.

**Work Income**:
Salary or wages. MapleNest never requires it.

## Calculations

**Projection**:
The year-by-year forecast of every Account, withdrawal, tax and benefit from today to the end of the plan. Each year also shows both Spouses' ages.

**Saving years**:
The years before a Spouse's Retirement Date, when Recurring Contributions still go in. Shaded "Saving" on the charts.
_Avoid_: Forecast, simulation

**Allocation**:
How the app splits a Recurring Contribution or an incoming One-time Event across Accounts within Contribution Room, filling Account Types in the Allocation Order.

**Allocation Order**:
The order in which the Allocation fills Account Types: FHSA, RRSP, Spousal RRSP, TFSA, then Non-registered, unless Alex changes it. Cash is not in the order: it takes only what fits nowhere else.
_Avoid_: Priority, waterfall

**Withdrawal Strategy**:
Which Accounts are drawn on, in what order and how much, in each retirement year. MapleNest tries a family of them (non-registered first, RRSP and RRIF first, evening out the Spouses' taxable income, an early RRSP meltdown to the top of the first or second federal bracket, and a steady taxable income) and uses the one that best meets the Optimization Goal. For a steady income it searches for the level that suits the goal; TFSAs then fill the gap before any more is drawn from RRSPs, so no year has a tax spike it could avoid.
_Avoid_: Drawdown plan, decumulation

**Shortfall**:
The amount by which a year's after-tax income falls short of its target: the Spending Phase plus any Spending Goals. Always shown, never hidden by lowering targets.

**Headline answer**:
Shown up front: whether the money lasts, the Reference Spouse's age in the first year with a Shortfall (the run-out age), what is left at the end or the total Shortfall, and the most income the plan supports (each Spending Phase target times the Funded Percent).

**Pension Splitting**:
Moving up to half of one Spouse's eligible pension income (a Workplace Pension, or RRIF income from 65; an RRSP withdrawal from 65 counts as RRIF income, as if the amount were moved to a RRIF first) onto the other Spouse's tax return, chosen each year only when it lowers the Household's combined tax.
_Avoid_: Income splitting (too broad)

**OAS Recovery**:
The OAS recovery tax: 15% of a Spouse's net income above a yearly threshold, repaid out of their OAS and never more than it. Shown with each year's tax.
Also called the OAS clawback.

**Spousal RRSP Attribution**:
A withdrawal from a Spousal RRSP taxed to the contributing Spouse, up to what they put into Spousal RRSPs that year and the two before.

**Optimization Goal**:
What the Withdrawal Strategy maximizes once every Spending Phase is funded: largest after-tax estate (the default), least lifetime tax (every year's tax plus the final return), or highest sustainable spending (the highest Funded Percent), which also raises every Spending Phase and Spending Goal in the Projection to that level, unless it would miss the Legacy Target. The targets Alex typed are kept. Saved with each plan; the app shows all three side by side.
_Avoid_: Objective, mode

**Withdrawal Override**:
A share Alex sets for drawing from an Account Type during a Spending Phase, replacing the optimizer's choice for that phase.
_Avoid_: Manual strategy

**Funded Percent**:
The most spending the plan can support divided by the spending planned, across all Spending Phases and Spending Goals.
_Avoid_: Coverage, score

**Stress Test**:
Many runs of the Projection (1,000 in the app) with yearly returns varied around each Account's Expected Return by the Volatility, from a fixed seed so results repeat. The Withdrawal Strategy stays the same. Shown as the Success Rate and a fan chart of net worth percentiles (10th, 25th, median, 75th, 90th).
_Avoid_: Monte Carlo (in the UI), simulation

**Bad Market**:
A bad stretch of returns that starts in the First Spending Year: US markets replayed from 1929, 1966, 1973, 2000 or 2008, an early crash (stocks lose 40%, then normal returns), or a lost decade (ten years of no growth). The plan runs once through each. Every Account but Cash earns the market's return for the Stock Share, rebalanced every year (in an early crash bonds earn nothing that year), then its Expected Return once the stretch or the history ends. Replays keep the return after inflation and use the plan's Inflation Rate.
_Avoid_: Scenario, historical simulation

**Success Rate**:
The share of Stress Test runs in which every Spending Phase and Spending Goal is funded to the Plan End Age.
_Avoid_: Probability of success, confidence

**Cash Flow**:
For one year, money in by source (benefits, pensions, each Account, One-time Events) against money out (spending, Spending Goals, Mortgage, tax).
_Avoid_: Income statement, budget

**Year Detail**:
The panel that opens when Alex clicks a year in any chart: that year's net worth, money in, money out and tax, stepped year by year.

**Lifetime totals**:
Spending, tax, CPP and OAS added up over the whole Projection, and the number of years with OAS recovery (clawback). Shown on the Taxes view.

**Opportunity**:
A change to the plan that the app found by comparing strategies, shown with its dollar effect, such as delaying CPP.
_Avoid_: Tip, recommendation

**Action**:
Something to do this calendar year to follow the plan, such as a contribution to a specific Account or a RRIF conversion.
_Avoid_: Task, to-do

## Tracking

**Actual**:
The Household's real balances for one month, read from InvestmentTracker.

**Plan-vs-Actual**:
The comparison of Actuals with the Projection, summarised as on track (at or above the Projection) or behind (below it). It compares against a baseline Projection of the plan that starts from the Tracking Start month, interpolated within each year.

**Tracking Start**:
The InvestmentTracker month Plan-vs-Actual compares from: the plan's first Snapshot unless Alex picks another.

## Storage

**Plan File**:
The one local SQLite file that holds the plan. MapleNest reopens the last one on launch and saves every change to it.
_Avoid_: Database, document, save file

**Backup**:
A copy of the plan file written to the Backup Folder after each change and once a day. MapleNest keeps the last 30 and can restore any of them.
_Avoid_: Snapshot (that is an InvestmentTracker term), version

**Backup Folder**:
The folder Alex picks once for Backups, normally the folder the Google Drive desktop app syncs.

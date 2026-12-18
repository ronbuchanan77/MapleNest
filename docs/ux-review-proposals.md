# MapleNest UX/UI review: proposals

Severity: Critical = broken or unreadable; High = confusing or wrong control; Medium = inconsistent; Low = polish.
Before images live in crops/. Each proposal's mock goes in mock/<ID>.html.

## Design rules (R) — the baseline every change follows

R1 Spacing: 4-pt grid. 8 inside a control group, 12 between rows, 14 between cards, 22–24 page padding. Card padding 16/18.
R2 Type scale (6 sizes only): 11 caption/axis · 12.5 secondary · 13.5 body and inputs · 14.5 card title · 22 screen title · 28 hero number. Weights 400/500/600. Tabular figures for all amounts.
R3 Colour: chrome is greys only; colour is for data and status. Status: green good, red bad, amber warning, each with its tinted background. No colour repeats inside one chart.
R4 Which control when:
  - Segmented: 2–3 short options (one word each) that switch a VIEW (Chart/Table, Alex/Sam/Both, Today's/Future dollars). Never inside a table row, never for a data value.
  - Dropdown (quiet style, white box, hairline border, small chevron): a choice of a value among 2+ options in a form or table row (owner, account type, how often, money in/out, linked date).
  - Switch: never for data. Only an app preference that applies at once (none today). Things that exist or not (pension, home, mortgage, downsizing) use Add / Remove, like Home and Mortgage already do.
  - Checkbox: a to-do tick or a list multi-select only.
  - Stepper: small whole numbers you nudge (ages, years). Money and percentages are typed fields.
  - Primary button: at most one per card; everything else is outline or text.
R5 Linked values: one dropdown says where a value comes from ("At age…", "When Alex retires"); the number box appears only for "At age…". A range reads "58 to 69" on one line.
R6 Tables: one line per row at the minimum window width (1100). Names flex and never cut short; numbers right-aligned; row actions in a ⋯ menu or shown on hover; wide tables scroll sideways with a sticky first column and header.
R7 Charts: phase labels live in their own lane above the plot, so no bar or line ever covers text. The y-axis gets 10% headroom. Legends never break a word; past 8 series, group by account type (one hue per type, a shade per owner). An account keeps the same colour in the chart, tooltip and Year panel. The x-axis says whose age it is.
R8 One number, one name: a metric uses the same label and the same value everywhere it appears, and says which dollars it is in.
R9 Pages: an input page holds only inputs about one subject; results live on result pages. No card repeats what the header strip already shows.
R10 Messages: plain words and a next step. Technical details only in a tooltip.
R11 Labels in sentence case ("One-time events", not "One-time Events").

## A. Fixes that apply across the app

A1 [Critical] Chart labels covered by bars. Screens: Withdrawal strategy, Taxes, Overview, Net worth, Cash flow. The phase names (Saving, Bridge to benefits…) are drawn inside the plot, so tall bars paint over them; with the Year panel open they are cut to "Bridge to ben…". Fix: a 20-px label lane above the plot with the phase name centred over its band, shortened to fit ("Bridge" / "Benefits") and full name on hover; 10% y headroom. Before: withdrawals-zoom.jpg, taxes-chart.jpg, yearpanel.jpg.
A2 [Critical] Squeezed segmented controls in table rows. "Money in / Money out" on One-time events and "Month / Year" on What you keep saving wrap one letter per line. Fix: quiet dropdowns ("Money in ▾", "a month ▾") per R4. Before: spending-events.jpg, household-savings.jpg.
A3 [High] Sidebar shrinks on wide pages. On Household and accounts the sidebar is narrower than on Overview because the wide table squeezes it. Fix: fixed 248-px sidebar. Before: side-overview.jpg vs side-household.jpg.
A4 [High] Default macOS pop-up menus everywhere (Owner, Type, Account, Marginal rate, Age, Now, On, Month). They look like system grey chips and clash with the quiet style. Fix: one quiet dropdown style for all (R4). Before: household-accounts.jpg.
A5 [High] Switches used for data. Workplace pension, Rises with inflation, Downsize. Fix: pension and downsizing use Add / Remove like Home and Mortgage; indexing becomes a dropdown "Fixed amount / Rises with inflation". Before: benefits.jpg, household-property.jpg.
A6 [High] The meaningless "Age ▾" chip next to every age stepper. It actually chooses "fixed age vs linked to a retirement". Fix per R5: one dropdown "At age… / When Alex retires / When Sam retires", stepper only for "At age…"; same for dates ("On a date… / When Sam retires"). Before: spending-phases.jpg, household-property.jpg.
A7 [High] Legends break words and colours repeat. Net worth legend shows "Mortgag e", "investment s", two-line names, and 11 accounts reuse colours (Sam high-interest savings = Alex RRSP blue). Cash flow legend also wraps. Fix per R7: one hue per account type, shade per owner, legend on one or two clean lines; same colours in Year panel. Before: networth-legend.jpg, cashflow-legend.jpg, yearpanel.jpg.
A8 [High] Same idea, different names and numbers. Header "Estate at 95, after tax $3.73M"; Overview "$3.82M left" and "Left at the end"; Legacy "Projected at 99"; Stress test "at 99"; strategy cards "Estate at 99"; Lifetime tax $528k in header vs $619k "with final return" on Withdrawal strategy. Fix per R8: "Estate after tax, end of plan (2071)" everywhere; lifetime tax always shown the same way, with a note when the final return is included. Before: header.jpg, withdrawals-top.jpg.
A9 [Medium] Native grey buttons (Override, Clear, Choose Ledger…) next to quiet outline buttons. Fix: outline style everywhere, one primary per card. Before: withdrawals-top.jpg.
A10 [Medium] Raw error text "SQLite error 26: file is not a database". Fix per R10: "MapleNest couldn't open the InvestmentTracker file you picked." + Choose file… button; details in tooltip. Before: checkin.jpg, household-accounts.jpg.
A11 [Low] Capitalised glossary words in the UI (One-time Events, Spending Phases, Shortfall, Snapshot, Plan End Age). Fix: sentence case per R11.

## B. What lives on which page (overloaded pages)

B1 [High] New sidebar. Overview · YOUR PLAN: People, Accounts and property, Saving, Spending and goals, Income (CPP, OAS, pensions), Assumptions · DECISIONS: Withdrawal strategy, CPP and OAS timing, Scenarios · RESULTS: Net worth, Cash flow, Taxes, Stress test, Year by year · TRACKING: Monthly check-in, This year's actions. Today "Analysis" mixes decisions (strategy, timing, scenarios) with read-only results.
B2 [High] Split "Household and accounts" (7 cards, 4 subjects). Today: people, assumptions, investment accounts, home and mortgage, contribution room, recurring savings, savings order. After: People (spouses); Accounts and property (investment accounts + home + mortgage = what you own and owe); Saving (contribution room, what you keep saving, where savings go); Assumptions (see B3). Before: household-full.jpg.
B3 [Medium] An Assumptions page: inflation, default return, province, and the stress-test volatility (today a lone box in the Stress test corner). Each with one line of plain explanation. Before: household-people.jpg, stress.jpg.
B4 [High] Overview says each thing once. Today: header strip, headline, chart, a "Will our money last?" card that repeats the header (Money lasts, Plan funded), Opportunities, and a 70-row × 14-column projection table clipped at the right edge. After: header strip, headline, chart (Alex/Sam/Both filter moves into the chart card), Opportunities. The table moves to Results > Year by year. Before: overview-mid.jpg, overview-table.jpg.
B5 [High] Year by year page for the projection table: full width, sticky header and Year column, horizontal scroll, column groups (Ages · Balances · Money in · Money out · Tax), account groups expandable. Before: overview-table.jpg.
B6 [Medium] Results stay off input pages. The "Where the money goes" deposits chart now being added to Spending and goals (open PR 4) belongs on Cash flow as a third view (Chart / Deposits / Table). Spending and goals stays: phases, goals, one-time events, legacy.

## C. Screen by screen

C1 [Medium] People: both spouse cards equal height and identical (Remove in a ⋯ menu on each), birth date shown "March 15, 1972", retirement on one line "Retires at [− 60 +] in [May ▾]" with caption "May 1, 2032". Before: household-people.jpg.
C2 [High] Accounts table: names never cut ("Alex LIRA (former empl"), "Defaul t" checkbox wraps, the "Room this year" column also holds Cost base. After: name column flexes; Expected return is one dropdown "Default 5.5% / Custom…" with a field only when custom; Cost base its own column (blank for registered); Room column only room; delete on hover. Before: household-accounts.jpg.
C3 [High] What you keep saving: one line per entry: Name · $2,000 [a month ▾] · rises 2%/yr · From [Now ▾] to [When Alex retires ▾] · ⋯ (Split, Remove). Before: household-savings.jpg.
C4 [Low] Where savings go: drag handles and position numbers; hide disabled arrows. Before: household-savings.jpg.
C5 [Medium] Contribution room: drop the FHSA "Applies" checkbox (an empty FHSA room means none); marginal rate dropdown reads "43.41% (income $117k–$150k)" and "Not set". Before: household-savings.jpg.
C6 [High] Spending phases: one line per phase: Name · Ages [58] to [69] (or "When Alex retires" via R5) · $96,000 a year · Fully funded · ⋯. The coverage warning says what to do and offers a button: "Ages 96 to 99 have no phase. Extend No-go to 99". Before: spending-phases.jpg.
C7 [Critical] One-time events rows: Name · When [On a date ▾] [Jun 15, 2030] · [Money in ▾] · $150,000 · Account [Placed by MapleNest ▾] · ×. Before: spending-events.jpg.
C8 [High] Goals: "How often" is one dropdown "Once / Every year / Every N years…" (stepper only for N); ages read "60 to 75"; the caption ("16 times") sits under the name without the crushed "t o" text. Before: spending-goals.jpg.
C9 [Medium] Income (CPP, OAS, pensions): same row order in both columns so they line up; pension added with "Add workplace pension"; indexing dropdown; the summary block aligned at the bottom of both cards. Before: benefits.jpg.
C10 [High] Withdrawal strategy: no layout jump while strategies compute (skeleton rows of fixed height); overrides table shows each phase's split as a small stacked bar with "Customize" (outline) that reveals the three % fields; "optimizer" placeholders removed. Before: withdrawals-loading.jpg, withdrawals-top.jpg.
C11 [Medium] CPP and OAS timing: grid fills the card width; a small colour key (better / worse than today); filters labelled ("Spouse", "Measure"); the picked-cell detail sits beside the grid so pick-and-see needs no scrolling. Before: timing.jpg.
C12 [Low] Stress test: volatility moves to Assumptions (B3); "at 99" becomes "end of plan (2071)" (A8). Before: stress.jpg.
C13 [Medium] Year detail panel: hide accounts at $0 (one line "3 accounts empty"), colours match the chart (A7), panel phase labels fit (A1). Before: yearpanel.jpg.
C14 [Medium] Monthly check-in empty state: friendly message, what check-in does, and a "Choose InvestmentTracker file…" primary button (A10). Header strip "Check-in —" reads "Not set up". Before: checkin.jpg.
C15 [Low] Scenarios: five measure cards leave a hole; use a 3+2 grid or a single comparison table. Before: scenarios.jpg.
C16 [Medium] Cash flow: money-out colours too alike (Spending, Goals, Mortgage, Tax all dark greys); use distinct muted tones and a one-line legend. Before: cashflow-legend.jpg.

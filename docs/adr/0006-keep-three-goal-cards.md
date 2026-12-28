# Keep the three goal cards for withdrawals

The Withdrawal strategy page asks what outcome the Household wants, through three cards: leave the most, pay the least tax, or spend the most. MapleNest picks the Withdrawal Strategy that suits the choice. On 2026-12-27 Alex tried a version that replaced the cards with a clickable list of strategies and rejected it, because the cards were easier to understand.

The complaint behind that version was that choosing a goal changed nothing: Withdrawal Overrides silently replaced the strategy, and one strategy could win all three goals. So "Spend the most" now raises spending to the Funded Percent, and a strategy with a steady taxable income is searched for each goal. Least tax still means the lowest total, so a single year can still spike.

## Considered Options

- A clickable strategy list with an Automatic choice: built and rejected.
- Ordering withdrawals by account: rejected, since the owner thinks in outcomes.

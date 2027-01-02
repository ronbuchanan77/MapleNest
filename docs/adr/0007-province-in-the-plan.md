# The plan has one Province

The plan gains a `province` field, `"ON"` or `"BC"`, chosen on the Assumptions page. It sets the provincial income tax and the LIF rules for both Spouses in every year. It is optional and defaults to Ontario, so existing plans open with the same numbers and `formatVersion` stays 1. An older MapleNest ignores the field and shows a British Columbia plan with Ontario tax.

Each province is its own block in the yearly rules file, with its own type, because their rules differ in kind: Ontario has a surtax and a Health Premium; British Columbia has an income-tested tax reduction and no indexing until 2031. Another province is a new block and a new `Province` case.

## Consequences

- A LIRA follows the law of the pension it came from, which may not be where the Household lives. MapleNest uses the Household's Province for it. Between these two provinces only the earliest LIF age differs: 50 in British Columbia, 55 in Ontario.
- Changing Province keeps the marginal rates typed for refunds, and the Assumptions page says to pick them again.
- A move between provinces partway through the plan can't be entered.

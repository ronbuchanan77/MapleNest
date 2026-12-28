# UI rules

Read before changing a screen, chart or any text the user sees. The overall look is decided in ADR 0005.

## Text
- No explanatory sentence by default. Add one only if, without it, someone would type the wrong number, misread a result or miss a consequence.
- Keep it to one line of about 12 words, beside the field it affects, and say it once.
- Describe what the number means to the user, never how the app works inside.
- A tooltip adds something the button's label doesn't say.
- `CardTitle.subtitle` and `ScreenTitle.lead` are optional. Leave them out unless the first rule is met.

## Controls
- Related controls share a line: a value with its month, a "from" with its "to".
- Use the shared controls in `Controls.swift`, not default macOS pop-ups and switches.
- A control visibly changes something, or says why it can't.
- When the owner reports a problem, fix that narrow complaint before proposing a redesign.

## Charts
- Colour is for data and status only.
- Phase names go in the lane above the plot, so bars never cover text.
- For stacked bars with explicit bounds use `RectangleMark`. `BarMark` with four bounds stalls the type checker.

## Checking a screen
Look at every changed screen at the default window width, for clipped or squeezed text and for related controls that have stacked. Include ages linked to a retirement date.

## December 2026 UX review
The proposals are in `ux-review-proposals.md`. All of them shipped except:
- **A7**, grouping account colours by type: rejected.
- **A11**, sentence case for glossary words: rejected.
- **A8**, one name for each number: never decided.

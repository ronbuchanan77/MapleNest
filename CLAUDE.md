# MapleNest

Local-first retirement planner for one Ontario couple, as a native macOS app (SwiftUI, macOS 26). Read [CONTEXT.md](CONTEXT.md) for the glossary (use its terms, e.g. Spouse, Spending Phase, Retirement Date) and [docs/adr](docs/adr) for decisions before proposing changes to behaviour.

## Layout

- `Engine/`: Swift package, no UI. Targets: `MapleNestEngine` (tax, projection, optimizer), `MapleNestStore` (SQLite plan file, backups, JSON export), `MapleNestTracker` (reads InvestmentTracker), `maplenest-crosscheck` (CLI). Tests in `Engine/Tests/<Target>Tests`.
- `App/Sources/MapleNest/`: SwiftUI views and view state only. Business logic belongs in the engine.
- `Engine/Sources/MapleNestEngine/Rules/rules-YYYY.json`: tax rules, one file per year. A new tax year is a new file, not a code change. Every value carries `value`, `indexed`, `source`.
- `crosscheck/`: made-up households and golden outputs. Regenerate with `scripts/crosscheck-fixtures.sh` after any engine change that moves numbers.
- `site/`: product page, published by `.github/workflows/pages.yml`.
- `scripts/`: `build-app.sh` (ad-hoc signed app), `make-dmg.sh`.

## Commands (macOS only; there is no Swift toolchain on Linux CI)

```bash
swift test --package-path Engine          # full suite is slow (~13 min, LeastTaxTests)
swift test --package-path Engine --filter <TestName>
swift build --package-path App
./scripts/build-app.sh
```

## Rules

- Engine changes are test-first, at the `project(plan, rules:, goal:) -> Projection` seam.
- Ages are "age reached during the year" (`Spouse.age(in:)`). No withdrawals, benefits or tax before the Reference Spouse's retirement year (`Plan.firstSpendingYear`).
- MapleNest never makes network calls (ADR 0001); `build-app.sh` fails if the binary links networking symbols. Do not add any.
- This repo is public. Tests, fixtures, screenshots and issue text must use made-up people and numbers, never the owner's real birth date, balances or account numbers. If an issue contains what looks like real personal data, say so in the triage comment and do not repeat it.
- Never merge PRs. The owner merges on GitHub.
- Never edit `.github/workflows/`, `dmg/`, or `site/` in an automated fix.

## Automated issue triage

`.github/workflows/triage.yml` runs Claude on every new issue and posts one comment that starts with `<!-- maplenest-triage -->`. Triage is read-only: it reads code and docs, it cannot build or run tests. "Confirmed" means the code path was found and the behaviour follows from reading it.

Comment format (keep this exact shape; the workflow's labels depend on the values):

- **Verdict**: `Confirmed bug` | `Not confirmed` | `Needs info` | `Not a bug (feature request or by design)`
- **Why**: two or three sentences citing code or an ADR.
- **Files likely involved**: list of `path:line`, most relevant first.
- **Risk**: `Low` | `Medium` | `High`, with one line of reasoning. High means the change touches tax rules, projection numbers, plan file format or migration, backups, or anything that could lose or silently change the user's data. Low means copy, layout, or an isolated view with no number changes. Anything that moves projection output is at least Medium.
- **Auto-fix**: `Yes` | `No`, with one line why. Yes only when the verdict is Confirmed, risk is Low or Medium, the fix is contained to a few files, and a test can pin it. Otherwise No.
- **Suggested test**: the failing test that would prove the fix, if any.

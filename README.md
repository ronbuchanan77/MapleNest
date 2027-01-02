# MapleNest

A free, local-first retirement planner for one couple in Ontario or British Columbia, as a native macOS app. See the v1 spec (issue #1), the glossary in [CONTEXT.md](CONTEXT.md) and the decisions in [docs/adr](docs/adr).

![The planning workspace, shown with made-up data](site/images/overview.jpg)

## Layout

- `Engine/`: the `MapleNestEngine` Swift package. No UI. Its one seam is `project(plan, rules:, goal:) -> Projection`. Tests live in `Engine/Tests`.
- `Engine/Sources/MapleNestEngine/Rules/`: one rules file per tax year (`rules-2026.json`), federal, Ontario and British Columbia brackets, credits and LIF rules, with Ontario's surtax and Health Premium and BC's tax reduction. Every value has a source link and says whether it is indexed; years after the latest file grow the indexed values by the plan's Inflation Rate. A new tax year is a new file, not a code change.
- `Engine/Sources/MapleNestStore/`: the plan file (one local SQLite file, reopened on launch, saved after every change), Backups and the JSON export. Both are described in [docs/plan-json-format.md](docs/plan-json-format.md). Its tests live in `Engine/Tests/MapleNestStoreTests`.
- `App/`: the SwiftUI app (macOS 26). It depends on `Engine` by path and holds only views and view state.
- `scripts/build-app.sh`: wraps the app in `build/MapleNest.app`, and renders its icon from `App/Sources/MapleNest/IconArt.swift` (also the sidebar mark) with `scripts/make-icon`.

## Requirements

- macOS 26 or later
- Xcode 26 or later (for the Swift 6.2+ toolchain and Swift Charts). No paid developer account is needed.

## Run the tests

```bash
swift test --package-path Engine
```

## Your data

MapleNest keeps the plan in `~/Library/Application Support/MapleNest/Plan.maplenest` and never makes network calls; `scripts/build-app.sh` fails if the app links any networking API. Use File > Export Plan as JSON… to get a copy in an open format.

Backups: choose a Backup Folder (normally your Google Drive folder) in Settings (MapleNest > Settings…, Cmd+, or click the backup status in the sidebar). MapleNest then copies the plan file there a few seconds after each change and once a day, keeps the last 30 (`MapleNest Backup 2026-12-12 at 14.30.05.maplenest`), and lists them in Settings with a Restore button. The sidebar says only whether there is a recent Backup (two days old or less), and warns if it is stale, failed or not set up. Restoring backs up the current plan first. MapleNest does not sign in to Google; the Google Drive app does the uploading (ADR 0004).

## Run the app

Quickest, from the terminal:

```bash
swift run --package-path App
```

Or build a double-clickable app with an ad-hoc signature:

```bash
./scripts/build-app.sh
```

```bash
open build/MapleNest.app
```

You can drag `build/MapleNest.app` into `/Applications`. Because it is signed ad hoc rather than with a developer ID, macOS may ask you to confirm the first launch (right-click the app and choose Open).

## Open in Xcode

Open `App/Package.swift` in Xcode to edit and run the app, or `Engine/Package.swift` to work on the engine and its tests.

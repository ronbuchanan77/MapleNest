# Testing and trying the app

## Engine tests
The full suite takes about 13 minutes in debug. This optimized run takes seconds once compiled:

```bash
swift test -c release -Xswiftc -enable-testing --package-path Engine
```

After an engine change that moves numbers, run `scripts/crosscheck-fixtures.sh` and review the diff (`cross-check.md`).

## Running the app on made-up data
MapleNest opens the owner's real plan and InvestmentTracker ledger by default, and copies with another bundle id still find them. To check a build safely:

1. Copy the built app, and give the copy its own `CFBundleIdentifier`, such as `local.maplenest.Review`. Sign it again with `codesign --force --sign -`.
2. Point the copy at a demo plan: `defaults write local.maplenest.Review lastPlanFile <demo .maplenest file>`. Make the plan from `plan-json-format.md`, with the made-up couple Alex and Sam.
3. Point it away from the real ledger: `defaults write local.maplenest.Review trackerLedgerFile <file>`. The file must exist, for example one containing `{}`. If it is missing, the app falls back to the real ledger.

Its own bundle id also lets computer-use tools tell the copy from the owner's running app.

## Checking hover
Background computer use can't hover; that needs full-screen control. If a hover does nothing, first check that no other window is covering that part of the app.

## Installing
"Deploy" means installing on this Mac: run the engine tests and `scripts/build-app.sh`, then `ditto build/MapleNest.app /Applications/MapleNest.app`. Quit and reopen MapleNest afterwards, or the old build keeps running.

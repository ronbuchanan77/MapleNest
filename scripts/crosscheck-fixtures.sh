#!/bin/zsh
# Rewrites the cross-check files of every test household in crosscheck/households from its plan.json.
# Run after an engine change that moves the numbers, then review the diff (docs/cross-check.md).
set -euo pipefail
cd "$(dirname "$0")/.."
# Debug, like `swift test`, so the numbers match the test that checks these files.
swift build --package-path Engine --product maplenest-crosscheck
tool="$(swift build --package-path Engine --show-bin-path)/maplenest-crosscheck"
for folder in crosscheck/households/*/; do
  name="$(basename "$folder")"
  "$tool" "$folder/plan.json" "$folder" "$name"
done

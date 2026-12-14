#!/bin/zsh
# Builds build/MapleNest.dmg, holding just the app. Attach it to the GitHub Release.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
ditto build/MapleNest.app "$stage/MapleNest.app"
hdiutil create -quiet -volname MapleNest -srcfolder "$stage" -fs HFS+ -format UDZO -ov build/MapleNest.dmg
echo "Built build/MapleNest.dmg"

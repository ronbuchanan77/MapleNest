#!/bin/zsh
# Builds build/MapleNest.dmg, with the app beside a link to Applications (drag to install). Attach it to the GitHub Release.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
ditto build/MapleNest.app "$stage/MapleNest.app"
ln -s /Applications "$stage/Applications"
mkdir "$stage/.background"
cp dmg/background.tiff "$stage/.background/"
cp dmg/DS_Store "$stage/.DS_Store" # the saved window layout
hdiutil create -quiet -volname MapleNest -srcfolder "$stage" -fs HFS+ -format UDZO -ov build/MapleNest.dmg
echo "Built build/MapleNest.dmg"

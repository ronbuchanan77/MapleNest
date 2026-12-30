#!/bin/zsh
# Builds MapleNest.app into build/ with an ad-hoc signature, for this Mac only. scripts/release.sh signs it again for release.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --package-path App
bin="$(swift build -c release --package-path App --show-bin-path)/MapleNest"

app="build/MapleNest.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/MapleNest"
# The engine's rules files travel in its SwiftPM resource bundle, which Bundle.module finds in Contents/Resources.
cp -R "$(dirname "$bin")/MapleNestEngine_MapleNestEngine.bundle" "$app/Contents/Resources/"

# MapleNest never talks to a network (ADR 0001). Fail the build if the binary links any networking API.
if nm -u "$bin" | grep -E 'URLSession|NWConnection|nw_connection|CFSocket|CFStream|^_socket$|^_connect$'; then
    echo "error: MapleNest must not make network calls, but the binary links the networking symbols above" >&2
    exit 1
fi

# The icon is drawn in code (IconArt.swift), so it is rendered fresh on every build.
icon="build/icon"
rm -rf "$icon"
mkdir -p "$icon"
swiftc -o "$icon/make-icon" App/Sources/MapleNest/IconArt.swift scripts/make-icon/main.swift
"$icon/make-icon" "$icon/AppIcon.iconset"
iconutil -c icns "$icon/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"

# The build number is the commit count; the About window shows it with the build date.
build="$(git rev-list --count HEAD)"
build_date="$(LC_ALL=C date '+%-d %b %Y')"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>MapleNest</string>
    <key>CFBundleDisplayName</key><string>MapleNest</string>
    <key>CFBundleIdentifier</key><string>local.maplenest.MapleNest</string>
    <key>CFBundleExecutable</key><string>MapleNest</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.1.1</string>
    <key>CFBundleVersion</key><string>$build</string>
    <key>BuildDate</key><string>$build_date</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.finance</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$app"
echo "Built $app"

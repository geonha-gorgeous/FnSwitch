#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
stage="$(mktemp -d "$PWD/.build/package.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT

# Rebuild the native binary for this Mac. Keep the copied app independent from the source tree.
swift build --configuration release --jobs 1 --disable-index-store
bin="$(swift build -c release --show-bin-path)"
app="$stage/FnSwitch.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/FnSwitch" "$app/Contents/MacOS/FnSwitch"
install -m 644 Tools/Info.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
for language in en ko; do
    source="Sources/FnSwitch/Resources/$language.lproj"
    /usr/bin/plutil -lint "$source/Localizable.strings" "$source/InfoPlist.strings"
    /usr/bin/ditto "$source" "$app/Contents/Resources/$language.lproj"
done
swift Tools/AppIcon.swift "$stage/AppIcon.iconset"
/usr/bin/iconutil --convert icns "$stage/AppIcon.iconset" --output "$app/Contents/Resources/AppIcon.icns"
/usr/bin/codesign --force --sign - --timestamp=none --options runtime --entitlements Tools/FnSwitch.entitlements "$app"
/usr/bin/codesign --verify --strict --verbose=2 "$app"
if [[ -d dist/FnSwitch.app ]]; then mv dist/FnSwitch.app "$stage/old.app"; fi
mv "$app" dist/FnSwitch.app
printf '%s\n' "$PWD/dist/FnSwitch.app"

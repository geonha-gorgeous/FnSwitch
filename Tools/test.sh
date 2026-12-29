#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d "$TMPDIR/FnSwitchProbe.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Receiver.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Receiver</string>
<key>CFBundleIdentifier</key><string>io.github.geonha-gorgeous.FnSwitch.QA.Receiver</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSBackgroundOnly</key><true/>
</dict></plist>
PLIST
swiftc -swift-version 6 Tools/RouteProbe.swift -o "$app/Contents/MacOS/Receiver"
codesign --force -s - --timestamp=none "$app"
export FNSWITCH_TEST_RECEIVER="$app"
swift test -j 1 --disable-index-store "$@"

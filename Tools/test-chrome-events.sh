#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d "$TMPDIR/FnSwitchChromeProbe.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/ChromeProbe.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cat > "$app/Contents/Info.plist" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ChromeProbe</string>
<key>CFBundleIdentifier</key><string>io.github.geonha-gorgeous.FnSwitch.QA.ChromeProbe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSBackgroundOnly</key><true/>
<key>NSPrincipalClass</key><string>ProbeApplication</string>
<key>NSAppleScriptEnabled</key><true/>
<key>OSAScriptingDefinition</key><string>Probe.sdef</string>
</dict></plist>
XML
cp Tools/ChromeProbe/Probe.sdef "$app/Contents/Resources/"
swiftc -swift-version 6 -parse-as-library Tools/ChromeProbe/Probe.swift \
    Sources/FnSwitch/{L10n,Destination,MeridianTabs,Choice,ChromeTabs,ChromeEvents}.swift \
    -o "$app/Contents/MacOS/ChromeProbe"
codesign --force -s - --timestamp=none --options runtime "$app"
"$app/Contents/MacOS/ChromeProbe"

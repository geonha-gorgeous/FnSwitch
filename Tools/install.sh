#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source_app="$PWD/dist/FnSwitch.app"
target="$HOME/Applications/FnSwitch.app"
identifier=io.github.geonha-gorgeous.FnSwitch
mkdir -p "$HOME/Applications"
bash Tools/build.sh
/usr/bin/codesign --verify --strict "$source_app"
[[ "$(plutil -extract CFBundleIdentifier raw -o - "$source_app/Contents/Info.plist")" = "$identifier" ]] || exit 1
if [[ -e "$target" ]]; then
    if [[ -L "$target" ]] || [[ "$(plutil -extract CFBundleIdentifier raw -o - "$target/Contents/Info.plist")" != "$identifier" ]]; then
        printf '%s\n' 'A different app already exists at the install location.' >&2
        exit 1
    fi
    if pgrep -x FnSwitch >/dev/null; then
        printf '%s\n' 'Quit FnSwitch from the menu bar and run the installer again.' >&2
        exit 1
    fi
fi
stage="$(mktemp -d "$HOME/Applications/.fnswitch-install.XXXXXXXX")"
cleanup() {
    if [[ -d "$stage/previous.app" && ! -e "$target" ]]; then mv "$stage/previous.app" "$target"; fi
    rm -rf "$stage"
}
trap cleanup EXIT
ditto "$source_app" "$stage/FnSwitch.app"
/usr/bin/codesign --verify --strict "$stage/FnSwitch.app"
if [[ -d "$target" ]]; then mv "$target" "$stage/previous.app"; fi
mv "$stage/FnSwitch.app" "$target"
if ! /usr/bin/codesign --verify --strict "$target" || ! /usr/bin/open -g -j -a "$target" --args --background; then
    mv "$target" "$stage/failed.app"
    exit 1
fi
printf '%s\n' "$target"

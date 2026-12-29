#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash Tools/build.sh

# Launch the packaged executable in read-only mode. No changes to the user's language settings.
app="$PWD/dist/FnSwitch.app/Contents"
check_language() {
    local output purpose
    purpose=$(/usr/bin/plutil -extract NSAppleEventsUsageDescription raw -o - "$app/Resources/$2.lproj/InfoPlist.strings")
    output=$("$app/MacOS/FnSwitch" -AppleLanguages "$1" --check-language)
    if [[ "$output" != "$2 $3"$'\n'"$purpose" ]]; then
        printf 'Unexpected localization for %s\n%s\n' "$1" "$output" >&2
        exit 1
    fi
    printf '%s -> %s\n' "$1" "$2"
}
check_language '(en-GB,ko-KR)' en 'Shortcut Settings…'
check_language '(ko-KR,en-US)' ko '단축키 설정…'
check_language '(fr-FR,ko-KR)' ko '단축키 설정…'
check_language '(fr-FR)' en 'Shortcut Settings…'

for language in en ko; do
    FNSWITCH_TEST_LANGUAGE="$language" bash Tools/test.sh --filter LocalizationTests
done

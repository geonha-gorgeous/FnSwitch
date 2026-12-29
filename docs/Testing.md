# Testing FnSwitch

Run these commands from the repository root on a Mac with Swift 6 and a macOS SDK. The app uses system frameworks. The optional browser harnesses also need Python 3.

## Baseline

```sh
bash Tools/test.sh
bash Tools/test-languages.sh
bash Tools/test-chrome-events.sh
xcrun swift-format lint --strict -r Sources Tests Tools Package.swift
```

The first command builds a temporary background app to receive a test URL. The interaction tests send events to a transparent, nonactivating panel owned by the test process. They use sample settings, sessions, app rows, and tabs. Tests that require an external app, shortcut registration, or a screenshot directory skip unless you opt in.

The language script builds the release app, checks the menu label and the macOS Automation usage description under four language lists, then runs localization tests for both languages. The Apple Events probe checks tab movement, selection, and private-window exclusion with a test app.

## Native screenshots

```sh
out="$(mktemp -d)"
for lang in en ko; do
  FNSWITCH_TEST_LANGUAGE="$lang" FNSWITCH_PREVIEWS="$out/$lang" \
    bash Tools/test.sh --filter RenderTests
done
printf 'Previews in %s\n' "$out"
```

The README uses `overview-window.png`, `dark-window.png`, `chrome-light-window.png`, and `meridian-dark-window.png`. The preview window stays offscreen. Its sample destinations come from [PreviewData.swift](../Tests/FnSwitchTests/PreviewData.swift). App icons reflect the apps installed on the test Mac.

## Optional integration tests

| Check | Command | Requirements |
| --- | --- | --- |
| Chrome | `python3 Tools/test-chrome.py` | Google Chrome in `/Applications` and existing Automation permission for the test host |
| Meridian | `python3 Tools/test-meridian.py` | Meridian in `/Applications` with support for its background test mode |
| Shortcut registration | `FNSWITCH_REGISTER_TEST=1 bash Tools/test.sh --filter HotKeyTests` | Quit FnSwitch first. The test temporarily registers all six shortcuts and sends process-local Carbon events. |
| Codex links | `bash Tools/test.sh --filter CatalogTests` | Set `FNSWITCH_TEST_THREAD` to a local session UUID to include the optional handler check. Keep it out of logs and commits. |

Both browser harnesses use temporary profiles and local web pages. Run `python3 Tools/test-chrome.py --suite` to start both harnesses and run the full suite. It inherits the optional flags above.

## Read-only diagnostics

- `dist/FnSwitch.app/Contents/MacOS/FnSwitch --check-language` prints the selected language, settings menu label, and Chrome permission description.
- `dist/FnSwitch.app/Contents/MacOS/FnSwitch --check` checks saved destinations without opening them. It does not test physical keys.
- `--check-chrome` checks Automation access for the calling process without requesting permission. A shell may have different permission from an app launched through Finder.
- `--check-meridian` reports the number of available spaces and tabs without printing titles or URLs.

## Manual checks

1. Assign a tab to a number and switch away from it. Press the shortcut, move the tab to another window, then try the shortcut again.
2. Press the number without Fn in a text field. Pause shortcuts, resume them, then clear the assignment.
3. Switch FnSwitch’s language in macOS, restart the app, and check that your labels and selected destinations remain intact.

Return to the [README](../README.md).

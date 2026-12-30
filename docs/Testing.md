# Testing FnSwitch

Run these commands from the repository root on a Mac with Swift 6 and a macOS SDK. The app uses system frameworks. The optional browser harnesses also need Python 3.

## Baseline

```sh
bash Tools/test.sh
bash Tools/test-languages.sh
bash Tools/test-chrome-events.sh
xcrun swift-format lint --strict -r Sources Tests Tools Package.swift
```

The first command builds a temporary background app to receive a test URL. The interaction tests send events to a transparent, nonactivating panel owned by the test process. They use sample settings, sessions, app rows, tabs, and numbered desktops. Tests that require an external app, shortcut registration, desktop switching, or a screenshot directory skip unless you opt in.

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

The README uses `overview-window.png`, `dark-window.png`, `chrome-light-window.png`, `meridian-dark-window.png`, and `desktops-light-window.png`. The preview window stays offscreen. Its sample destinations come from [PreviewData.swift](../Tests/FnSwitchTests/PreviewData.swift). App icons reflect the apps installed on the test Mac.

## Optional integration tests

| Check | Command | Requirements |
| --- | --- | --- |
| Chrome | `python3 Tools/test-chrome.py` | Google Chrome in `/Applications` and existing Automation permission for the test host |
| Meridian | `python3 Tools/test-meridian.py` | Meridian in `/Applications` with support for its background test mode |
| Shortcut registration | `FNSWITCH_REGISTER_TEST=1 bash Tools/test.sh --filter HotKeyTests` | Quit FnSwitch first. The test temporarily registers all six shortcuts and sends process-local Carbon events. |
| Codex links | `bash Tools/test.sh --filter CatalogTests` | Set `FNSWITCH_TEST_THREAD` to a local session UUID to include the optional handler check. Keep it out of logs and commits. |

Both browser harnesses use temporary profiles and local web pages. Run `python3 Tools/test-chrome.py --suite` to start both harnesses and run the full suite. It inherits the optional flags above.

## Live desktop round trip

The default suite uses simulated displays. To verify the real switch, start on Desktop 1 with one display, two ordinary desktops, and different visible windows on each. Leave the keyboard and mouse idle during this test. It briefly changes the visible desktop and checks the return to Desktop 1.

```sh
FNSWITCH_DESKTOP_ROUNDTRIP=1 bash Tools/test.sh --filter DesktopIntegrationTests
```

The test uses the same route as a shortcut. It checks the current Space ID, the set of visible window IDs and the frontmost app after returning. It sends no global keys and leaves stored assignments alone. Full-screen apps and multiple displays have fixture coverage only. The bridge uses private macOS APIs, so rerun the live check on each new macOS version.

## Read-only diagnostics

- `dist/FnSwitch.app/Contents/MacOS/FnSwitch --check-language` prints the selected language, settings menu label, and Chrome permission description.
- `dist/FnSwitch.app/Contents/MacOS/FnSwitch --check` checks saved destinations without opening them. It does not test physical keys.
- `--check-desktops` reports display and desktop counts and active desktop numbers without switching.
- `--check-chrome` checks Automation access for the calling process without requesting permission. A shell may have different permission from an app launched through Finder.
- `--check-meridian` reports the number of available spaces and tabs without printing titles or URLs.

## Manual checks

1. Assign a tab to a number and switch away from it. Press the shortcut, move the tab to another window, then try the shortcut again.
2. Press the number without Fn in a text field. Pause shortcuts, resume them, then clear the assignment.
3. Switch FnSwitch’s language in macOS, restart the app, and check that your labels and selected destinations remain intact.
4. Choose Desktops and assign Desktop 2. Move to Desktop 1 and try the assigned key. Press it again on Desktop 2 to check that the current desktop stays visible.

Return to the [README](../README.md).

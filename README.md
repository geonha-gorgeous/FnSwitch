<p align="center"><img src="docs/images/icon.png" width="88" alt=""></p>
<h1 align="center">FnSwitch</h1>
<p align="center">Jump to a specific browser tab, Codex conversation, Mac app, or desktop with <kbd>fn</kbd> + <kbd>1</kbd> through <kbd>6</kbd>.</p>
<p align="center"><a href="README.ko.md">한국어</a> · <a href="#install">Install</a> · <a href="#try-it-with-two-tabs">Try it with two tabs</a> · <a href="#privacy-and-permissions">Privacy</a></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/shortcuts-dark.png">
    <img src="docs/images/en/shortcuts.png" width="676" alt="FnSwitch shortcuts for a Codex conversation, a Meridian tab, Finder, a Chrome tab, Swift documentation, and one unassigned key.">
  </picture>
</p>

Keep your team notes on <kbd>fn</kbd> + <kbd>4</kbd>. Open another Chrome window, rearrange the tabs, then press the shortcut. FnSwitch finds the original tab and brings its window forward. Bind a Codex conversation to <kbd>fn</kbd> + <kbd>1</kbd> to return to the same thread.

FnSwitch lives in the menu bar. It adds no switcher overlay or transition animation. When you open an app or tab on another desktop, macOS may still animate the move. A closed app needs time to launch.

## Install

You need macOS 14 or later and a Swift 6 toolchain with the macOS SDK. The installer builds and signs the app locally. There are no third-party Swift packages.

```sh
git clone https://github.com/geonha-gorgeous/FnSwitch.git
cd FnSwitch
bash Tools/install.sh
```

Look for `fn` in the menu bar. The installer starts `~/Applications/FnSwitch.app` in the background. All six shortcuts start empty on a new Mac. The screenshots use sample data.

To update, quit FnSwitch from the menu bar, run `git pull --ff-only` in the project folder, then run `bash Tools/install.sh` again. Your shortcuts live outside the app.

## Try it with two tabs

1. Open two tabs in a regular Chrome window.
2. Click `fn` → `Shortcut Settings…` → `Fn + 4` → `Chrome Tabs`. Allow FnSwitch to control Google Chrome when macOS asks.
3. Select the first tab. FnSwitch saves your choice immediately.
4. Switch to the second tab. Hold <kbd>fn</kbd> and press <kbd>4</kbd> on the number row to return to the first.

| Chrome · Filter by window | Meridian · Find pinned tabs and favorites |
| --- | --- |
| [![Chrome tabs in two windows with Team notes assigned](docs/images/en/chrome.png)](docs/images/en/chrome.png) | [![Meridian tabs with a pinned roadmap and a favorite](docs/images/en/meridian.png)](docs/images/en/meridian.png) |

## Switch between desktops

In `Shortcut Settings…`, choose `Fn + 5` → `Desktops` → `Desktop 1`. Then assign `Fn + 6` to `Desktop 2`. Either key takes you straight to its desktop. In the picker, the checkmark shows the assignment and `Current desktop` marks the desktop you’re viewing.

<p align="center"><img src="docs/images/en/desktops.png" width="568" alt="Desktop 1 is on screen. The checkmark beside Desktop 2 shows that Fn + 6 goes there."></p>

FnSwitch saves the desktop number. Each press looks up that position in [Mission Control](https://support.apple.com/guide/mac-help/mh14112/mac), skipping full-screen apps. If you reorder your desktops, the shortcut follows the number. If the number disappears, select another desktop or add one in Mission Control.

## Choose a destination

| In Shortcut Settings | What you can do |
| --- | --- |
| Apps | Choose an installed app or drag it onto a shortcut. |
| Codex | Search local sessions by title or paste a session ID or `codex://threads/…` link. |
| Meridian Tabs | Find a web tab by title, site, space, or folder. Choose a pinned tab or favorite to use a saved sidebar item. |
| Chrome Tabs | Search by title, site, or window name. The shortcut follows the tab when you move it between windows. |
| Files & Folders | Choose a file or folder, or drop it onto a shortcut. |
| Link | Save a web address or app link. Use this for a page you want to open even after closing its tab. |
| Desktops | Pick a numbered macOS desktop. The shortcut number and desktop number can differ. |

Use the arrow on a row to try the destination. Open `…` to rename, move, swap, or clear it. Renaming only changes the label in FnSwitch. `Esc` cancels an edit. `Pause Shortcuts` releases the keys and keeps your choices.

<details>
<summary>What happens when a tab closes or the browser restarts?</summary>

An ordinary tab shortcut follows one live tab. If you close it, select another tab in settings. After a browser restart, FnSwitch can reconnect if the original address was unique at assignment and matches exactly one open tab. Meridian also checks the space. If the match is ambiguous, choose the tab again.

</details>

<details>
<summary>Language, login, and text size</summary>

FnSwitch follows the first supported language in your Mac’s preferred list, with English as the fallback. You can also [choose a language for FnSwitch alone](https://support.apple.com/guide/mac-help/mh26684/mac). Restart the app after changing its language. Your labels and shortcuts stay the same.

Enable `Launch at login` to start FnSwitch with your Mac. In settings, use `⌘ +` and `⌘ -` to adjust text size and `⌘ 0` to reset it. In a narrow window, choose a destination type from the `Type` menu.

</details>

## Privacy and permissions

- [Keyboard](Sources/FnSwitch/HotKeys.swift) · FnSwitch registers only assigned key combinations. It does not monitor general typing or require Accessibility access.
- [Chrome](Sources/FnSwitch/ChromeEvents.swift) · The tab picker uses macOS Automation and skips Incognito windows. No extension is required. If you declined access, [review Automation settings](https://support.apple.com/guide/mac-help/mchl108e1718/mac) and retry.
- [Meridian](Sources/FnSwitch/MeridianConnection.swift) · Tab switching uses Meridian’s local agent interface and respects its access rules. Read-only access cannot switch tabs.
- [Codex](Sources/FnSwitch/SessionCatalog.swift) · FnSwitch reads local session metadata for search. It does not read message bodies or send prompts. The integration depends on the desktop app’s local index and link support.
- [Desktops](Sources/DesktopBridge/DesktopBridge.m) · Direct switching uses private macOS window management APIs. It requires no extra permissions or changes to system shortcuts. We tested it on macOS 26.4 with one display. Other versions may lack these APIs. Other destinations work independently.
- [Settings](Sources/FnSwitch/Settings.swift) · Keep `~/Library/Application Support/FnSwitch/shortcuts.json` private. It can contain names, paths, session IDs, and links. Browser tab assignments store a title, identifiers, and a URL hash when available. A shortcut saved as a `Link` stores the URL itself.

## Build and test

```sh
bash Tools/build.sh               # Build dist/FnSwitch.app without installing
bash Tools/test.sh                # Run XCTest with a background URL receiver
bash Tools/test-languages.sh      # Verify English, Korean, and fallback in the app bundle
bash Tools/test-chrome-events.sh  # Exercise Apple Events against a local test app
```

See the [testing guide](docs/Testing.md) for isolated browser tests and offscreen screenshots.

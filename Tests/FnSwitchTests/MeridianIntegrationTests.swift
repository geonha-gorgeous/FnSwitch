import AppKit
import XCTest

@testable import FnSwitch

@MainActor
final class MeridianIntegrationTests: XCTestCase {
    /// Only the dedicated background test process can pass the location, PID and two-page checks.
    /// Never select a tab in the person's regular Meridian profile or request foreground activation.
    func testBrowserSelectsAnExistingTab() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["FNSWITCH_TEST_PROFILE"], let pid = env["FNSWITCH_TEST_PID"].flatMap(Int32.init),
            let base = env["FNSWITCH_TEST_ADDRESS"], base.hasPrefix("http://127.0.0.1:")
        else { throw XCTSkip("Run Tools/test-meridian.py with an isolated temporary profile.") }
        let directory = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        guard directory.deletingLastPathComponent().lastPathComponent.hasPrefix("FnSwitchBrowser-"),
            directory.path.hasPrefix(root.path + "/"), directory.lastPathComponent == "profile"
        else { return XCTFail("Invalid test profile") }
        let browser = try MeridianBrowser(profile: directory)
        guard browser.pid == pid else { return XCTFail("Unexpected browser process") }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        XCTAssertEqual(front, env["FNSWITCH_PREVIOUS_FRONT"].flatMap(Int32.init))
        func checkFocus() throws {
            XCTAssertEqual(front, NSWorkspace.shared.frontmostApplication?.processIdentifier)
            let windows = try XCTUnwrap(
                CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])
            for window in windows where window[kCGWindowOwnerPID as String] as? Int32 == pid {
                // Meridian's background harness keeps real windows at zero opacity for rendering.
                let alpha = try XCTUnwrap(window[kCGWindowAlpha as String] as? Double)
                XCTAssertEqual(alpha, 0, "The test profile must stay invisible")
            }
        }
        try checkFocus()
        var before = try browser.list()
        for _ in 0..<50 {
            if before.rows.filter({ $0.url.hasPrefix(base) && $0.loaded }).count == 2 { break }
            try await Task.sleep(for: .milliseconds(100))
            before = try browser.list()
        }
        let ours = before.rows.filter { $0.url.hasPrefix(base) && $0.loaded }
        guard ours.count == 2, let first = ours.first(where: \.active), let other = ours.first(where: { !$0.active })
        else { return XCTFail("Expected two local pages, one selected. Found \(ours.count) of \(before.rows.count).") }
        let scratch = try Scratch()
        let liveKeys = env["FNSWITCH_REGISTER_TEST"] == "1"
        let fakeKeys = TestShortcuts()
        let keys: ShortcutProvider = liveKeys ? HotKeys() : fakeKeys
        defer { keys.stop() }
        let switcher = LiveSwitch(profile: directory)
        var count = 0
        let model = Model(
            file: scratch.file, keys: keys, tabs: { try browser.list().choices },
            perform: { route in
                guard case .meridianTab(let id, let context) = route else { return XCTFail("Wrong route") }
                let resolved = try browser.resolve(id, restore: context)
                guard resolved == other.id else { return XCTFail("Wrong browser target") }
                let actual = try await switcher.select(id: id, restore: context)
                XCTAssertEqual(actual, pid)
                count += 1
            })
        let target = try XCTUnwrap(try model.tabs().first { $0.id == other.id }).target
        XCTAssertTrue(model.assign(target, to: .six))
        model.reload()
        XCTAssertTrue(model.conflicts.isEmpty)
        if liveKeys {
            try dispatchShortcut(.six, press: true)
            try dispatchShortcut(.six, press: false)
        } else {
            fakeKeys.press(.six)
        }
        for _ in 0..<70 {
            if count > 0 || model.error != nil { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(model.error)
        XCTAssertEqual(count, 1)
        func assertSelection(_ id: String) throws {
            let current = try browser.list().rows
            XCTAssertEqual(current.filter(\.active).map(\.id), [id])
            XCTAssertEqual(current.map(\.id).sorted(), before.rows.map(\.id).sorted())
            try checkFocus()
        }
        try assertSelection(other.id)
        try browser.activate(other.id)
        try assertSelection(other.id)
        try browser.activate(first.id)
        try assertSelection(first.id)
        XCTAssertThrowsError(try browser.activate("2147483647")) {
            XCTAssertEqual($0 as? Issue, .missingTab)
        }
        try assertSelection(first.id)

        XCTAssertEqual(before.spaces.count, 2)
        let initial = before.choices
        XCTAssertEqual(initial.count, 903)
        let pin = try XCTUnwrap(initial.first { $0.target.title == "Saved page 899" })
        let star = try XCTUnwrap(initial.first { $0.target.title == "Favorite" })
        func pickItem(_ item: Choice, path: String) async throws {
            let id = item.target.value
            XCTAssertTrue(id.hasPrefix("item:"))
            _ = try await switcher.select(id: id, restore: item.target.tab)
            for _ in 0..<40 {
                if try browser.list().rows.contains(where: { $0.active && $0.url == base + path }) { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            let after = try browser.list()
            XCTAssertEqual(after.rows.count, before.rows.count)
            XCTAssertEqual(after.rows.filter(\.active).map(\.url), [base + path])
            XCTAssertEqual(after.choices.first?.id, id)
            XCTAssertEqual(after.choices.count, initial.count)
            try checkFocus()
        }
        try await pickItem(pin, path: "/saved-899")
        try await pickItem(star, path: "/star")
        try await pickItem(pin, path: "/saved-899")
        try browser.activate(first.id)
        XCTAssertEqual(try browser.list().rows.filter(\.active).map(\.id), [first.id])
        try checkFocus()
    }
}

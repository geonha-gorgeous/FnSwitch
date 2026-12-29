import AppKit
import XCTest

@testable import FnSwitch

@MainActor
final class ChromeIntegrationTests: XCTestCase {
    /// No permission prompt, no foreground request. Only the separate --headless test process
    /// launched by Tools/test-chrome.py and containing exactly these fixture pages is eligible.
    func testExistingChromeTabWithShortcut() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let pid = env["FNSWITCH_CHROME_TEST_PID"].flatMap(Int32.init),
            let base = env["FNSWITCH_CHROME_TEST_BASE"], base.hasPrefix("http://127.0.0.1:"),
            let frontend = env["FNSWITCH_CHROME_TEST_FRONT"].flatMap(Int32.init)
        else { throw XCTSkip("Run Tools/test-chrome.py using the installed Chrome.") }
        let application = try XCTUnwrap(NSRunningApplication(processIdentifier: pid))
        guard application.bundleIdentifier == AppIdentity.chrome, application.activationPolicy == .prohibited,
            !application.isActive
        else { return XCTFail("Not a hidden Chrome instance") }
        func verifyHidden() throws {
            let windows = try XCTUnwrap(
                CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])
            XCTAssertFalse(
                windows.contains {
                    $0[kCGWindowOwnerPID as String] as? Int32 == pid
                        && ($0[kCGWindowAlpha as String] as? Double ?? 0) > 0
                })
            XCTAssertFalse(application.isActive)
            XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.processIdentifier, frontend)
        }
        try verifyHidden()
        let browser = try await Task.detached {
            guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .prohibited
            else { throw Issue.chromeStopped }
            return try ChromeBrowser(application: app, ask: false)
        }.value
        let read = { @Sendable in try browser.channel.list(run: browser.run) }
        var snapshot = try read()
        for _ in 0..<30 {
            if Set(snapshot.rows.map(\.url)) == Set([base + "first", base + "second"]) { break }
            try await Task.sleep(for: .milliseconds(100))
            snapshot = try read()
        }
        guard snapshot.rows.count == 2,
            Set(snapshot.rows.map(\.url)) == Set([base + "first", base + "second"]),
            let other = snapshot.rows.first(where: { !$0.selected }),
            let first = snapshot.rows.first(where: \.selected)
        else { return XCTFail("Two local fixture pages required") }
        let scratch = try Scratch()
        let fake = TestShortcuts()
        let register = env["FNSWITCH_REGISTER_TEST"] == "1"
        let keys: ShortcutProvider = register ? HotKeys() : fake
        defer { keys.stop() }
        let switcher = ChromeSwitch(connection: { browser })
        var count = 0
        let model = Model(
            file: scratch.file, keys: keys, chrome: { try read().choices },
            perform: { route in
                guard case .chromeTab(let id, let context) = route, id == other.id else {
                    return XCTFail("Incorrect Chrome route")
                }
                let target = try await switcher.select(id: id, restore: context, bringForward: false)
                XCTAssertEqual(target, pid)
                count += 1
            })
        let choice = try XCTUnwrap(try model.chrome().first(where: { $0.id == other.id }))
        XCTAssertTrue(model.assign(choice.target, to: .six))
        model.reload()
        XCTAssertTrue(model.conflicts.isEmpty)
        for times in 1...2 {
            if register {
                try dispatchShortcut(.six, press: true)
                try dispatchShortcut(.six, press: false)
            } else {
                fake.press(.six)
            }
            for _ in 0..<100 {
                if count == times || model.error != nil { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertNil(model.error)
            XCTAssertEqual(count, times)
            let selected = try read().rows
            XCTAssertEqual(selected.filter(\.selected).map(\.id), [other.id])
            XCTAssertEqual(selected.map(\.id).sorted(), snapshot.rows.map(\.id).sorted())
            try verifyHidden()
        }
        try browser.channel.switchTo(first.id, bringForward: false)
        XCTAssertEqual(try read().rows.filter(\.selected).map(\.id), [first.id])
        try verifyHidden()
    }
}

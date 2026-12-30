import AppKit
import SwiftUI
import XCTest

@testable import FnSwitch

@MainActor
private final class HiddenPanel: NSPanel {
    // Never request the physical keyboard focus of another process.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class InteractionTests: XCTestCase {
    /// Deliver local mouse events to the test process only. No system-wide input or desktop capture.
    func testSelectCancelReassignUnlinkAndReload() async throws {
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let scratch = try Scratch()
        let keys = TestShortcuts()
        let catalog = try Scratch()
        let records = """
            {"id":"\(exampleID)","thread_name":"업무 회의 정리","updated_at":"2026-12-16T08:45:32Z"}
            {"id":"\(UUID().uuidString)","thread_name":"앱 배포 준비","updated_at":"2026-12-15T17:10:23Z"}
            """
        try records.write(
            to: catalog.directory.appending(path: "session_index.jsonl"), atomically: true, encoding: .utf8)
        let connected = scratch.directory.appending(path: "connected")
        var opened = [Route]()
        let codex = scratch.directory.appending(path: "Codex.app")
        let model = Model(
            file: scratch.file, keys: keys, catalog: SessionCatalog(root: catalog.directory),
            applications: { PreviewData.apps },
            resolve: { try Route($0, appURL: { _ in codex }) },
            tabs: {
                guard FileManager.default.fileExists(atPath: connected.path) else { throw Issue.browserOffline }
                return DemoTabs.example.choices
            }, chrome: { DemoChrome.sample.choices }, desktops: { try PreviewData.desktops },
            perform: { opened.append($0) })
        let window = HiddenPanel(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 524),
            styleMask: [.titled, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.hidesOnDeactivate = false
        window.ignoresMouseEvents = true
        window.isExcludedFromWindowsMenu = true
        window.animationBehavior = .none
        defer { window.close() }
        let host = NSHostingView(rootView: MainView(model: model))
        host.sizingOptions = []
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -46000, y: -46000))
        host.layoutSubtreeIfNeeded()
        window.becomesKeyOnlyIfNeeded = false
        window.orderBack(nil)
        func waitForView() async throws {
            try await Task.sleep(for: .milliseconds(180))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(window.alphaValue, 0)
            XCTAssertEqual(front, NSWorkspace.shared.frontmostApplication?.processIdentifier)
            XCTAssertFalse(window.canBecomeKey)
        }
        func press(_ x: CGFloat, _ y: CGFloat, tracking: Bool = false) async throws {
            let p = NSPoint(x: x, y: host.bounds.height - y)
            if tracking {
                let up = try XCTUnwrap(
                    NSEvent.mouseEvent(
                        with: .leftMouseUp, location: p, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime + 0.02, windowNumber: window.windowNumber,
                        context: nil, eventNumber: 1, clickCount: 1, pressure: 0))
                NSApp.postEvent(up, atStart: true)
            }
            let types: [NSEvent.EventType] = tracking ? [.leftMouseDown] : [.leftMouseDown, .leftMouseUp]
            for type in types {
                let event = try XCTUnwrap(
                    NSEvent.mouseEvent(
                        with: type, location: p, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                XCTAssertTrue(event.window === window)
                NSApp.sendEvent(event)
                try await Task.sleep(for: .milliseconds(40))
            }
            try await waitForView()
        }
        try await waitForView()
        try await press(165, 300)
        XCTAssertEqual(model.editing, .four)
        try await press(570, 36)
        XCTAssertNil(model.editing)
        XCTAssertNil(model.settings[.four])
        try await press(165, 300)
        try await press(125, 193)
        let first = try XCTUnwrap(model.settings[.four])
        XCTAssertEqual(first.kind, .app)
        XCTAssertTrue(keys.active.contains(.four))
        XCTAssertEqual(try scratch.file.load()[.four], first)
        XCTAssertNil(model.editing)
        try await press(165, 300)
        func capture(_ name: String) throws {
            if let folder = ProcessInfo.processInfo.environment["FNSWITCH_PREVIEWS"],
                let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)
            {
                try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
                host.cacheDisplay(in: host.bounds, to: rep)
                try rep.representation(using: .png, properties: [:])?.write(
                    to: URL(fileURLWithPath: folder).appending(path: "\(name).png"))
            }
        }
        try capture("edit")
        try await press(59, 480)
        XCTAssertNil(model.editing)
        XCTAssertNil(try scratch.file.load()[.four])
        XCTAssertTrue(keys.active.isEmpty)
        try await press(165, 300)
        try await press(120, 80, tracking: true)
        try capture("session-picker")
        try await press(121, 216)
        XCTAssertNil(model.editing)
        XCTAssertEqual(model.settings[.four]?.kind, .session)
        XCTAssertEqual(try scratch.file.load()[.four]?.value, exampleID)
        let saved = try XCTUnwrap(model.settings[.four])
        keys.press(.four)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(opened, [.session(try XCTUnwrap(URL(string: "codex://threads/\(exampleID)")), codex)])
        try await press(165, 300)
        XCTAssertEqual(model.editing, .four)
        try await press(216, 80, tracking: true)
        try capture("meridian-offline")
        XCTAssertEqual(try scratch.file.load()[.four], saved)
        try Data().write(to: connected)
        try await press(576, 133)
        try capture("meridian-picker")
        try await press(119, 195)
        XCTAssertNil(model.editing)
        let selectedTab = try XCTUnwrap(try scratch.file.load()[.four])
        XCTAssertEqual(selectedTab.kind, .meridianTab)
        XCTAssertEqual(selectedTab.value, "24")
        keys.press(.four)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(opened.last, try Route(selectedTab))
        try await press(165, 300)
        try await press(317, 80, tracking: true)
        try capture("chrome-picker")
        try await press(130, 193)
        XCTAssertNil(model.editing)
        let chosen = try XCTUnwrap(try scratch.file.load()[.four])
        XCTAssertEqual(chosen.kind, .chromeTab)
        XCTAssertEqual(chosen.value, "42")
        keys.press(.four)
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(opened.last, try Route(chosen))
        try await press(165, 300)
        try await press(406, 80, tracking: true)
        try capture("files")
        try await press(485, 80, tracking: true)
        try capture("links")
        let escape = try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53
            ))
        XCTAssertTrue(escape.window === window)
        XCTAssertTrue(window.performKeyEquivalent(with: escape))
        try await waitForView()
        XCTAssertNil(model.editing)
        XCTAssertEqual(try scratch.file.load()[.four], chosen)
        try await press(576, 34)
        XCTAssertFalse(try scratch.file.load().enabled)
        XCTAssertTrue(keys.active.isEmpty)
        try await press(576, 34)
        XCTAssertTrue(try scratch.file.load().enabled)
        XCTAssertEqual(keys.active, [.four])

        // Assign a numbered desktop without touching macOS. Reopen, replace, then clear it.
        try await press(165, 358)
        XCTAssertEqual(model.editing, .five)
        try await press(557, 80, tracking: true)
        try capture("desktop-picker")
        try await press(120, 242)
        XCTAssertNil(model.editing)
        model.reload()
        XCTAssertEqual(model.settings[.five], .desktop(2))
        keys.press(.five)
        try await waitForView()
        XCTAssertEqual(opened.last, .desktop(2))
        try await press(165, 358)
        try await press(120, 189)
        XCTAssertEqual(try scratch.file.load()[.five], .desktop(1))
        try await press(165, 358)
        try await press(59, 480)
        XCTAssertNil(try scratch.file.load()[.five])
        XCTAssertEqual(try scratch.file.load()[.four], chosen)
        XCTAssertEqual(keys.active, [.four])
        XCTAssertEqual(front, NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }
}

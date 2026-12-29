import AppKit
import Carbon.HIToolbox
import XCTest

@testable import FnSwitch

/// Exercise the real dispatcher with process-local Carbon events. Never inject keys into the OS.
@MainActor
func dispatchShortcut(_ slot: Slot, press: Bool, signature: OSType = HotKeys.signature) throws {
    var event: EventRef?
    let kind = UInt32(press ? kEventHotKeyPressed : kEventHotKeyReleased)
    let result = CreateEvent(
        nil, OSType(kEventClassKeyboard), kind, GetCurrentEventTime(),
        EventAttributes(kEventAttributeNone), &event)
    XCTAssertEqual(result, noErr)
    let payload = try XCTUnwrap(event)
    defer { ReleaseEvent(payload) }
    var id = EventHotKeyID(signature: signature, id: UInt32(slot.rawValue))
    XCTAssertEqual(
        SetEventParameter(
            payload, EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id), noErr)
    _ = SendEventToEventTarget(payload, GetEventDispatcherTarget())
}

@MainActor
final class HotKeyTests: XCTestCase {
    func testHardwareMapping() async throws {
        XCTAssertEqual(Slot.allCases.map(\.keyCode), [18, 19, 20, 21, 23, 22])
        XCTAssertEqual(HotKeys.modifier, UInt32(1 << 17))
    }

    func testLocalDispatcher() async throws {
        guard ProcessInfo.processInfo.environment["FNSWITCH_REGISTER_TEST"] == "1" else {
            throw XCTSkip("Run with FNSWITCH_REGISTER_TEST=1 while FnSwitch is closed.")
        }
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let previous = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let hotkeys = HotKeys()
        defer { hotkeys.stop() }
        var pressed = [Slot]()
        hotkeys.onPress = { pressed.append($0) }
        XCTAssertTrue(hotkeys.update(Set(Slot.allCases)).isEmpty)
        for slot in Slot.allCases {
            try dispatchShortcut(slot, press: true)
            try dispatchShortcut(slot, press: true)
            try dispatchShortcut(slot, press: false)
        }
        XCTAssertEqual(pressed, Slot.allCases)
        try dispatchShortcut(.one, press: true, signature: 2)
        XCTAssertEqual(pressed.count, 6)
        XCTAssertTrue(hotkeys.update([.one]).isEmpty)
        try dispatchShortcut(.two, press: true)
        try dispatchShortcut(.one, press: true)
        XCTAssertEqual(pressed, Slot.allCases + [.one])
        hotkeys.stop()
        try dispatchShortcut(.one, press: true)
        XCTAssertEqual(pressed.count, 7)
        XCTAssertEqual(previous, NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }

    func testModelAndRoutes() async throws {
        let scratch = try Scratch()
        let keys = TestShortcuts()
        var launched = [Route]()
        let model = Model(file: scratch.file, keys: keys, perform: { launched.append($0) })
        let local = try Destination.local(scratch.directory)
        let session = try Destination.session(exampleID, title: "세션 원본")
        XCTAssertTrue(model.assign(session, to: .one))
        XCTAssertTrue(model.assign(local, to: .three))
        model.edit(.one)
        model.edit(nil)
        XCTAssertEqual(model.settings[.one], session)
        model.swap(.one, with: .three)
        model.swap(.three, with: .five)
        XCTAssertEqual(keys.active, [.one, .five])
        keys.press(.one)
        keys.press(.two)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(launched, [.open(URL(fileURLWithPath: scratch.directory.path, isDirectory: true))])
        model.setEnabled(false)
        keys.press(.one)
        XCTAssertTrue(keys.active.isEmpty)
        XCTAssertEqual(launched.count, 1)
        keys.conflict = [.five: OSStatus(eventHotKeyExistsErr)]
        model.setEnabled(true)
        XCTAssertEqual(keys.active, [.one])
        XCTAssertNotNil(model.conflict(.five))
        keys.conflict = [:]
        model.register()
        XCTAssertEqual(keys.active, [.one, .five])
        XCTAssertTrue(model.assign(nil, to: .one))
        model.stop()
        let next = Model(file: scratch.file, keys: keys)
        XCTAssertEqual(next.settings[.five], session)
        XCTAssertEqual(keys.active, [.five])
        let row = SessionRow(destination: try .session(exampleID, title: "변경된 이름"), updated: .now, pinned: false)
        next.useNames(SessionList(rows: [row], usesFallback: false))
        XCTAssertEqual(next.label(session), "변경된 이름")
        XCTAssertEqual(next.label(session.named("바로 가기")), "바로 가기")
        XCTAssertEqual(row.id, session.value)
    }

    func testFailedSavesAndUnreadableFile() async throws {
        let scratch = try Scratch()
        let keys = TestShortcuts()
        let model = Model(file: scratch.file, keys: keys)
        let session = try Destination.session(exampleID)
        model.assign(session, to: .one)
        let folder = scratch.file.url.deletingLastPathComponent()
        let saved = scratch.directory.appending(path: "saved")
        try FileManager.default.moveItem(at: folder, to: saved)
        try Data().write(to: folder)
        model.edit(.two)
        XCTAssertFalse(model.assign(session, to: .two))
        XCTAssertEqual(model.editing, .two)
        XCTAssertEqual(keys.active, [.one])
        XCTAssertEqual(model.settings[.one], session)
        XCTAssertEqual(model.error, Issue.write.message)
        try FileManager.default.removeItem(at: folder)
        try FileManager.default.moveItem(at: saved, to: folder)
        let data = try Data(contentsOf: scratch.file.url)
        try Data("invalid".utf8).write(to: scratch.file.url)
        let replacement = Model(file: scratch.file, keys: keys)
        XCTAssertTrue(replacement.readFailed)
        XCTAssertFalse(replacement.assign(session, to: .two))
        XCTAssertEqual(try Data(contentsOf: scratch.file.url), Data("invalid".utf8))
        try data.write(to: scratch.file.url)
        replacement.reload()
        XCTAssertFalse(replacement.readFailed)
        XCTAssertEqual(replacement.settings[.one], session)
    }
}

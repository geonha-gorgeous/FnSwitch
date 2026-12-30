import XCTest

@testable import FnSwitch

private func display(_ name: String, _ active: UInt64, _ ids: [(UInt64, Int)]) -> [String: Any] {
    [
        "Display Identifier": name,
        "Current Space": ["ManagedSpaceID": active],
        "Spaces": ids.map { ["ManagedSpaceID": $0.0, "type": $0.1] as [String: Any] },
    ]
}

final class DesktopTests: XCTestCase {
    func testNumberingSkipsFullScreenAndRespectsDisplayOrder() throws {
        let list = try DesktopList(
            displays: [
                display("left", 51, [(51, 0), (73, 4), (11, 0)]),
                display("right", 77, [(77, 4), (28, 0), (89, 2)]),
            ])
        XCTAssertEqual(list.items.map(\.number), [1, 2, 3])
        XCTAssertEqual(list.items.map(\.id), [51, 11, 28])
        XCTAssertEqual(list.items.map(\.isCurrent), [true, false, false])
        XCTAssertEqual(list.items.last?.activeID, 77)
        XCTAssertEqual(list.items.last?.display, "right")
        XCTAssertTrue(list.choices[0].note.contains(L10n.text("desktop.current")))
        XCTAssertEqual(list.choices[2].note, L10n.format("desktop.display", "2"))
        XCTAssertEqual(Choice.matches(list.choices, search: "3", category: .desktops).map(\.target), [.desktop(3)])
        XCTAssertEqual(Choice.matches(list.choices, search: "2", category: .desktops).map(\.target), [.desktop(2)])
    }

    func testIncompleteSnapshotNeverRenumbersTheOtherDesktops() throws {
        let valid = display("main", 9, [(9, 0)])
        var partial = valid
        partial["Spaces"] = [["ManagedSpaceID": 9], ["ManagedSpaceID": 7, "type": 0]]
        for sample in [
            [valid, [:]], [partial], [valid, valid], [valid, display("second", 9, [(9, 0)])],
            [display("", 9, [(9, 0)])], [display("main", 8, [(9, 0)])], [display("main", 0, [(0, 0)])],
        ] {
            XCTAssertThrowsError(try DesktopList(displays: sample)) {
                XCTAssertEqual($0 as? Issue, .desktopUnavailable)
            }
        }
    }

    func testStoreNumberAndLocalizeAfterLanguageChange() throws {
        let scratch = try Scratch()
        let target = Destination(kind: .desktop, title: "previous language", value: "2")
        let expected = L10n.language == "ko" ? "데스크탑 2" : "Desktop 2"
        XCTAssertEqual(target.label, expected)
        XCTAssertEqual(target.named(expected).alias, nil)
        XCTAssertEqual(Category(target), .desktops)
        XCTAssertEqual(Category(target).title, L10n.language == "ko" ? "데스크탑" : "Desktops")
        var config = Settings()
        config[.one] = try .session(exampleID)
        config[.five] = target.named("Work")
        config[.six] = .desktop(1)
        try scratch.file.save(config)
        let loaded = try scratch.file.load()
        XCTAssertEqual(loaded, config)
        let work = try XCTUnwrap(loaded[.five])
        XCTAssertEqual(work.label, "Work")
        XCTAssertEqual(work.detail, expected)
        XCTAssertEqual(work.named("").label, expected)
        XCTAssertEqual(try Route(work), .desktop(2))
        XCTAssertEqual(loaded.activeSlots, [.one, .five, .six])
        for value in ["", "-1", "0", "02", "2.0", "2 ", "+1", "2\u{0}", "18446744073709551616"] {
            let bad = Destination(kind: .desktop, title: expected, value: value)
            XCTAssertFalse(bad.isValid)
            XCTAssertThrowsError(try Route(bad))
        }
    }

    @MainActor
    func testOpenRereadsTheOrderAndOnlyChangesTheTargetDisplay() async throws {
        var screens = [display("A", 1, [(1, 0)]), display("B", 2, [(2, 0), (3, 0)])]
        var calls = [UInt64]()
        let switcher = DesktopSwitcher(
            read: { try DesktopList(displays: screens) },
            change: { name, source, target in
                XCTAssertEqual(name, "B")
                XCTAssertEqual(source, 2)
                calls.append(target)
                screens[1]["Current Space"] = ["ManagedSpaceID": target]
                return true
            })
        try await switcher.open(1)
        try await switcher.open(2)
        XCTAssertTrue(calls.isEmpty)
        screens[1] = display("B", 2, [(3, 0), (2, 0)])
        try await switcher.open(2)
        XCTAssertEqual(calls, [3])
        screens.removeLast()
        do {
            try await switcher.open(2)
            XCTFail("A removed desktop must not fall back to another number.")
        } catch {
            XCTAssertEqual(error as? Issue, .desktopMissing)
        }
        XCTAssertEqual(calls, [3])
    }

    @MainActor
    func testRapidReturnWaitsForThePreviousSwitch() async throws {
        var active: UInt64 = 7
        var requested: UInt64?
        var sequence = [UInt64]()
        let switcher = DesktopSwitcher(
            read: {
                let snapshot = try DesktopList(displays: [display("A", active, [(7, 0), (8, 0)])])
                if let requested { active = requested }
                return snapshot
            },
            change: { _, source, next in
                XCTAssertEqual(source, active)
                requested = next
                sequence.append(next)
                return true
            })
        let first = Task { try await switcher.open(2) }
        try await waitUntil { !sequence.isEmpty }
        try await switcher.open(1)
        try await first.value
        XCTAssertEqual(sequence, [8, 7])
        XCTAssertEqual(active, 7)
    }

    @MainActor
    private func waitUntil(_ ready: () -> Bool) async throws {
        for _ in 0..<100 {
            if ready() { return }
            try await Task.sleep(for: .milliseconds(2))
        }
        XCTFail("Timed out waiting for a local shortcut.")
    }

    @MainActor
    func testNewAppSelectionSupersedesQueuedDesktop() async throws {
        let scratch = try Scratch()
        let keys = TestShortcuts()
        var active: UInt64 = 10
        var requested = [UInt64]()
        var launchedApp = false
        var started = 0
        var finished = 0
        let switcher = DesktopSwitcher(
            read: { try DesktopList(displays: [display("A", active, [(10, 0), (20, 0)])]) },
            change: { _, _, next in
                requested.append(next)
                if next == 10 { active = next }
                return true
            })
        let url = scratch.directory.appending(path: "Sample.app")
        let model = Model(
            file: scratch.file, keys: keys,
            resolve: { $0.kind == .app ? .application(url, nil) : try Route($0) },
            perform: { route in
                if case .desktop(let number) = route {
                    started += 1
                    defer { finished += 1 }
                    try await switcher.open(number)
                } else {
                    launchedApp = true
                }
            })
        XCTAssertTrue(model.assign(.desktop(2), to: .five))
        XCTAssertTrue(model.assign(.desktop(1), to: .six))
        XCTAssertTrue(model.assign(.init(kind: .app, title: "Sample", value: url.path), to: .three))
        keys.press(.five)
        try await waitUntil { requested == [20] }
        keys.press(.six)
        try await waitUntil { started == 2 }
        keys.press(.three)
        try await waitUntil { launchedApp }
        active = 20
        try await waitUntil { finished == 2 }
        XCTAssertEqual(requested, [20])
        XCTAssertNil(model.error)
    }

    @MainActor
    func testFailedOrUnconfirmedSwitchDoesNotReportSuccess() async throws {
        for accepted in [false, true] {
            let switcher = DesktopSwitcher(
                read: { try DesktopList(displays: [display("A", 1, [(1, 0), (4, 0)])]) },
                change: { _, _, _ in accepted })
            do {
                try await switcher.open(2)
                XCTFail("No change was observed.")
            } catch {
                XCTAssertEqual(error as? Issue, .desktopFailed)
            }
        }
    }
}

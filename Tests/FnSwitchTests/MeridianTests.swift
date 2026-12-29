import Foundation
import XCTest

@testable import FnSwitch

enum DemoTabs {
    static let folderID = "item:\(exampleID)"
    static let starID = "item:00000000-0000-4000-8000-000000000123"

    static func tab(
        _ id: String, title: String = "제품 회의", url: String = "https://docs.example.com/meetings?secret=hidden",
        space: String? = "a", zone: String = "today", folder: String? = nil, active: Bool = false
    ) -> MeridianTabs.Tab {
        .init(
            id: id, title: title, url: url, zone: zone, spaceID: space, folder: folder,
            loaded: !id.hasPrefix("item:"), active: active)
    }

    static let example = MeridianTabs(
        run: "run1",
        spaces: [.init(id: "a", name: "업무", active: true), .init(id: "b", name: "개인", active: false)],
        rows: [
            tab(starID, title: "읽기 목록", url: "https://read.example.com", space: nil, zone: "favorite"),
            tab("19", title: "프로젝트 일정", url: "https://calendar.example.com", zone: "pinned", folder: "제품"),
            tab("24", title: "주간 회의록", active: true),
            tab("48", title: "디자인 검토", url: "https://design.example.com/review"),
            tab("58", title: "여행 계획", url: "https://map.example.com/plans", space: "b"),
            tab("77", title: "브라우저 설정", url: "chrome://settings"),
        ],
        sidebar: [
            .init(id: "19", title: "프로젝트 일정", zone: "open"),
            .init(id: starID, title: "읽기 목록", zone: "pinned"),
            .init(id: folderID, title: "프로젝트 일정", zone: "pinned"),
            .init(id: nil, title: "닫은 탭", zone: "archive"),
        ])
}

final class MeridianTests: XCTestCase {
    func testSearchActiveSavedAndRestrictedRows() throws {
        let choices = DemoTabs.example.choices
        XCTAssertEqual(choices.map(\.id), ["24", DemoTabs.folderID, "48", "58", DemoTabs.starID])
        let current = L10n.language == "ko" ? "현재 탭" : "Current tab"
        XCTAssertEqual(choices.first?.note, "\(current) · 업무 · docs.example.com")
        XCTAssertEqual(Choice.matches(choices, search: "개인 map", category: .tabs).map(\.id), ["58"])
        XCTAssertEqual(Choice.matches(choices, search: "제품 일정", category: .tabs).map(\.id), [DemoTabs.folderID])
        XCTAssertEqual(Choice.matches(choices, search: "meetings", category: .tabs).map(\.id), ["24"])
        XCTAssertTrue(Choice.matches(choices, search: "hidden", category: .tabs).isEmpty)
        XCTAssertEqual(Choice.matches(choices, search: "", category: .tabs, scope: .opened).count, 4)
        XCTAssertEqual(
            Choice.matches(choices, search: "", category: .tabs, scope: .pinned).map(\.id), [DemoTabs.folderID])
        XCTAssertEqual(
            Choice.matches(choices, search: "", category: .tabs, scope: .favorites).map(\.id), [DemoTabs.starID])
        XCTAssertEqual(Category(choices[0].target), .tabs)
        XCTAssertTrue(choices[1].pinned)
        XCTAssertNil(choices[1].target.tab)
        XCTAssertEqual(try Route(choices[1].target), .meridianTab(DemoTabs.folderID, nil))
    }

    func testDestinationStorageAndLegacyCompatibility() throws {
        let scratch = try Scratch()
        let file = scratch.file
        let legacy = """
            {"version":1,"enabled":true,"bindings":[null,{"kind":"app","title":"Meridian","value":"/Applications/Meridian.app","bundleID":"dev.meridian.browser"},null,null,null,null]}
            """
        try FileManager.default.createDirectory(
            at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(legacy.utf8).write(to: file.url)
        var settings = try file.load()
        let existing = settings[.two]
        let choices = DemoTabs.example.choices
        settings[.four] = choices[0].target.named("회의")
        settings[.five] = choices[1].target
        settings.swap(.five, with: .six)
        try file.save(settings)
        XCTAssertEqual(try file.load(), settings)
        XCTAssertEqual(settings[.two], existing)
        XCTAssertEqual(settings[.four]?.label, "회의")
        let text = try String(contentsOf: file.url, encoding: .utf8)
        for fragment in ["hidden", "https:", "docs.example.com", "/meetings", "닫은 탭", "token"] {
            XCTAssertFalse(text.contains(fragment))
        }
        for id in ["0", "019", "-1", "1\n", "item:", "item:bad", "https://example.com"] {
            XCTAssertThrowsError(try Route(.init(kind: .meridianTab, title: "bad", value: id)))
        }
    }

    func testRestoringAHandleRequiresUniqueExactAddressAndSpace() throws {
        let first = try XCTUnwrap(DemoTabs.example.choices[0].target.tab)
        let renamed = DemoTabs.tab("78", title: "새 이름")
        XCTAssertEqual(try first.recover(in: [renamed, DemoTabs.tab("24", space: "b")]), "78")
        XCTAssertThrowsError(try first.recover(in: [renamed, DemoTabs.tab("79")])) {
            XCTAssertEqual($0 as? Issue, .ambiguousTab)
        }
        XCTAssertThrowsError(try first.recover(in: [DemoTabs.tab("24", url: "https://docs.example.com/new")])) {
            XCTAssertEqual($0 as? Issue, .missingTab)
        }
        let same = MeridianTabs(run: "a", spaces: [], rows: [DemoTabs.tab("1"), DemoTabs.tab("2")], sidebar: [])
        XCTAssertNotEqual(same.choices[0].note, same.choices[1].note)
        XCTAssertNil(same.choices[0].target.tab?.addressHash)
        XCTAssertThrowsError(try XCTUnwrap(same.choices[0].target.tab).recover(in: [renamed]))
    }

    func testStaleSidebarNeverPairsByIndexAlone() throws {
        let sample = DemoTabs.example
        let changed = MeridianTabs(run: "a", spaces: [], rows: sample.rows, sidebar: sample.sidebar.reversed())
        let pinned = try XCTUnwrap(changed.choices.first(where: { $0.target.title == "프로젝트 일정" }))
        XCTAssertEqual(pinned.id, "19")
        XCTAssertNotNil(pinned.target.tab)
        XCTAssertFalse(changed.choices.contains { $0.id == DemoTabs.folderID })
    }

    func testOfflineAndPrivateEndpointHandling() throws {
        let root = try Scratch()
        XCTAssertThrowsError(try MeridianBrowser(profile: root.directory)) {
            XCTAssertEqual($0 as? Issue, .browserOffline)
        }
        let endpoint = root.directory.appending(path: "Meridian Agent.json")
        try Data("{}".utf8).write(to: endpoint)
        XCTAssertThrowsError(try MeridianBrowser(profile: root.directory))
        let other = try Scratch()
        try FileManager.default.createSymbolicLink(
            at: other.directory.appending(path: "Meridian Agent.json"), withDestinationURL: endpoint)
        XCTAssertThrowsError(try MeridianBrowser(profile: other.directory))
    }
}

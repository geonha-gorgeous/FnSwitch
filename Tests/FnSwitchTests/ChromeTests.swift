import AppKit
import XCTest

@testable import FnSwitch

enum DemoChrome {
    static let work = ChromeTabs.Window(id: "11", position: 1, name: "업무")
    static let home = ChromeTabs.Window(id: "13", position: 2, name: "개인")
    static func tab(
        _ id: String, _ title: String, _ url: String, _ window: ChromeTabs.Window, _ index: Int,
        selected: Bool = false
    ) -> ChromeTabs.Tab {
        .init(id: id, title: title, url: url, window: window, index: index, selected: selected)
    }
    static let board = "https://docs.example.com/plan?secret=fixture#review"
    static let sample = ChromeTabs(
        run: "browser1",
        rows: [
            tab("42", "프로젝트 일정", board, work, 2, selected: true),
            tab("24", "팀 회의록", "https://notes.example.com/team", work, 1),
            tab("60", "디자인 검토", "https://design.example.com/components", work, 3),
            tab("81", "여행 준비", "https://map.example.com/travel", home, 1, selected: true),
            tab("97", "읽기 목록", "https://reading.example.com/list", home, 2),
        ])
}

final class ChromeTests: XCTestCase {
    func testWindowFilterAndSearch() throws {
        let choices = DemoChrome.sample.choices
        XCTAssertEqual(choices.map(\.id), ["42", "24", "60", "81", "97"])
        XCTAssertEqual(Category(choices.first?.target), .chrome)
        XCTAssertEqual(Choice.matches(choices, search: "업무 일정", category: .chrome).map(\.id), ["42"])
        XCTAssertEqual(Choice.matches(choices, search: "plan", category: .chrome).map(\.id), ["42"])
        XCTAssertTrue(Choice.matches(choices, search: "fixture", category: .chrome).isEmpty)
        XCTAssertEqual(Choice.matches(choices, search: "", category: .chrome, windowID: "13").map(\.id), ["81", "97"])
        XCTAssertTrue(Choice.matches(choices, search: "일정", category: .chrome, windowID: "13").isEmpty)
        XCTAssertTrue(choices[0].note.contains(L10n.language == "ko" ? "탭 2" : "Tab 2"))
        XCTAssertTrue(choices[0].note.contains(L10n.language == "ko" ? "현재 탭" : "Current tab"))
    }

    func testStorageDistinctBrowserRoutesAndNoURL() throws {
        let scratch = try Scratch()
        var settings = Settings()
        let chrome = DemoChrome.sample.choices[1].target
        settings[.one] = DemoTabs.example.choices[0].target
        settings[.two] = chrome
        XCTAssertEqual(settings[.one]?.value, chrome.value)
        XCTAssertNotEqual(try Route(chrome), try Route(XCTUnwrap(settings[.one])))
        settings[.four] = DemoChrome.sample.choices[0].target.named("내 일정")
        try scratch.file.save(settings)
        XCTAssertEqual(try scratch.file.load(), settings)
        let json = try String(contentsOf: scratch.file.url, encoding: .utf8)
        for part in ["https://", "secret", "example.com", "/plan", "여행 준비"] { XCTAssertFalse(json.contains(part)) }
        XCTAssertEqual(try Route(chrome), .chromeTab("24", try XCTUnwrap(chrome.tab)))
        XCTAssertFalse(Destination(kind: .chromeTab, title: "탭", value: "12").isValid)
        var bad = chrome
        bad.tab = .init(run: "r", space: "not-chrome", addressHash: nil)
        XCTAssertFalse(bad.isValid)
        bad.tab = .init(run: "r", space: nil, addressHash: "bad")
        XCTAssertFalse(bad.isValid)
    }

    func testRestorationAndAmbiguousAddress() throws {
        let initial = try XCTUnwrap(DemoChrome.sample.choices[0].target.tab)
        let other = DemoChrome.tab("61", "제목 변경", DemoChrome.board, DemoChrome.home, 3)
        let duplicate = ChromeTabs(run: "other", rows: [DemoChrome.sample.rows[0], other])
        XCTAssertNil(duplicate.choices[0].target.tab?.addressHash)
        XCTAssertThrowsError(try duplicate.recover(initial)) { XCTAssertEqual($0 as? Issue, .ambiguousTab) }
        let replaced = ChromeTabs(run: "other", rows: [other])
        XCTAssertEqual(try replaced.recover(initial), "61")
        XCTAssertThrowsError(try ChromeTabs(run: "other", rows: []).recover(initial)) {
            XCTAssertEqual($0 as? Issue, .chromeMissingTab)
        }
        XCTAssertThrowsError(try replaced.recover(XCTUnwrap(duplicate.choices.first?.target.tab))) {
            XCTAssertEqual($0 as? Issue, .ambiguousTab)
        }
    }

    func testPermissionResponsesAndUserFacingErrors() {
        XCTAssertEqual(ChromeEvents.issue(-1743), .chromeDenied)
        XCTAssertEqual(ChromeEvents.issue(-1744), .chromeNeedsPermission)
        XCTAssertEqual(ChromeEvents.issue(-1712), .chromeTimeout)
        XCTAssertEqual(ChromeEvents.issue(-600), .chromeStopped)
        XCTAssertEqual(ChromeEvents.issue(-1728), .chromeMissingTab)
    }
}

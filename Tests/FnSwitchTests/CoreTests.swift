import Foundation
import XCTest

@testable import FnSwitch

final class CoreTests: XCTestCase {
    func testSessionTargetsHaveNoOtherAction() throws {
        for id in [exampleID, exampleID.uppercased(), " codex://threads/\(exampleID)/ "] {
            let target = try Destination.session(id, title: "새 이름")
            XCTAssertEqual(target.value, exampleID)
            XCTAssertTrue(target.isValid)
        }
        for bad in [
            "", "new", "codex://threads/new", "codex://threads/wake/\(exampleID)",
            "codex://threads/\(exampleID)?prompt=run", "codex://threads/\(exampleID)#x",
            "codex://new?prompt=run", "codex://threads/\(exampleID)/send", "codex://threads/\(exampleID)//",
        ] {
            XCTAssertThrowsError(try Destination.session(bad))
            if bad.hasPrefix("codex:") { XCTAssertThrowsError(try Destination.link(bad)) }
        }
        XCTAssertEqual(try Destination.link("codex://threads/\(exampleID)").kind, .session)
    }

    func testLinksAndNames() throws {
        let web = try Destination.link("https://example.com/세션?q=검색")
        XCTAssertEqual(web.title, "example.com")
        XCTAssertEqual(web.kind, .link)
        XCTAssertNotNil(URL(string: web.value))
        XCTAssertEqual(web.named("내 링크").named("  "), web)
        XCTAssertEqual(try Destination.link("myapp://document/123").kind, .link)
        for bad in [
            "", "example.com", "http:", "file:///tmp/test", "data:text/html,hello",
            "javascript:alert(1)", "https://user:pass@example.com", "https://a.com\nb",
        ] {
            XCTAssertThrowsError(try Destination.link(bad))
        }
    }

    func testStorageRoundTripAndSafety() throws {
        let scratch = try Scratch()
        let file = scratch.file
        XCTAssertEqual(try file.load(), Settings())
        var settings = Settings()
        settings[.one] = try .session(exampleID, title: "원래 이름")
        settings[.six] = try .link("https://example.org").named("웹")
        settings.swap(.one, with: .three)
        XCTAssertEqual(settings.activeSlots, [.three, .six])
        try file.save(settings, initial: true)
        XCTAssertThrowsError(try file.save(Settings(), initial: true))
        XCTAssertEqual(try file.load(), settings)
        settings.enabled = false
        XCTAssertTrue(settings.activeSlots.isEmpty)
        try file.save(settings)
        XCTAssertEqual(try file.load(), settings)
        let attrs = try FileManager.default.attributesOfItem(atPath: file.url.path)
        XCTAssertEqual(attrs[.posixPermissions] as? Int, 0o600)
        for data in [
            "{", #"{"version":1,"enabled":true,"bindings":[]}"#,
            #"{"version":2,"enabled":true,"bindings":[null,null,null,null,null,null]}"#,
        ] {
            try data.write(to: file.url, atomically: true, encoding: .utf8)
            XCTAssertThrowsError(try file.load())
            XCTAssertEqual(try String(contentsOf: file.url, encoding: .utf8), data)
        }
    }

    func testMovedResourcesReportFailureWithoutChangingTheSelection() throws {
        let scratch = try Scratch()
        let folder = try Destination.local(scratch.directory)
        XCTAssertEqual(folder.kind, .folder)
        let path = scratch.directory.appending(path: "자료.txt")
        try "hello".write(to: path, atomically: true, encoding: .utf8)
        let file = try Destination.local(path)
        XCTAssertEqual(file.kind, .file)
        XCTAssertEqual(try Route(file), .open(path))
        try FileManager.default.removeItem(at: path)
        XCTAssertThrowsError(try Route(file))
        XCTAssertThrowsError(try Destination.local(path))
    }

    func testFilterByWordsOrExactConversationURL() throws {
        let first = try Destination.session(exampleID, title: "일정 공유 · 실험")
        let second = try Destination.session(UUID().uuidString, title: "공유")
        let choices = [Choice(target: first, note: ""), Choice(target: second, note: "")]
        XCTAssertEqual(Choice.matches(choices, search: "공유 일정", category: .sessions).map(\.id), [first.value])
        XCTAssertEqual(
            Choice.matches(choices, search: "codex://threads/\(exampleID)", category: .sessions).first?.target, first)
        XCTAssertEqual(Choice.matches([], search: exampleID, category: .sessions).first?.id, first.value)
        XCTAssertTrue(Choice.matches(choices, search: "없는 세션", category: .sessions).isEmpty)
    }
}

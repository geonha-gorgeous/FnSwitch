import AppKit
import SQLite3
import XCTest

@testable import FnSwitch

final class CatalogTests: XCTestCase {
    func testReadOnlyCatalogOmitsBackgroundThreadsAndPrompts() throws {
        let scratch = try Scratch()
        let url = scratch.directory.appending(path: "state_10.sqlite")
        try Data().write(to: scratch.directory.appending(path: "state_9.sqlite"))
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        let sql = """
            PRAGMA journal_mode=WAL;
            CREATE TABLE threads(id TEXT, name TEXT, title TEXT, updated_at INTEGER, archived INTEGER, is_pinned INTEGER,
                                 agent_path TEXT, attached_thread_parent_id TEXT, thread_source TEXT, source TEXT);
            INSERT INTO threads VALUES ('\(exampleID)','설정','never show',11,0,0,NULL,NULL,'user','vscode'),
            ('\(UUID().uuidString)',NULL,'never show',10,0,1,NULL,NULL,'user','vscode'),
            ('\(UUID().uuidString)','보관함','',22,1,0,NULL,NULL,'user','cli'),
            ('\(UUID().uuidString)','하위 작업','',23,0,0,'/root/a',NULL,'subagent','vscode'),
            ('\(UUID().uuidString)','자동 검사','',24,0,0,NULL,NULL,'guardian_review','vscode'),
            ('\(UUID().uuidString)','연결된 작업','',25,0,0,NULL,'parent','user','vscode'),
            ('\(UUID().uuidString)',NULL,'',26,0,0,NULL,NULL,'user','exec'),
            ('broken','잘못된 항목','',27,0,0,NULL,NULL,'user','vscode');
            """
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
        let before = sqlite3_total_changes(db)
        let list = try SessionCatalog(root: scratch.directory).load()
        XCTAssertFalse(list.usesFallback)
        XCTAssertEqual(list.rows.count, 2)
        XCTAssertTrue(try XCTUnwrap(list.rows.first).pinned)
        XCTAssertEqual(list.rows.last?.destination.title, "설정")
        XCTAssertFalse(list.rows.contains { $0.destination.title.contains("never show") })
        XCTAssertEqual(sqlite3_total_changes(db), before)
    }

    func testFallbackReadsLastNameAndSkipsPartialWrites() throws {
        let scratch = try Scratch()
        let catalog = SessionCatalog(root: scratch.directory)
        XCTAssertThrowsError(try catalog.load())
        let raw = """
            {"id":"\(exampleID)","thread_name":"이전","updated_at":"2025-08-08T08:08:08Z"}
            {"id":"\(exampleID)","thread_name":"이후","updated_at":"2025-08-09T08:08:08Z"}
            {"id":"partial
            """
        try raw.write(to: scratch.directory.appending(path: "session_index.jsonl"), atomically: true, encoding: .utf8)
        let list = try catalog.load()
        XCTAssertTrue(list.usesFallback)
        XCTAssertEqual(list.rows.map(\.destination.title), ["이후"])
    }

    func testInstalledHandlersWithoutLaunching() throws {
        guard let id = ProcessInfo.processInfo.environment["FNSWITCH_TEST_THREAD"] else {
            throw XCTSkip("Provide a local thread ID for this integration test.")
        }
        let rows = try SessionCatalog().load().rows
        let session = try XCTUnwrap(rows.first(where: { $0.id == id })?.destination)
        guard case .session(let link, let app) = try Route(session) else { return XCTFail("Unexpected route") }
        XCTAssertEqual(link.absoluteString, "codex://threads/\(id)")
        XCTAssertEqual(NSWorkspace.shared.urlForApplication(toOpen: link), app)
        XCTAssertEqual(Bundle(url: app)?.bundleIdentifier, AppIdentity.codex)
        let apps = Applications.load()
        for id in ["com.apple.finder", AppIdentity.codex] {
            let target = try XCTUnwrap(apps.first { $0.destination.bundleID == id }?.destination)
            XCTAssertEqual(try Applications.resolve(target).path, target.value)
        }
        XCTAssertFalse(apps.contains { $0.destination.bundleID == AppIdentity.identifier })
    }
}

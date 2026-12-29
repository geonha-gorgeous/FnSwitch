import Foundation
import SQLite3

struct SessionRow: Identifiable, Sendable, Equatable {
    let destination: Destination
    let updated: Date
    let pinned: Bool
    var id: String { destination.value }
}

struct SessionList: Sendable {
    let rows: [SessionRow]
    let usesFallback: Bool
}

/// Read only sidebar metadata. Do not load prompts, transcripts, account information, or tokens.
struct SessionCatalog: Sendable {
    let root: URL

    init(root: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".codex")) {
        self.root = root
    }

    func load() throws -> SessionList {
        let urls = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        let databases = urls.filter {
            let name = $0.deletingPathExtension().lastPathComponent
            return $0.pathExtension == "sqlite" && name.hasPrefix("state_") && Int(name.dropFirst(6)) != nil
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
        if let newest = databases.first, let rows = try? fetch(database: newest) {
            return SessionList(rows: rows, usesFallback: false)
        }
        return try fallback()
    }

    /// OPEN_READONLY leaves the active database and committed WAL visible without copying either.
    private func fetch(database: URL) throws -> [SessionRow] {
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(database.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
        defer { sqlite3_close(handle) }
        guard status == SQLITE_OK, let db = handle, sqlite3_db_readonly(db, "main") == 1 else { throw Issue.index }
        sqlite3_busy_timeout(db, 120)
        var columns = Set<String>()
        try query("PRAGMA table_info(threads)", in: db) { statement in
            columns.insert(string(statement, 1))
        }
        guard columns.isSuperset(of: ["id", "updated_at", "archived", "name"]) else { throw Issue.index }
        var filters = ["archived = 0"]
        for key in ["agent_path", "attached_thread_parent_id"] where columns.contains(key) {
            filters.append("\(key) IS NULL")
        }
        if columns.contains("thread_source") {
            filters.append("COALESCE(thread_source, '') NOT IN ('subagent', 'guardian_review')")
        }
        if columns.contains("source") {
            filters.append(
                "(source IN ('vscode','cli','unknown') OR (source = 'exec' AND NULLIF(trim(name), '') IS NOT NULL))")
        }
        let pin = columns.contains("is_pinned") ? "COALESCE(is_pinned, 0)" : "0"
        let sql = """
            SELECT id, name, updated_at, \(pin) AS pinned FROM threads
            WHERE \(filters.joined(separator: " AND "))
            ORDER BY pinned DESC, updated_at DESC, id DESC
            """
        var rows: [SessionRow] = []
        try query(sql, in: db) { statement in
            guard let target = try? Destination.session(string(statement, 0), title: string(statement, 1)) else {
                return
            }
            rows.append(
                SessionRow(
                    destination: target, updated: Date(timeIntervalSince1970: sqlite3_column_double(statement, 2)),
                    pinned: sqlite3_column_int(statement, 3) != 0))
        }
        return rows
    }

    private func string(_ statement: OpaquePointer, _ index: Int32) -> String {
        guard let value = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: value)
    }

    private func query(_ sql: String, in db: OpaquePointer, row: (OpaquePointer) -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw Issue.index }
        defer { sqlite3_finalize(statement) }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: row(statement)
            case SQLITE_DONE: return
            default: throw Issue.index
            }
        }
    }

    /// Older builds have only an append-only name index. It has no reliable archived flag.
    private func fallback() throws -> SessionList {
        struct Entry: Decodable {
            let id: String
            let threadName: String
            let updatedAt: String
        }
        guard let text = try? String(contentsOf: root.appending(path: "session_index.jsonl"), encoding: .utf8)
        else { throw Issue.index }
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let basic = ISO8601DateFormatter()
        var rows = [String: SessionRow]()
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        for line in text.split(whereSeparator: \.isNewline) {
            guard let entry = try? decoder.decode(Entry.self, from: Data(line.utf8)),
                let target = try? Destination.session(entry.id, title: entry.threadName)
            else { continue }
            let date = parser.date(from: entry.updatedAt) ?? basic.date(from: entry.updatedAt) ?? .distantPast
            rows[target.value] = SessionRow(destination: target, updated: date, pinned: false)
        }
        guard !rows.isEmpty || text.isEmpty else { throw Issue.index }
        return SessionList(rows: rows.values.sorted { $0.updated > $1.updated }, usesFallback: true)
    }
}

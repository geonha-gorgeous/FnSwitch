import Foundation

/// Window numbers and tab positions are presentation only. A running Chrome identifies a tab
/// by its session ID, even if a user drags it into another window.
struct ChromeTabs: Sendable {
    struct Window: Hashable, Identifiable, Sendable {
        let id: String
        let position: Int
        let name: String
        var front = true

        var label: String {
            name.isEmpty
                ? L10n.format("tab.windowNumber", String(position))
                : L10n.format("tab.windowName", String(position), name)
        }
    }

    struct Tab: Sendable {
        let id: String
        let title: String
        let url: String
        let window: Window
        let index: Int
        let selected: Bool

        var label: String {
            let cleaned = title.split(whereSeparator: \.isNewline).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let host = URL(string: url)?.host ?? L10n.text("kind.chrome")
            if cleaned.isEmpty || cleaned == url || cleaned.hasPrefix("https://") || cleaned.hasPrefix("http://") {
                return host
            }
            let safe = url.isEmpty ? cleaned : cleaned.replacingOccurrences(of: url, with: host)
            return String(safe.prefix(200))
        }
    }

    let run: String
    let rows: [Tab]

    var choices: [Choice] {
        let counts = Dictionary(grouping: rows, by: \.url)
        return rows.compactMap { row -> Choice? in
            let url = URL(string: row.url)
            let unique = !row.url.isEmpty && counts[row.url]?.count == 1
            let restore = TabRestore(run: run, space: nil, addressHash: unique ? TabRestore.digest(row.url) : nil)
            guard TabRestore.valid(row.id, restore) else { return nil }
            let target = Destination(kind: .chromeTab, title: row.label, value: row.id, tab: restore)
            var parts = [row.window.label, L10n.format("tab.number", String(row.index))]
            if row.selected {
                parts.append(
                    row.window.front && row.window.position == 1 ? L10n.text("tab.current") : L10n.text("tab.selected"))
            }
            if let host = url?.host, !host.isEmpty { parts.append(host) }
            let note = parts.joined(separator: " · ")
            return Choice(
                target: target, note: note, keywords: "\(note) \(url?.path(percentEncoded: false) ?? "")",
                openTab: true, chromeWindow: row.window)
        }
    }

    func recover(_ info: TabRestore) throws -> String {
        guard let digest = info.addressHash else { throw Issue.ambiguousTab }
        let matches = rows.filter { !$0.url.isEmpty && TabRestore.digest($0.url) == digest }
        guard let row = matches.first else { throw Issue.chromeMissingTab }
        guard matches.count == 1 else { throw Issue.ambiguousTab }
        return row.id
    }
}

extension ChromeEvents {
    /// Query a window's mode before requesting its tab metadata. A private window contributes
    /// neither title, URL nor tab IDs. Re-check the IDs to catch a reorder during the read.
    func list(run: String) throws -> ChromeTabs {
        var rows = [ChromeTabs.Tab]()
        var number = 0
        for (order, id) in try windows().enumerated() {
            guard try text(.mode, window: id) == "normal" else { continue }
            number += 1
            let name = (try? text(.windowName, window: id)) ?? ""
            let window = ChromeTabs.Window(id: id, position: number, name: name, front: order == 0)
            let ids = try tabs(.id, window: id)
            guard !ids.isEmpty else { continue }
            let titles = try tabs(.title, window: id)
            let urls = try tabs(.address, window: id)
            let current = try selectedIndex(id)
            guard ids.count == titles.count, ids.count == urls.count, try tabs(.id, window: id) == ids
            else { throw Issue.chromeRead }
            let tabs = ids.indices.map { i in
                ChromeTabs.Tab(
                    id: ids[i], title: titles[i], url: urls[i], window: window, index: i + 1, selected: current == i + 1
                )
            }
            rows.append(contentsOf: tabs.filter(\.selected))
            rows.append(contentsOf: tabs.filter { !$0.selected })
        }
        guard Set(rows.map(\.id)).count == rows.count else { throw Issue.chromeRead }
        return ChromeTabs(run: run, rows: rows)
    }

    /// The hot path reads IDs, not every page's title and address. Confirm the selected
    /// tab before asking macOS to bring a multi-window browser forward.
    func switchTo(_ id: String, bringForward: Bool = true) throws {
        for window in try windows() {
            guard try text(.mode, window: window) == "normal" else { continue }
            guard let position = try tabs(.id, window: window).firstIndex(of: id) else { continue }
            try select(position + 1, window: window)
            let active = try selectedIndex(window) - 1
            let current = try tabs(.id, window: window)
            guard current.indices.contains(active), current[active] == id else { throw Issue.chromeMissingTab }
            if bringForward { try raise(window) }
            return
        }
        throw Issue.chromeMissingTab
    }
}

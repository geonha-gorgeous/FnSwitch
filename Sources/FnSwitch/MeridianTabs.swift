import CryptoKit
import Foundation

/// Loaded tabs have a process-local handle. Never reuse that number in a different browser run.
struct TabRestore: Codable, Equatable, Hashable, Sendable {
    let run: String
    let space: String?
    let addressHash: String?

    static func valid(_ id: String, _ restore: Self?) -> Bool {
        if id.hasPrefix("item:") {
            return restore == nil && id.utf8.count == 41 && UUID(uuidString: String(id.dropFirst(5))) != nil
        }
        guard let number = Int32(id), number > 0, String(number) == id, let restore, !restore.run.isEmpty else {
            return false
        }
        guard let hash = restore.addressHash else { return true }
        return hash.utf8.count == 64 && hash.allSatisfy(\.isHexDigit)
    }

    static func digest(_ address: String) -> String {
        SHA256.hash(data: Data(address.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func recover(in rows: [MeridianTabs.Tab]) throws -> String {
        guard let addressHash else { throw Issue.ambiguousTab }
        let matches = rows.filter {
            $0.loaded && $0.spaceID == space && $0.web && Self.digest($0.url) == addressHash
        }
        guard let match = matches.first else { throw Issue.missingTab }
        guard matches.count == 1 else { throw Issue.ambiguousTab }
        guard Self.valid(match.id, self) else { throw Issue.browserData }
        return match.id
    }
}

struct MeridianTabs: Sendable {
    struct Space: Decodable, Sendable {
        let id: String
        let name: String
        let active: Bool
    }

    struct Tab: Decodable, Sendable {
        let id: String
        let title: String
        let url: String
        let zone: String
        let spaceID: String?
        let folder: String?
        let loaded: Bool
        let active: Bool

        enum CodingKeys: String, CodingKey {
            case id, title, url, zone, folder, loaded, active
            case spaceID = "space_id"
        }

        var saved: Bool { zone == "pinned" || zone == "favorite" }
        var web: Bool { url.hasPrefix("https://") || url.hasPrefix("http://") }

        var displayTitle: String {
            let text = title.split(whereSeparator: \.isNewline).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty || text == url || text.hasPrefix("http://") || text.hasPrefix("https://") {
                return URL(string: url)?.host ?? L10n.text("kind.meridian")
            }
            let label =
                text.contains(url) ? text.replacingOccurrences(of: url, with: URL(string: url)?.host ?? "") : text
            return String(label.prefix(200))
        }
    }

    struct SidebarItem: Decodable, Sendable {
        let id: String?
        let title: String
        let zone: String
    }

    let run: String
    let spaces: [Space]
    let rows: [Tab]
    let sidebar: [SidebarItem]

    /// list_tabs and search_tabs both walk favorites, then each space's sidebar in tree order.
    /// Only pair live handles with permanent item IDs after verifying the complete snapshot.
    private func stableIDs() -> [String: String] {
        let saved = rows.filter(\.saved)
        let items = sidebar.filter { $0.zone == "pinned" }
        guard saved.count == items.count else { return [:] }
        var result = [String: String]()
        var seen = Set<String>()
        for (tab, item) in zip(saved, items) {
            guard tab.title == item.title, let id = item.id, TabRestore.valid(id, nil),
                tab.loaded || tab.id == id, seen.insert(id).inserted
            else { return [:] }
            result[tab.id] = id
        }
        return result
    }

    var choices: [Choice] {
        let permanent = stableIDs()
        let locations = Dictionary(spaces.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let activeSpace = spaces.first(where: \.active)?.id
        let visible = rows.filter { $0.web && ($0.saved || $0.loaded) }
        let open = visible.filter(\.loaded)
        let counts = Dictionary(grouping: open) { [$0.spaceID ?? "", $0.url] }
        let titles = Dictionary(grouping: visible, by: \.displayTitle)
        var seen = Set<String>()
        var ranked = [(Int, Choice)]()
        for row in visible {
            let id = permanent[row.id] ?? row.id
            let info: TabRestore?
            if id.hasPrefix("item:") {
                info = nil
            } else {
                let unique = counts[[row.spaceID ?? "", row.url]]?.count == 1
                info = TabRestore(run: run, space: row.spaceID, addressHash: unique ? TabRestore.digest(row.url) : nil)
            }
            guard TabRestore.valid(id, info), seen.insert(id).inserted else { continue }
            let url = URL(string: row.url)
            let site = url?.host ?? ""
            let name = row.displayTitle
            let destination = Destination(kind: .meridianTab, title: name, value: id, tab: info)
            var detail = [String]()
            if row.active { detail.append(L10n.text("tab.current")) }
            if let space = row.spaceID.flatMap({ locations[$0] }) { detail.append(space) }
            if row.zone == "favorite" { detail.append(L10n.text("tab.favorite")) }
            if let folder = row.folder, !folder.isEmpty { detail.append(folder) }
            if !site.isEmpty { detail.append(site) }
            if (titles[name]?.count ?? 0) > 1 {
                detail.append(row.loaded ? L10n.format("tab.number", row.id) : String(id.suffix(6)))
            }
            let note = detail.joined(separator: " · ")
            let keywords =
                "\(note) \(url?.path(percentEncoded: false) ?? "") \(row.loaded ? L10n.text("tab.open") : "")"
            let option = Choice(
                target: destination, note: note, pinned: row.saved, keywords: keywords, openTab: row.loaded,
                favorite: row.zone == "favorite")
            let priority =
                row.active ? 0 : (row.loaded ? 1 : 3) + (row.spaceID == activeSpace || row.spaceID == nil ? 0 : 1)
            ranked.append((priority, option))
        }
        return ranked.sorted { $0.0 < $1.0 }.map(\.1)
    }
}

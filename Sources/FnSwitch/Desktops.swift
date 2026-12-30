import DesktopBridge
import Foundation

/// Numbers follow the current Mission Control order. Identifiers stay in memory for one snapshot only.
struct DesktopList {
    struct Item: Equatable {
        let number: Int
        let displayNumber: Int
        let display: String
        let id: UInt64
        let activeID: UInt64
        var isCurrent: Bool { id == activeID }
    }

    let items: [Item]
    let displayCount: Int

    init(displays: [[String: Any]]) throws {
        var items = [Item]()
        var identifiers = Set<String>()
        var seen = Set<UInt64>()
        for (index, display) in displays.enumerated() {
            guard let name = display["Display Identifier"] as? String, !name.isEmpty,
                identifiers.insert(name).inserted,
                let spaces = display["Spaces"] as? [[String: Any]],
                let current = display["Current Space"] as? [String: Any],
                let activeID = current["ManagedSpaceID"] as? UInt64,
                spaces.contains(where: { $0["ManagedSpaceID"] as? UInt64 == activeID })
            else { throw Issue.desktopUnavailable }

            for space in spaces {
                // An incomplete record could shift every subsequent number. Discard the whole list.
                guard let id = space["ManagedSpaceID"] as? UInt64, id > 0, seen.insert(id).inserted,
                    let type = space["type"] as? Int
                else { throw Issue.desktopUnavailable }
                guard type == 0 else { continue }
                items.append(
                    Item(number: items.count + 1, displayNumber: index + 1, display: name, id: id, activeID: activeID))
            }
        }
        self.items = items
        self.displayCount = displays.count
    }

    @MainActor
    static func current() throws -> Self {
        guard let displays = FSDesktopDisplays(), !displays.isEmpty else { throw Issue.desktopUnavailable }
        return try Self(displays: displays)
    }

    var choices: [Choice] {
        items.map { item in
            var notes = [String]()
            if displayCount > 1 { notes.append(L10n.format("desktop.display", String(item.displayNumber))) }
            if item.isCurrent { notes.append(L10n.text("desktop.current")) }
            let note = notes.joined(separator: " · ")
            return Choice(target: .desktop(item.number), note: note, keywords: note)
        }
    }
}

@MainActor
final class DesktopSwitcher {
    static let shared = DesktopSwitcher()
    private let read: () throws -> DesktopList
    private let change: (String, UInt64, UInt64) -> Bool
    private var pending: Task<Void, Error>?

    init(
        read: @escaping () throws -> DesktopList = { try DesktopList.current() },
        change: @escaping (String, UInt64, UInt64) -> Bool = { FSChangeDesktop($0, $1, $2) }
    ) {
        self.read = read
        self.change = change
    }

    func open(_ number: Int) async throws {
        // A second press can arrive before WindowServer has acknowledged the first.
        // Serialize the requests so that a quick return is never mistaken for a no-op.
        while let previous = pending { _ = await previous.result }
        try Task.checkCancellation()
        guard let target = try read().items.first(where: { $0.number == number }) else {
            throw Issue.desktopMissing
        }
        guard !target.isCurrent else { return }
        guard change(target.display, target.activeID, target.id) else { throw Issue.desktopFailed }

        // Once sent, finish checking the actual state even if a newer key cancels the caller.
        let confirmation = Task { @MainActor in
            defer { pending = nil }
            for attempt in 0...20 {
                if attempt > 0 { try await Task.sleep(for: .milliseconds(15)) }
                if let snapshot = try? read(),
                    snapshot.items.contains(where: {
                        $0.display == target.display && $0.id == target.id && $0.isCurrent
                    })
                {
                    return
                }
            }
            throw Issue.desktopFailed
        }
        pending = confirmation
        try await confirmation.value
    }
}

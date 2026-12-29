import Foundation

struct Settings: Codable, Equatable, Sendable {
    private var version = 1
    var enabled = true
    private var bindings = [Destination?](repeating: nil, count: Slot.allCases.count)

    subscript(_ slot: Slot) -> Destination? {
        get { bindings[slot.rawValue - 1] }
        set { bindings[slot.rawValue - 1] = newValue }
    }

    var activeSlots: Set<Slot> {
        enabled ? Set(Slot.allCases.filter { self[$0] != nil }) : []
    }

    mutating func swap(_ slot: Slot, with other: Slot) {
        bindings.swapAt(slot.rawValue - 1, other.rawValue - 1)
    }

    var isValid: Bool {
        version == 1 && bindings.count == Slot.allCases.count && bindings.compactMap { $0 }.allSatisfy(\.isValid)
    }
}

/// One private, atomically replaced file. A failed write must leave both disk and live shortcuts unchanged.
struct SettingsFile: Sendable {
    let url: URL

    static let standard = SettingsFile(
        url: URL.applicationSupportDirectory.appending(path: "FnSwitch/shortcuts.json")
    )

    func load() throws -> Settings {
        do {
            let data = try Data(contentsOf: url)
            let settings = try JSONDecoder().decode(Settings.self, from: data)
            guard settings.isValid else { throw Issue.storage }
            return settings
        } catch CocoaError.fileReadNoSuchFile {
            return Settings()
        } catch {
            throw Issue.storage
        }
    }

    func save(_ settings: Settings, initial: Bool = false) throws {
        guard settings.isValid else { throw Issue.write }
        let manager = FileManager.default
        let directory = url.deletingLastPathComponent()
        do {
            try manager.createDirectory(
                at: directory, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let data = try encoder.encode(settings)
            let temp = directory.appending(path: ".\(UUID().uuidString).tmp")
            defer { try? manager.removeItem(at: temp) }
            guard manager.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]),
                try Data(contentsOf: temp) == data
            else { throw Issue.write }
            if initial {
                // Same-volume link is exclusive even if another copy starts simultaneously.
                try manager.linkItem(at: temp, to: url)
            } else {
                guard rename(temp.path, url.path) == 0 else { throw Issue.write }
            }
        } catch {
            throw Issue.write
        }
    }
}

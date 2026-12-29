import AppKit
import Foundation

@testable import FnSwitch

let exampleID = "12345678-1234-1234-1234-123456789abc"

final class Scratch {
    let directory = FileManager.default.temporaryDirectory.appending(path: "FnSwitchTests-\(UUID().uuidString)")
    var file: SettingsFile { SettingsFile(url: directory.appending(path: "settings/shortcuts.json")) }

    init() throws { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: directory) }
}

@MainActor
final class TestShortcuts: ShortcutProvider {
    var onPress: ((Slot) -> Void)?
    var active = Set<Slot>()
    var conflict = [Slot: OSStatus]()
    func update(_ requested: Set<Slot>) -> [Slot: OSStatus] {
        active = requested.subtracting(conflict.keys)
        return conflict.filter { requested.contains($0.key) }
    }
    func stop() { active.removeAll() }
    func press(_ slot: Slot) { if active.contains(slot) { onPress?(slot) } }
}

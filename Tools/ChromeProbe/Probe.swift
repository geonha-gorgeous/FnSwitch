import AppKit

@objc(ProbeTab)
final class ProbeTab: NSObject {
    @objc dynamic var uniqueID: String
    @objc dynamic var title: String
    @objc dynamic var address: String

    init(_ id: String) {
        uniqueID = id
        title = "Test \(id)"
        address = "https://example.invalid/\(id)"
    }
}

@objc(ProbeWindow)
final class ProbeWindow: NSObject {
    @objc dynamic var uniqueID: String
    @objc dynamic var mode: String
    @objc dynamic var givenName: String
    @objc dynamic var activeTabIndex = 1
    @objc dynamic var orderedIndex = 2
    @objc dynamic var minimized = true
    var storage: [ProbeTab]
    var readCount = 0
    @objc dynamic var tabs: [ProbeTab] {
        readCount += 1
        return storage
    }

    init(id: String, mode: String = "normal", ids: [String]) {
        uniqueID = id
        givenName = "Group \(id)"
        self.mode = mode
        storage = ids.map { ProbeTab($0) }
    }
}

@objc(ProbeApplication)
final class ProbeApplication: NSApplication {
    @objc dynamic var probeWindows = [
        ProbeWindow(id: "31", ids: ["24", "25"]),
        ProbeWindow(id: "37", mode: "incognito", ids: ["30"]),
        ProbeWindow(id: "42", ids: ["26"]),
    ]
}

@main
@MainActor
enum Probe {
    static func main() {
        guard let app = ProbeApplication.shared as? ProbeApplication else { exit(2) }
        app.setActivationPolicy(.prohibited)
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        DispatchQueue.main.async {
            do {
                let channel = ChromeEvents(pid: getpid())
                let chosen = try channel.list(run: "test")
                guard chosen.rows.map(\.id) == ["24", "25", "26"], chosen.choices.count == 3,
                    chosen.rows[0].window.name == "Group 31", chosen.rows[2].title == "Test 26"
                else {
                    print("Invalid list", chosen.rows.count)
                    exit(3)
                }
                let first = app.probeWindows[0]
                let incognito = app.probeWindows[1]
                let second = app.probeWindows[2]
                try channel.switchTo("25")
                guard first.activeTabIndex == 2, first.orderedIndex == 1, !first.minimized else { exit(4) }
                second.storage.insert(first.storage.removeLast(), at: 1)
                first.activeTabIndex = 1
                try channel.switchTo("25")
                guard second.activeTabIndex == 2, second.orderedIndex == 1, !second.minimized else { exit(5) }
                second.storage.swapAt(0, 1)
                try channel.switchTo("25")
                guard second.activeTabIndex == 1 else { exit(6) }
                do {
                    try channel.switchTo("30")
                    exit(7)
                } catch Issue.chromeMissingTab {}
                guard incognito.readCount == 0, incognito.minimized,
                    front == NSWorkspace.shared.frontmostApplication?.processIdentifier
                else { exit(8) }
                print("Cocoa Apple Events passed: read, select, move, reorder, skip incognito, no focus changes")
                exit(0)
            } catch {
                print("Cocoa probe failed", error)
                exit(9)
            }
        }
        app.run()
    }
}

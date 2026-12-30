import AppKit

@main
enum Entry {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments
        do {
            if arguments.contains("--check-language") {
                print(L10n.language, L10n.text("menu.preferences"))
                print(Bundle.main.object(forInfoDictionaryKey: "NSAppleEventsUsageDescription") as? String ?? "")
                return
            }
            if arguments.contains("--check-chrome") {
                // Run the consent preflight off the main thread. Never open Chrome or request access.
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        _ = try ChromeBrowser(ask: false)
                        print("chrome=authorized")
                        exit(0)
                    } catch {
                        let status = (error as? Issue)?.rawValue ?? "unavailable"
                        print("chrome=\(status)")
                        exit(1)
                    }
                }
                dispatchMain()
            }
            if arguments.contains("--check-desktops") {
                let list = try DesktopList.current()
                let active = list.items.filter(\.isCurrent).map { String($0.number) }.joined(separator: ",")
                print("displays=\(list.displayCount) desktops=\(list.items.count) active=\(active)")
                return
            }
            if arguments.contains("--check-meridian") {
                let list = try MeridianBrowser().list()
                let choices = list.choices
                let pinned = choices.filter { $0.id.hasPrefix("item:") }.count
                print("spaces=\(list.spaces.count) rows=\(list.rows.count) eligible=\(choices.count) stable=\(pinned)")
                return
            }
            if arguments.contains("--check") {
                try check()
                return
            }
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            exit(1)
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    /// Read-only. Does not register keys, activate another application, or output session names.
    private static func check() throws {
        let settings = try SettingsFile.standard.load()
        print("enabled=\(settings.enabled)")
        for slot in Slot.allCases {
            guard let target = settings[slot] else {
                print("\(slot.name) empty")
                continue
            }
            let route = try Route(target)
            var result = target.bundleID ?? target.kind.rawValue
            if case .session(let link, let app) = route {
                let handler = NSWorkspace.shared.urlForApplication(toOpen: link)
                let metadata = try SessionCatalog().load()
                result += " handler=\(handler == app) indexed=\(metadata.rows.contains { $0.id == target.value })"
            }
            print("\(slot.name) \(result)")
        }
    }
}

import AppKit

struct AppRow: Identifiable, Sendable {
    let destination: Destination
    let running: Bool
    var id: String { destination.value }
}

enum Applications {
    /// Only inspect application locations and visible foreground apps. File selection covers other volumes.
    static func load() -> [AppRow] {
        let manager = FileManager.default
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let runningPaths = Set(running.compactMap { $0.bundleURL?.standardizedFileURL.path })
        let roots = [
            URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: "/System/Applications"),
            manager.homeDirectoryForCurrentUser.appending(path: "Applications"),
        ]
        var paths = runningPaths
        paths.insert("/System/Library/CoreServices/Finder.app")
        for root in roots {
            for folder in [root, root.appending(path: "Utilities")] {
                let urls = try? manager.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles])
                for url in urls ?? [] where url.pathExtension.lowercased() == "app" {
                    paths.insert(url.standardizedFileURL.path)
                }
            }
        }
        return paths.compactMap { path -> AppRow? in
            guard let target = try? Destination.local(URL(fileURLWithPath: path)), target.kind == .app else {
                return nil
            }
            return AppRow(destination: target, running: runningPaths.contains(path))
        }.sorted {
            if $0.running != $1.running { return $0.running }
            return $0.destination.title.localizedStandardCompare($1.destination.title) == .orderedAscending
        }
    }

    static func appURL(_ id: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    }

    /// Preserve the selected copy of an app when more than one build is installed.
    static func resolve(_ target: Destination) throws -> URL {
        let selected = URL(fileURLWithPath: target.value)
        if FileManager.default.fileExists(atPath: selected.path), let bundle = Bundle(url: selected),
            bundle.executableURL != nil, target.bundleID == nil || bundle.bundleIdentifier == target.bundleID
        {
            return selected
        }
        if let id = target.bundleID, let found = appURL(id) { return found }
        throw Issue.application
    }
}

enum Route: Equatable {
    case application(URL, String?)
    case session(URL, URL)
    case meridianTab(String, TabRestore?)
    case chromeTab(String, TabRestore)
    case desktop(Int)
    case open(URL)

    /// Resolve a target without causing a launch. This path also serves diagnostics.
    init(_ target: Destination, appURL: (String) -> URL? = Applications.appURL) throws {
        guard target.isValid else { throw Issue.storage }
        switch target.kind {
        case .app:
            self = .application(try Applications.resolve(target), target.bundleID)
        case .session:
            guard let app = appURL(AppIdentity.codex),
                let url = URL(string: "codex://threads/\(target.value)")
            else { throw Issue.codexApp }
            self = .session(url, app)
        case .meridianTab:
            self = .meridianTab(target.value, target.tab)
        case .chromeTab:
            guard let tab = target.tab else { throw Issue.storage }
            self = .chromeTab(target.value, tab)
        case .desktop:
            guard let number = target.desktopNumber else { throw Issue.storage }
            self = .desktop(number)
        case .file, .folder:
            guard FileManager.default.fileExists(atPath: target.value) else { throw Issue.file }
            self = .open(URL(fileURLWithPath: target.value))
        case .link:
            guard let url = URL(string: target.value), NSWorkspace.shared.urlForApplication(toOpen: url) != nil
            else { throw Issue.handler }
            self = .open(url)
        }
    }

    /// Use the current app and window directly. No synthetic keystrokes, launcher overlay, or animation timer.
    @MainActor
    func open() async throws {
        let workspace = NSWorkspace.shared
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        options.createsNewApplicationInstance = false
        options.addsToRecentItems = false
        switch self {
        case .application(let url, let id):
            if let id,
                let app = NSRunningApplication.runningApplications(withBundleIdentifier: id)
                    .first(where: {
                        !$0.isTerminated && $0.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path
                    })
            {
                if app.isHidden { app.unhide() }
                if app.isActive || app.activate(options: []) { return }
            }
            _ = try await workspace.openApplication(at: url, configuration: options)
        case .meridianTab(let id, let info):
            try await MeridianBrowser.open(id: id, restore: info)
        case .chromeTab(let id, let info):
            try await ChromeBrowser.open(id: id, restore: info)
        case .session(let url, let app):
            _ = try await workspace.open([url], withApplicationAt: app, configuration: options)
        case .desktop(let number):
            try await DesktopSwitcher.shared.open(number)
        case .open(let url):
            _ = try await workspace.open(url, configuration: options)
        }
    }
}

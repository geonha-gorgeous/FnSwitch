import AppKit

struct MeridianBrowser: Sendable {
    struct Activation: Decodable { let activated: Bool }
    private let client: MeridianConnection
    var pid: pid_t { client.pid }
    var run: String { client.run }

    init(profile: URL = MeridianConnection.profile) throws {
        client = try MeridianConnection(profile: profile)
        if profile == MeridianConnection.profile {
            guard NSRunningApplication(processIdentifier: client.pid)?.bundleIdentifier == AppIdentity.meridian
            else { throw Issue.browserOffline }
        }
    }

    func list() throws -> MeridianTabs {
        let spaces = try client.request(.spaces, as: [MeridianTabs.Space].self)
        let rows = try client.request(.tabs, as: [MeridianTabs.Tab].self)
        // A URL always contains a colon. search_tabs returns permanent IDs for the sidebar
        // as well as open tabs. Keep only the sidebar, never use archived results as targets.
        var items = [MeridianTabs.SidebarItem]()
        if rows.contains(where: { $0.saved && $0.loaded }) {
            items = (try? client.request(.sidebar, as: [MeridianTabs.SidebarItem].self)) ?? []
        }
        return MeridianTabs(run: run, spaces: spaces, rows: rows, sidebar: items)
    }

    func resolve(_ id: String, restore: TabRestore?) throws -> String {
        guard TabRestore.valid(id, restore) else { throw Issue.missingTab }
        guard let restore, restore.run != run else { return id }
        return try restore.recover(in: client.request(.tabs, as: [MeridianTabs.Tab].self))
    }

    func activate(_ id: String) throws {
        try Task.checkCancellation()
        guard try client.request(.activate(id), as: Activation.self).activated else { throw Issue.browserAccess }
    }

    @MainActor
    static func open(id: String, restore: TabRestore?) async throws {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: AppIdentity.meridian)
        let pid: pid_t
        if running.isEmpty {
            guard let app = Applications.appURL(AppIdentity.meridian) else { throw Issue.application }
            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = false
            config.activates = true
            _ = try await NSWorkspace.shared.openApplication(at: app, configuration: config)
            // Only retry a cold launch when no tab switch has yet been sent.
            let deadline = ContinuousClock.now + .seconds(5)
            while true {
                try Task.checkCancellation()
                if (try? MeridianBrowser()) != nil {
                    do {
                        pid = try await LiveSwitch.shared.select(id: id, restore: restore)
                        break
                    } catch Issue.missingTab where restore != nil && ContinuousClock.now < deadline {
                        try await Task.sleep(for: .milliseconds(120))
                        continue
                    }
                }
                guard ContinuousClock.now < deadline else { throw Issue.browserOffline }
                try await Task.sleep(for: .milliseconds(100))
            }
        } else {
            pid = try await LiveSwitch.shared.select(id: id, restore: restore)
        }
        try Task.checkCancellation()
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == AppIdentity.meridian,
            !app.isTerminated
        else { throw Issue.browserOffline }
        if app.isHidden { app.unhide() }
        if app.isActive || app.activate(options: []) { return }
        guard let location = app.bundleURL else { throw Issue.browserAccess }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.createsNewApplicationInstance = false
        _ = try await NSWorkspace.shared.openApplication(at: location, configuration: config)
    }
}

/// Serialize direct switches. A delayed response must not bring Meridian back over a newer shortcut.
/// Remember a recovered live handle so subsequent navigation in that tab still follows the tab.
actor LiveSwitch {
    static let shared = LiveSwitch()
    private let profile: URL
    init(profile: URL = MeridianConnection.profile) { self.profile = profile }
    private var run = ""
    private var restored: [TabRestore: String] = [:]

    func select(id: String, restore: TabRestore?) throws -> pid_t {
        try Task.checkCancellation()
        let browser = try MeridianBrowser(profile: profile)
        if run != browser.run {
            restored.removeAll()
            run = browser.run
        }
        let handle = try restore.flatMap { restored[$0] } ?? browser.resolve(id, restore: restore)
        try browser.activate(handle)
        if let restore, restore.run != browser.run { restored[restore] = handle }
        return browser.pid
    }
}

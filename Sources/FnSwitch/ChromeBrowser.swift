import AppKit

struct ChromeBrowser: Sendable {
    let channel: ChromeEvents
    let run: String

    /// The normal installation is the only production target. Do not launch Chrome to check permission.
    init(ask: Bool) throws {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: AppIdentity.chrome)
            .filter { !$0.isTerminated && $0.activationPolicy == .regular }
        guard let app = apps.first else {
            if Applications.appURL(AppIdentity.chrome) == nil { throw Issue.chromeNotInstalled }
            throw Issue.chromeStopped
        }
        guard apps.count == 1 else { throw Issue.chromeMultiple }
        try self.init(application: app, ask: ask)
    }

    init(application: NSRunningApplication, ask: Bool) throws {
        guard !application.isTerminated, application.bundleIdentifier == AppIdentity.chrome else {
            throw Issue.chromeStopped
        }
        let pid = application.processIdentifier
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout.size(ofValue: info))
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_uid == getuid()
        else { throw Issue.chromeStopped }
        run = "\(pid)-\(info.pbi_start_tvsec)-\(info.pbi_start_tvusec)"
        channel = ChromeEvents(pid: pid)
        try channel.authorize(ask: ask)
    }

    static func choices(ask: Bool) throws -> [Choice] {
        let browser = try Self(ask: ask)
        return try browser.channel.list(run: browser.run).choices
    }

    @MainActor
    static func start(activate: Bool) async throws {
        guard let url = Applications.appURL(AppIdentity.chrome) else { throw Issue.chromeNotInstalled }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = activate
        config.createsNewApplicationInstance = false
        config.addsToRecentItems = false
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
    }

    @MainActor
    static func open(id: String, restore: TabRestore) async throws {
        let cold = !NSRunningApplication.runningApplications(withBundleIdentifier: AppIdentity.chrome)
            .contains { !$0.isTerminated && $0.activationPolicy == .regular }
        if cold { try await start(activate: true) }
        let deadline = ContinuousClock.now + .seconds(5)
        let pid: pid_t
        while true {
            try Task.checkCancellation()
            do {
                pid = try await ChromeSwitch.shared.select(id: id, restore: restore)
                break
            } catch let error as Issue
                where cold && [.chromeStopped, .chromeMissingTab, .chromeRead].contains(error)
                && ContinuousClock.now < deadline
            {
                try await Task.sleep(for: .milliseconds(140))
            }
        }
        try Task.checkCancellation()
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == AppIdentity.chrome,
            !app.isTerminated
        else { throw Issue.chromeStopped }
        if app.isHidden { app.unhide() }
        if app.isActive || app.activate(options: []) { return }
        try await start(activate: true)
    }
}

actor ChromeSwitch {
    static let shared = ChromeSwitch()
    private let connection: @Sendable () throws -> ChromeBrowser
    init(connection: @escaping @Sendable () throws -> ChromeBrowser = { try ChromeBrowser(ask: false) }) {
        self.connection = connection
    }
    private var run = ""
    private var restored: [TabRestore: String] = [:]

    func select(id: String, restore: TabRestore, bringForward: Bool = true) throws -> pid_t {
        try Task.checkCancellation()
        let browser = try connection()
        if run != browser.run {
            restored.removeAll()
            run = browser.run
        }
        let current: String
        if restore.run == run {
            current = id
        } else if let live = restored[restore] {
            current = live
        } else {
            current = try browser.channel.list(run: run).recover(restore)
        }
        try browser.channel.switchTo(current, bringForward: bringForward)
        if restore.run != run { restored[restore] = current }
        return browser.channel.pid
    }
}

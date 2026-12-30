import AppKit
import Carbon.HIToolbox
import Combine
import ServiceManagement

@MainActor
final class Model: ObservableObject {
    @Published private(set) var settings = Settings()
    @Published private(set) var conflicts: [Slot: OSStatus] = [:]
    @Published private(set) var readFailed = false
    @Published private(set) var sessionNames = [String: String]()
    @Published var error: String? {
        didSet { if error != oldValue { changed?() } }
    }
    @Published var editing: Slot?
    @Published private(set) var loginStatus: SMAppService.Status = .notRegistered
    @Published var zoom: CGFloat = 1
    let file: SettingsFile
    let catalog: SessionCatalog
    let applications: @Sendable () -> [AppRow]
    let resolve: (Destination) throws -> Route
    let tabs: @Sendable () throws -> [Choice]
    let chrome: @Sendable () throws -> [Choice]
    let desktops: @MainActor () throws -> [Choice]
    private var pendingLaunch: Task<Void, Never>?
    private let keys: ShortcutProvider
    private let perform: @MainActor (Route) async throws -> Void
    var changed: (() -> Void)?

    init(
        file: SettingsFile = .standard, keys: ShortcutProvider = HotKeys(), catalog: SessionCatalog = SessionCatalog(),
        applications: @escaping @Sendable () -> [AppRow] = Applications.load,
        resolve: @escaping (Destination) throws -> Route = { try Route($0) },
        tabs: @escaping @Sendable () throws -> [Choice] = { try MeridianBrowser().list().choices },
        chrome: @escaping @Sendable () throws -> [Choice] = { try ChromeBrowser.choices(ask: true) },
        desktops: @escaping @MainActor () throws -> [Choice] = { try DesktopList.current().choices },
        perform: @escaping @MainActor (Route) async throws -> Void = { try await $0.open() }
    ) {
        self.file = file
        self.catalog = catalog
        self.applications = applications
        self.resolve = resolve
        self.tabs = tabs
        self.chrome = chrome
        self.desktops = desktops
        self.keys = keys
        self.perform = perform
        keys.onPress = { [weak self] slot in self?.launch(slot, viaKey: true) }
        reload()
    }

    func reload() {
        do {
            settings = try file.load()
            readFailed = false
            error = nil
        } catch {
            readFailed = true
            self.error = Issue.storage.message
        }
        register()
    }

    func register() {
        conflicts = keys.update(settings.activeSlots)
        changed?()
    }

    func stop() {
        pendingLaunch?.cancel()
        keys.stop()
    }

    private func save(_ value: Settings) -> Bool {
        guard !readFailed else {
            error = Issue.storage.message
            return false
        }
        do {
            try file.save(value)
            settings = value
            error = nil
            register()
            return true
        } catch {
            self.error = Issue.write.message
            return false
        }
    }

    @discardableResult
    func assign(_ destination: Destination?, to slot: Slot) -> Bool {
        var next = settings
        next[slot] = destination
        if save(next) {
            editing = nil
            return true
        }
        return false
    }

    func swap(_ slot: Slot, with other: Slot) {
        var next = settings
        next.swap(slot, with: other)
        _ = save(next)
    }

    func setEnabled(_ value: Bool) {
        var next = settings
        next.enabled = value
        _ = save(next)
    }

    func edit(_ slot: Slot?) {
        if !readFailed { error = nil }
        editing = slot
    }

    /// Keep links independent of session renames. Refresh only when opening the preferences window.
    func refreshNames() async {
        guard settingsHasSessions else { return }
        let source = catalog
        let results = await Task.detached(priority: .utility) { try? source.load() }.value
        guard !Task.isCancelled, let results else { return }
        useNames(results)
    }

    private var settingsHasSessions: Bool { Slot.allCases.contains { settings[$0]?.kind == .session } }

    func useNames(_ list: SessionList) {
        let linked = Set(Slot.allCases.compactMap { settings[$0]?.value })
        var names = [String: String]()
        for row in list.rows where linked.contains(row.id) { names[row.id] = row.destination.title }
        sessionNames = names
        changed?()
    }

    func label(_ target: Destination) -> String {
        if target.kind == .session, target.alias == nil, let name = sessionNames[target.value] { return name }
        return target.label
    }

    func conflict(_ slot: Slot) -> String? {
        guard let code = conflicts[slot] else { return nil }
        return code == eventHotKeyExistsErr
            ? L10n.text("settings.conflict") : L10n.format("settings.failure", String(code))
    }

    /// Resolve before dispatch. A failed launch keeps the old assignment available for repair.
    func launch(_ slot: Slot, viaKey: Bool = false) {
        guard let target = settings[slot], !viaKey || settings.enabled else { return }
        if !readFailed { error = nil }
        pendingLaunch?.cancel()
        let job = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled else { return }
            do { try await self.perform(self.resolve(target)) } catch {
                guard !Task.isCancelled else { return }
                let explanation = (error as? Issue)?.message ?? error.localizedDescription
                self.error = "\(slot.name) · \(explanation)"
                NSSound.beep()
            }
        }
        pendingLaunch = Category(target).browser || target.kind == .desktop ? job : nil
    }

    func syncLogin() {
        loginStatus = SMAppService.mainApp.status
    }

    func setLogin(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch {
            self.error = L10n.format("settings.login.failure", error.localizedDescription)
        }
        syncLogin()
    }
}

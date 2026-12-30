import Foundation

enum Issue: String, LocalizedError, CaseIterable {
    case session
    case codexApp
    case link
    case handler
    case file
    case application
    case unavailable
    case storage
    case write
    case index
    case browserOffline
    case browserData
    case browserTimeout
    case browserAccess
    case missingTab
    case ambiguousTab
    case chromeNotInstalled
    case chromeMultiple
    case chromeStopped
    case chromeNeedsPermission
    case chromeDenied
    case chromeRead
    case chromeTimeout
    case chromeMissingTab
    case desktopUnavailable
    case desktopMissing
    case desktopFailed
    case slot

    var message: String { L10n.text("error.\(rawValue)") }
    var errorDescription: String? { message }
}

/// A fixed set of physical number-row keys. Slot identity never depends on display order.
enum Slot: Int, CaseIterable, Codable, Identifiable, Sendable {
    case one = 1
    case two, three, four, five, six
    var id: Int { rawValue }
    var name: String { "Fn + \(rawValue)" }
}

struct Destination: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case app, session, meridianTab, chromeTab, file, folder, link, desktop
        var title: String {
            switch self {
            case .app: L10n.text("kind.app")
            case .session: L10n.text("kind.session")
            case .meridianTab: L10n.text("kind.meridian")
            case .chromeTab: L10n.text("kind.chrome")
            case .file: L10n.text("kind.file")
            case .folder: L10n.text("kind.folder")
            case .link: L10n.text("kind.link")
            case .desktop: L10n.text("kind.desktop")
            }
        }
    }

    let kind: Kind
    let title: String
    let value: String
    var bundleID: String?
    var alias: String?
    var tab: TabRestore?

    private var defaultLabel: String {
        kind == .desktop ? L10n.format("desktop.number", value) : title
    }

    var label: String { alias ?? defaultLabel }
    var detail: String {
        switch kind {
        case .app: return kind.title
        case .desktop: return alias == nil ? kind.title : defaultLabel
        case .session: return "\(kind.title) · \(value.suffix(8))"
        case .meridianTab, .chromeTab: return kind.title
        case .link: return URL(string: value)?.host ?? kind.title
        case .file, .folder: return (value as NSString).abbreviatingWithTildeInPath
        }
    }

    /// Aliases are local. Changing a label never edits a Codex thread.
    func named(_ text: String) -> Self {
        var edited = self
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        edited.alias = clean.isEmpty || clean == defaultLabel ? nil : clean
        return edited
    }

    static func desktop(_ number: Int) -> Self {
        let value = String(number)
        return Self(kind: .desktop, title: L10n.format("desktop.number", value), value: value)
    }

    var desktopNumber: Int? {
        guard kind == .desktop, let number = Int(value), number > 0, String(number) == value else { return nil }
        return number
    }

    /// Only a bare UUID or a navigation URL is accepted. Never construct a wake or prompt URL.
    static func sessionID(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "codex://threads/"
        var candidate = trimmed
        if trimmed.lowercased().hasPrefix(prefix) {
            candidate = String(trimmed.dropFirst(prefix.count))
            if candidate.last == "/" { candidate.removeLast() }
        }
        guard candidate.utf8.count == 36, let id = UUID(uuidString: candidate) else { return nil }
        return id.uuidString.lowercased()
    }

    static func session(_ input: String, title: String? = nil) throws -> Self {
        guard let id = sessionID(input) else { throw Issue.session }
        let clean = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return Self(kind: .session, title: clean.isEmpty ? "Codex · \(id.suffix(8))" : clean, value: id)
    }

    /// Validate before persistence as well as before dispatch.
    static func link(_ input: String) throws -> Self {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("codex:") || sessionID(text) != nil {
            return try session(text)
        }
        guard !text.isEmpty, !text.contains(where: { $0.isNewline }),
            let components = URLComponents(string: text), let scheme = components.scheme?.lowercased(),
            !["data", "javascript", "file", "vbscript", "about"].contains(scheme),
            components.user == nil, components.password == nil,
            let url = components.url, !url.isFileURL
        else { throw Issue.link }
        if scheme == "https" || scheme == "http" {
            guard let host = components.host, !host.isEmpty else { throw Issue.link }
        } else if components.host?.isEmpty != false && components.path.isEmpty {
            throw Issue.link
        }
        let title = components.host.map { $0.isEmpty ? scheme : $0 } ?? scheme
        return Self(kind: .link, title: title, value: url.absoluteString)
    }

    static func local(_ url: URL) throws -> Self {
        guard url.isFileURL else { throw Issue.file }
        let local = url.standardizedFileURL
        let fm = FileManager.default
        var directory: ObjCBool = false
        guard fm.fileExists(atPath: local.path, isDirectory: &directory) else { throw Issue.file }
        let name = fm.displayName(atPath: local.path)
        if local.pathExtension.lowercased() == "app" {
            guard let bundle = Bundle(url: local), bundle.executableURL != nil else { throw Issue.application }
            guard bundle.bundleIdentifier != AppIdentity.identifier else { throw Issue.unavailable }
            let title = name.lowercased().hasSuffix(".app") ? String(name.dropLast(4)) : name
            return Self(kind: .app, title: title, value: local.path, bundleID: bundle.bundleIdentifier)
        }
        return Self(kind: directory.boolValue ? .folder : .file, title: name, value: local.path)
    }

    var isValid: Bool {
        guard !title.isEmpty, !value.isEmpty, !value.utf8.contains(0) else { return false }
        switch kind {
        case .chromeTab: return tab != nil && tab?.space == nil && TabRestore.valid(value, tab)
        case .meridianTab: return TabRestore.valid(value, tab)
        case .desktop: return desktopNumber != nil && bundleID == nil && tab == nil
        case .session: return Self.sessionID(value) == value
        case .link: return (try? Self.link(value))?.kind == .link
        case .app:
            return value.hasPrefix("/") && value.lowercased().hasSuffix(".app") && bundleID != AppIdentity.identifier
        case .file, .folder: return value.hasPrefix("/")
        }
    }
}

enum AppIdentity {
    static let identifier =
        Bundle.main.bundleURL.pathExtension == "app"
        ? (Bundle.main.bundleIdentifier ?? defaultID) : defaultID
    private static let defaultID = "io.github.geonha-gorgeous.FnSwitch"
    static let chrome = "com.google.Chrome"
    static let meridian = "dev.meridian.browser"
    static let codex = "com.openai.codex"
}

import Foundation

enum Category: String, CaseIterable, Identifiable {
    case apps
    case sessions
    case tabs
    case chrome
    case files
    case link
    case desktops

    var title: String { L10n.text("category.\(rawValue)") }
    var id: Self { self }

    var browser: Bool { self == .tabs || self == .chrome }

    var prompt: String {
        switch self {
        case .chrome: L10n.text("search.chrome")
        case .tabs: L10n.text("search.meridian")
        case .sessions: L10n.text("search.codex")
        case .desktops: L10n.text("search.desktop")
        default: L10n.text("search.app")
        }
    }

    var empty: String {
        switch self {
        case .chrome: L10n.text("empty.chrome")
        case .tabs: L10n.text("empty.meridian")
        case .sessions: L10n.text("empty.codex")
        case .desktops: L10n.text("empty.desktop")
        default: L10n.text("empty.app")
        }
    }
    init(_ target: Destination?) {
        switch target?.kind {
        case .session: self = .sessions
        case .meridianTab: self = .tabs
        case .chromeTab: self = .chrome
        case .file, .folder: self = .files
        case .link: self = .link
        case .desktop: self = .desktops
        default: self = .apps
        }
    }
}

enum TabScope: String, CaseIterable {
    case all
    case opened
    case pinned
    case favorites

    var title: String { L10n.text("tabscope.\(rawValue)") }

    func contains(_ item: Choice) -> Bool {
        switch self {
        case .all: true
        case .opened: item.openTab
        case .pinned: item.pinned && !item.favorite
        case .favorites: item.favorite
        }
    }
}

struct Choice: Identifiable, Sendable {
    let target: Destination
    var note: String
    var pinned = false
    var keywords = ""
    var openTab = false
    var favorite = false
    var chromeWindow: ChromeTabs.Window?
    var id: String { target.value }
    var searchable: String { "\(target.title) \(target.value) \(target.bundleID ?? "") \(keywords)" }

    static func matches(
        _ options: [Choice], search: String, category: Category, scope: TabScope = .all, windowID: String = ""
    ) -> [Choice] {
        let input = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if category == .desktops, let number = Int(input) {
            return options.filter { $0.target.desktopNumber == number }
        }
        if category == .sessions, let direct = try? Destination.session(input) {
            if let found = options.first(where: { $0.id == direct.value }) { return [found] }
            return [Choice(target: direct, note: direct.value)]
        }
        var candidates = options
        if category == .tabs, scope != .all { candidates = options.filter(scope.contains) }
        if category == .chrome, !windowID.isEmpty { candidates = options.filter { $0.chromeWindow?.id == windowID } }
        guard !input.isEmpty else { return candidates }
        let words = input.split(whereSeparator: \.isWhitespace)
        return candidates.filter { option in
            words.allSatisfy { option.searchable.localizedStandardContains(String($0)) }
        }
    }
}

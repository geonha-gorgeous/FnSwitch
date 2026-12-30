import SwiftUI
import UniformTypeIdentifiers

struct TargetPicker: View {
    @ObservedObject var model: Model
    let slot: Slot
    let compact: Bool
    @State private var category: Category
    @State private var search = ""
    @State private var scope = TabScope.all
    @State private var chromeWindow = ""
    @State private var address: String
    @State private var alias: String
    @State private var options: [Choice] = []
    @State private var selected: String?
    @State private var loading = false
    @State private var fallback = false
    @State private var retry = 0
    @State private var listError: Issue?
    @FocusState private var typing: Bool
    @Environment(\.colorScheme) private var colorScheme

    init(model: Model, slot: Slot, compact: Bool) {
        self.model = model
        self.slot = slot
        self.compact = compact
        let destination = model.settings[slot]
        _category = State(initialValue: Category(destination))
        _address = State(initialValue: destination?.kind == .link ? destination?.value ?? "" : "")
        _alias = State(initialValue: destination?.kind == .link ? destination?.alias ?? "" : "")
    }

    private var results: [Choice] {
        Choice.matches(options, search: search, category: category, scope: scope, windowID: chromeWindow)
    }
    private var current: Destination? { model.settings[slot] }

    private var checkedID: String? {
        guard let current, Category(current) == category else { return nil }
        guard let prior = current.tab, category.browser else { return current.value }
        // A different run may already have assigned the same handle to a different page.
        if options.contains(where: { $0.target.tab?.run == prior.run }) { return current.value }
        guard let hash = prior.addressHash else { return nil }
        let found = options.filter { $0.target.tab?.space == prior.space && $0.target.tab?.addressHash == hash }
        return found.count == 1 ? found.first?.id : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                KeyLabel(slot: slot, zoom: min(model.zoom, 1.3))
                if !compact { Text(L10n.text("picker.choose")).font(.system(size: 20 * model.zoom, weight: .semibold)) }
                Spacer()
                Button(L10n.text("action.cancel")) { model.edit(nil) }.keyboardShortcut(.cancelAction)
            }
            if compact {
                Picker(L10n.text("picker.type"), selection: categorySelection) { categories }.pickerStyle(.menu).id(
                    colorScheme)
            } else {
                Picker(L10n.text("picker.type"), selection: categorySelection) { categories }.labelsHidden()
                    .pickerStyle(
                        .segmented
                    )
                    .controlSize(.large)
            }
            if let error = model.error {
                WarningLine(text: error, stacked: compact && model.zoom > 1.25, dismiss: { model.error = nil })
            }
            switch category {
            case .apps, .sessions, .tabs, .chrome, .desktops: searchableList
            case .files: files
            case .link: linkEditor
            }
            if current != nil {
                HStack {
                    Button {
                        model.assign(nil, to: slot)
                    } label: {
                        Label(L10n.text("action.clear"), systemImage: "minus.circle")
                            .foregroundStyle(Theme.error)
                            .frame(minHeight: 40).contentShape(Rectangle())
                    }.buttonStyle(PressStyle()).accessibilityLabel(L10n.text("action.clear.label"))
                    Spacer()
                    if !compact, let current {
                        let key =
                            current.kind == .desktop || category == .desktops ? "picker.assigned" : "picker.current"
                        Text(L10n.format(key, model.label(current))).lineLimit(1).foregroundStyle(
                            Theme.muted)
                    }
                }.font(.system(size: 13 * model.zoom))
            }
        }
        .padding(.vertical, compact ? 16 : 24)
        .padding(.horizontal, compact ? 16 : 20)
        .task(id: "\(category.rawValue)-\(retry)") { await refresh() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)) {
            _ in
            if category == .desktops { retry += 1 }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if category == .desktops { retry += 1 }
        }
        .onChange(of: search) { _, _ in selected = nil }
        .onChange(of: chromeWindow) { _, _ in
            selected = nil
            typing = true
        }
        .onChange(of: scope) { _, _ in
            selected = nil
            typing = true
        }
    }

    // Reset the previous list before SwiftUI starts the new load. A desktop snapshot is synchronous.
    private var categorySelection: Binding<Category> {
        Binding(
            get: { category },
            set: { next in
                guard category != next else { return }
                category = next
                search = ""
                scope = .all
                chromeWindow = ""
                selected = nil
                model.error = nil
                options = []
                fallback = false
                listError = nil
            })
    }

    @ViewBuilder private var categories: some View {
        ForEach(Category.allCases) { Text($0.title).tag($0) }
    }

    private var searchableList: some View {
        let matches = results
        return VStack(alignment: .leading, spacing: 12) {
            PickerSearch(
                category: category, choices: options, compact: compact, zoom: model.zoom,
                search: $search, scope: $scope, windowID: $chromeWindow, typing: $typing,
                browse: { browse(apps: true) }, refresh: { retry += 1 },
                submit: {
                    if let choice = matches.first(where: { $0.id == selected }) ?? matches.first {
                        choose(choice.target)
                    }
                })
            if fallback { Text(L10n.text("picker.fallback")).foregroundStyle(Theme.muted) }
            if let listError, matches.isEmpty {
                BrowserNotice(issue: listError, stacked: compact && model.zoom > 1.25, retry: { retry += 1 })
            } else if loading && matches.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if matches.isEmpty {
                VStack(spacing: 12) {
                    Text(search.isEmpty && scope == .all ? category.empty : L10n.text("picker.noResults"))
                    if !chromeWindow.isEmpty { Button(L10n.text("picker.allWindows")) { chromeWindow = "" } }
                    if scope != .all { Button(L10n.text("picker.allTabs")) { scope = .all } }
                    if !search.isEmpty {
                        Button(L10n.text("picker.clear")) {
                            search = ""
                            typing = true
                        }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ChoiceList(
                    choices: matches, current: checkedID, selected: $selected, zoom: model.zoom,
                    compact: compact, choose: choose)
            }
        }
        .onKeyPress(.downArrow) {
            move(1, matches)
            return .handled
        }
        .onKeyPress(.upArrow) {
            move(-1, matches)
            return .handled
        }
    }

    private func move(_ step: Int, _ matches: [Choice]) {
        guard !matches.isEmpty else { return }
        let index = matches.firstIndex { $0.id == selected } ?? 0
        selected = matches[min(max(index + step, 0), matches.count - 1)].id
    }

    private var files: some View {
        VStack(spacing: 16) {
            Image(systemName: "folder").font(.system(size: 36)).foregroundStyle(Theme.muted)
            Button(L10n.text("picker.chooseFile")) { browse(apps: false) }.buttonStyle(PressStyle(primary: true))
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var linkEditor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.text("picker.link"))
                TextField("https://", text: $address).focused($typing)
                    .onSubmit { saveLink() }.accessibilityLabel(L10n.text("picker.link"))
                Text(L10n.text("picker.name"))
                TextField(L10n.text("picker.placeholder"), text: $alias).onSubmit { saveLink() }
                Button(L10n.text("picker.save")) { saveLink() }
                    .buttonStyle(PressStyle(primary: true))
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(address.isEmpty ? 0.55 : 1).padding(.top, 4)
            }.textFieldStyle(.roundedBorder).controlSize(.large).padding(4)
        }
    }

    private func saveLink() {
        do { choose(try Destination.link(address).named(alias)) } catch { model.error = error.localizedDescription }
    }

    private func browse(apps: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = !apps
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        if apps {
            panel.allowedContentTypes = [.applicationBundle]
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
        }
        panel.prompt = L10n.text("picker.select")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { choose(try Destination.local(url)) } catch { model.error = error.localizedDescription }
    }

    private func choose(_ target: Destination) {
        do {
            _ = try model.resolve(target)
            model.assign(target, to: slot)
        } catch { model.error = error.localizedDescription }
    }

    private func refresh() async {
        typing = category != .files
        loading = true
        listError = nil
        if category == .apps {
            let load = model.applications
            let apps = await Task.detached(priority: .userInitiated) { load() }.value
            guard !Task.isCancelled else { return }
            options = apps.map {
                Choice(target: $0.destination, note: $0.running ? L10n.text("picker.running") : $0.destination.detail)
            }
        } else if category == .desktops {
            do {
                options = try model.desktops()
                if !options.contains(where: { $0.id == selected }) { selected = nil }
            } catch {
                options = []
                listError = error as? Issue ?? .desktopUnavailable
            }
        } else if category.browser {
            let load = category == .chrome ? model.chrome : model.tabs
            let result = await Task.detached(priority: .userInitiated) { Result { try load() } }.value
            guard !Task.isCancelled else { return }
            switch result {
            case .success(let choices):
                options = choices
                if !choices.contains(where: { $0.chromeWindow?.id == chromeWindow }) { chromeWindow = "" }
                if !choices.contains(where: { $0.id == selected }) { selected = nil }
            case .failure(let error):
                options = []
                listError = error as? Issue ?? (category == .chrome ? .chromeRead : .browserData)
            }
        } else if category == .sessions {
            let catalog = model.catalog
            let list = await Task.detached(priority: .userInitiated) { try? catalog.load() }.value
            guard !Task.isCancelled else { return }
            if let list {
                fallback = list.usesFallback
                model.useNames(list)
                options = list.rows.map {
                    let date = $0.updated.formatted(date: .abbreviated, time: .shortened)
                    return Choice(target: $0.destination, note: "\(date) · \($0.id.suffix(8))", pinned: $0.pinned)
                }
            } else {
                listError = .index
            }
        }
        loading = false
    }
}

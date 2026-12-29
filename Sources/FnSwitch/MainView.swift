import ServiceManagement
import SwiftUI

struct MainView: View {
    @ObservedObject var model: Model
    @FocusState private var focus: Slot?
    @State private var renaming: Slot?
    @State private var newName = ""

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 480 * model.zoom
            let inset: CGFloat = geo.size.width < 400 ? 16 : 24
            Group {
                if let slot = model.editing {
                    TargetPicker(model: model, slot: slot, compact: geo.size.width < 610 * model.zoom)
                        .id(slot.id)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        header(compact)
                            .padding(.horizontal, inset).padding(.top, 20).padding(.bottom, 16)
                        ScrollViewReader { proxy in
                            ScrollView {
                                VStack(spacing: 0) {
                                    if let message = model.error {
                                        if model.readFailed {
                                            WarningLine(
                                                text: message, stacked: compact && model.zoom > 1.25,
                                                retry: { model.reload() }
                                            ).padding(.bottom, 8)
                                        } else {
                                            WarningLine(
                                                text: message, stacked: compact && model.zoom > 1.25,
                                                dismiss: { model.error = nil }
                                            ).padding(
                                                .bottom, 8)
                                        }
                                    }
                                    ForEach(Slot.allCases) { slot in
                                        Rectangle().fill(Theme.line).frame(height: 1)
                                        ShortcutRow(model: model, slot: slot, compact: compact, focus: $focus) {
                                            newName = model.settings[slot]?.alias ?? ""
                                            renaming = slot
                                        }
                                        .id(slot)
                                        .disabled(model.readFailed)
                                    }
                                }
                                .padding(.horizontal, inset)
                            }
                            .onChange(of: focus) { _, value in
                                if let value { proxy.scrollTo(value) }
                            }
                        }
                        footer.padding(.vertical, 12).padding(.horizontal, inset).background(Theme.surface)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .foregroundStyle(Theme.ink)
        .font(.system(size: 14 * model.zoom))
        .tint(Theme.action)
        .background(Theme.paper)
        .onChange(of: model.editing) { previous, current in
            if current == nil { focus = previous }
        }
        .alert(
            L10n.text("rename.title"),
            isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
            presenting: renaming
        ) { slot in
            TextField(L10n.text("rename.default"), text: $newName)
            Button(L10n.text("action.cancel"), role: .cancel) { focus = slot }
            Button(L10n.text("action.save")) {
                if let target = model.settings[slot] { model.assign(target.named(newName), to: slot) }
                focus = slot
            }
        } message: { _ in
            Text(L10n.text("rename.hint"))
        }
    }

    private func header(_ compact: Bool) -> some View {
        let stacked = compact && (model.zoom > 1.25 || !model.conflicts.isEmpty)
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout())
        return VStack(alignment: .leading, spacing: 8) {
            layout {
                Text(L10n.text("settings.title")).font(.system(size: 22 * model.zoom, weight: .bold))
                if !stacked { Spacer() }
                HStack {
                    if !model.conflicts.isEmpty {
                        Button(L10n.text("settings.retry")) { model.register() }
                            .help(L10n.text("settings.retry.help"))
                    }
                    Toggle(isOn: Binding(get: { model.settings.enabled }, set: { model.setEnabled($0) })) {
                        Text(model.settings.enabled ? L10n.text("settings.on") : L10n.text("settings.off"))
                            .font(.system(size: 13 * model.zoom)).foregroundStyle(Theme.muted)
                    }
                    .toggleStyle(ActionSwitch()).disabled(model.readFailed)
                    .accessibilityLabel(L10n.text("settings.toggle"))
                }
            }
            if !compact {
                Text(L10n.text("settings.hint"))
                    .font(.system(size: 13 * model.zoom)).foregroundStyle(Theme.muted)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Toggle(
                L10n.text("settings.login"),
                isOn: Binding(
                    get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                    set: { model.setLogin($0) }
                )
            ).toggleStyle(ActionSwitch()).controlSize(.small)
            Spacer(minLength: 0)
            if model.loginStatus == .requiresApproval {
                Button(L10n.text("settings.loginItems")) { SMAppService.openSystemSettingsLoginItems() }
            } else if model.readFailed {
                Button(L10n.text("settings.showFile")) {
                    NSWorkspace.shared.activateFileViewerSelecting([model.file.url])
                }
            }
        }
        .font(.system(size: 13 * model.zoom))
    }
}

private struct ShortcutRow: View {
    @ObservedObject var model: Model
    let slot: Slot
    let compact: Bool
    let focus: FocusState<Slot?>.Binding
    let rename: () -> Void
    @State private var hovered = false
    @State private var receiving = false

    private var target: Destination? { model.settings[slot] }
    private var zoom: CGFloat { model.zoom }
    private var label: String { target.map { model.label($0) } ?? L10n.text("picker.choose") }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                model.edit(slot)
            } label: {
                Group {
                    if compact {
                        VStack(alignment: .leading, spacing: 8) {
                            KeyLabel(slot: slot, zoom: min(zoom, 1.4))
                            destination
                        }
                    } else {
                        HStack(spacing: 24) {
                            KeyLabel(slot: slot, zoom: zoom)
                            destination
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 8).padding(.leading, 8).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .focused(focus, equals: slot)
            .accessibilityLabel(L10n.format("row.change.label", slot.name, label))
            .accessibilityIdentifier("binding-\(slot.rawValue)")
            .help(target == nil ? L10n.text("picker.choose") : L10n.format("row.change.help", label))
            if let target {
                Button {
                    model.launch(slot)
                } label: {
                    Image(systemName: "arrow.up.right").font(.system(size: 15, weight: .medium))
                        .frame(width: 38, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(L10n.format("row.open", label)).accessibilityLabel(
                    L10n.format("row.open", slot.name))
                Menu {
                    actions(target)
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).frame(
                        width: 36, height: 36)
                }
                .buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(L10n.format("row.more", slot.name)).help(L10n.text("row.help"))
            }
        }
        .foregroundStyle(Theme.muted)
        .background(
            receiving ? Theme.selected : (hovered ? Theme.surface : Color.clear),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .onHover { hovered = $0 }
        .dropDestination(for: URL.self) { urls, _ in
            guard urls.count == 1, let url = urls.first else { return false }
            do {
                let value = try url.isFileURL ? Destination.local(url) : Destination.link(url.absoluteString)
                _ = try model.resolve(value)
                return model.assign(value, to: slot)
            } catch {
                model.error = error.localizedDescription
                return false
            }
        } isTargeted: {
            receiving = $0
        }
        .contextMenu { if let target { actions(target) } }
    }

    @ViewBuilder private var destination: some View {
        if let target {
            HStack(spacing: 12) {
                if !compact { TargetIcon(target: target) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(label).font(.system(size: 15 * zoom, weight: .medium))
                        .lineLimit(compact ? nil : 2).multilineTextAlignment(.leading)
                        .foregroundStyle(Theme.ink)
                    Text(model.conflict(slot) ?? target.detail).font(.system(size: 12 * zoom))
                        .lineLimit(compact ? nil : 1).truncationMode(.middle)
                        .foregroundStyle(model.conflict(slot) == nil ? Theme.muted : Theme.error)
                }
            }
        } else {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.system(size: 16 * zoom, weight: .medium))
                    .frame(width: compact ? 22 : 32)
                Text(L10n.text("picker.choose")).font(.system(size: 14 * zoom))
            }.foregroundStyle(Theme.muted)
        }
    }

    @ViewBuilder private func actions(_ target: Destination) -> some View {
        Button(L10n.text("row.change")) { model.edit(slot) }
        Button(L10n.text("row.rename"), action: rename)
        Menu(L10n.text("row.move")) {
            ForEach(Slot.allCases.filter { $0 != slot }) { other in
                let name =
                    model.settings[other].map { L10n.format("row.swap", other.name, model.label($0)) }
                    ?? L10n.format("row.moveTo", other.name)
                Button(name) { model.swap(slot, with: other) }
            }
        }
        Divider()
        Button(L10n.text("action.clear"), role: .destructive) { model.assign(nil, to: slot) }
    }
}

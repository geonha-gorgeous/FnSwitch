import SwiftUI

struct ChoiceList: View {
    let choices: [Choice]
    let current: String?
    @Binding var selected: String?
    let zoom: CGFloat
    let compact: Bool
    let choose: (Destination) -> Void
    @State private var hovered: String?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(choices) { item in
                        let active = (selected ?? choices.first?.id) == item.id
                        let assigned = current == item.id
                        Button {
                            choose(item.target)
                        } label: {
                            HStack(spacing: 12) {
                                if !compact { TargetIcon(target: item.target, size: 28) }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.target.title)
                                        .lineLimit(compact ? nil : 2).fixedSize(horizontal: false, vertical: true)
                                        .font(.system(size: 14 * zoom, weight: .medium))
                                    if !item.note.isEmpty {
                                        Text(item.note).font(.system(size: 12 * zoom)).foregroundStyle(Theme.muted)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Group {
                                    if item.favorite {
                                        Image(systemName: "star.fill").accessibilityLabel(L10n.text("tab.favorite"))
                                    } else if item.pinned {
                                        Image(systemName: "pin.fill").accessibilityLabel(L10n.text("tab.pinned"))
                                    }
                                    if assigned {
                                        Image(systemName: "checkmark").foregroundStyle(Theme.action)
                                            .accessibilityLabel(L10n.text("tab.assigned"))
                                    }
                                }.font(.system(size: min(16, 14 * zoom)))
                            }
                            .padding(8).frame(maxWidth: .infinity, minHeight: 50)
                            .background(
                                active ? Theme.selected : (hovered == item.id ? Theme.surface : .clear),
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .onHover { entered in
                            if entered { hovered = item.id } else if hovered == item.id { hovered = nil }
                        }
                        .help(item.target.kind == .app ? item.target.value : item.target.title)
                        .accessibilityAddTraits(assigned ? .isSelected : [])
                        .id(item.id)
                    }
                }
            }
            .onChange(of: selected) { _, value in
                if let value { proxy.scrollTo(value) }
            }
            .onChange(of: choices.first?.id) { _, value in
                if let value { proxy.scrollTo(value, anchor: .top) }
            }
        }
    }
}

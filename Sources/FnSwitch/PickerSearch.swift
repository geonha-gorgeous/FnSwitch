import SwiftUI

/// At larger text sizes the scope and refresh controls move below the search field.
struct PickerSearch: View {
    let category: Category
    let choices: [Choice]
    let compact: Bool
    let zoom: CGFloat
    @Binding var search: String
    @Binding var scope: TabScope
    @Binding var windowID: String
    @FocusState.Binding var typing: Bool
    let browse: () -> Void
    let refresh: () -> Void
    let submit: () -> Void

    private var prompt: String {
        guard compact else { return category.prompt }
        if category.browser { return L10n.text("picker.search") }
        return category == .sessions || category == .desktops ? L10n.text("picker.shortSearch") : category.prompt
    }

    var body: some View {
        let hasScope = category == .tabs || (category == .chrome && Set(choices.compactMap(\.chromeWindow)).count > 1)
        let stacked = compact && zoom > 1 && (hasScope || category == .apps)
        let layout =
            stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                TextField(prompt, text: $search)
                    .textFieldStyle(.plain).focused($typing).onSubmit(submit)
                    .accessibilityLabel(category.prompt).help(category.prompt)
                if !search.isEmpty {
                    Button {
                        search = ""
                        typing = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain).accessibilityLabel(L10n.text("picker.clear"))
                }
            }
            HStack(spacing: 8) {
                BrowserFilters(category: category, choices: choices, scope: $scope, windowID: $windowID)
                if stacked { Spacer() }
                if category == .apps {
                    Button(L10n.text("picker.browse"), action: browse)
                } else {
                    let title =
                        switch category {
                        case .desktops: L10n.text("picker.refresh.desktops")
                        case .sessions: L10n.text("picker.refresh.sessions")
                        default: L10n.text("picker.refresh.tabs")
                        }
                    Button(action: refresh) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.plain).accessibilityLabel(title).help(title)
                }
            }
        }
        .padding(12).overlay(RoundedRectangle(cornerRadius: 8).stroke(typing ? Theme.action : Theme.control))
    }
}

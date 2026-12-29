import SwiftUI

struct BrowserFilters: View {
    let category: Category
    let choices: [Choice]
    @Binding var scope: TabScope
    @Binding var windowID: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if category == .tabs {
            Picker(L10n.text("tab.scope"), selection: $scope) {
                ForEach(TabScope.allCases, id: \.self) { Text($0.title).tag($0) }
            }.pickerStyle(.menu).id(colorScheme).labelsHidden().fixedSize()
        } else if category == .chrome {
            let windows = Set(choices.compactMap(\.chromeWindow)).sorted { $0.position < $1.position }
            if windows.count > 1 {
                Picker(L10n.text("tab.window"), selection: $windowID) {
                    Text(L10n.text("tab.allWindows")).tag("")
                    ForEach(windows) { window in
                        Text(L10n.format("tab.windowNumber", String(window.position))).tag(window.id)
                    }
                }.pickerStyle(.menu).id(colorScheme).labelsHidden().fixedSize()
            }
        }
    }
}

struct BrowserNotice: View {
    let issue: Issue
    let stacked: Bool
    let retry: () -> Void
    @State private var starting = false
    @State private var launchError: String?

    var body: some View {
        ScrollView {
            if issue == .chromeStopped {
                VStack(spacing: 16) {
                    Text(launchError ?? issue.message)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Button(starting ? L10n.text("tab.starting") : L10n.text("tab.start")) {
                        starting = true
                        Task { @MainActor in
                            defer { starting = false }
                            do {
                                try await ChromeBrowser.start(activate: false)
                                retry()
                            } catch {
                                launchError = error.localizedDescription
                            }
                        }
                    }.buttonStyle(PressStyle(primary: true)).disabled(starting)
                }.padding(16).frame(maxWidth: .infinity)
            } else {
                WarningLine(text: issue.message, stacked: stacked, retry: retry)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

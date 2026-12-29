import Foundation

/// The packaged app uses the same macOS language choice as its permission prompts.
/// SwiftPM tests and the standalone Apple Events probe can also run outside an app.
enum L10n {
    private static let inApp = Bundle.main.bundleURL.pathExtension == "app"

    static let resources: Bundle = {
        #if SWIFT_PACKAGE
            if !inApp { return Bundle.module }
        #endif
        return Bundle.main
    }()

    static func preferredLanguage(_ preferences: [String]) -> String {
        Bundle.preferredLocalizations(from: ["en", "ko"], forPreferences: preferences).first ?? "en"
    }

    static let language: String = {
        if inApp, let selected = resources.preferredLocalizations.first { return selected }
        #if DEBUG
            // XCTest rejects -AppleLanguages. Keep the override out of installed app builds.
            if !inApp, let hint = ProcessInfo.processInfo.environment["FNSWITCH_TEST_LANGUAGE"] {
                return preferredLanguage([hint])
            }
        #endif
        return preferredLanguage(Locale.preferredLanguages)
    }()

    /// Load only the selected localization when running inside a test host with its own language.
    private static let strings: Bundle = {
        guard !inApp, let url = resources.url(forResource: language, withExtension: "lproj"),
            let bundle = Bundle(url: url)
        else { return resources }
        return bundle
    }()

    static func text(_ key: String) -> String {
        strings.localizedString(forKey: key, value: nil, table: nil)
    }

    /// Names, window titles and user input are values, never format strings.
    static func format(_ key: String, _ values: String...) -> String {
        String(format: text(key), arguments: values)
    }
}

import Foundation
import XCTest

@testable import FnSwitch

final class LocalizationTests: XCTestCase {
    func testPreferredLanguageUsesMacOrderAndEnglishFallback() {
        XCTAssertEqual(L10n.preferredLanguage(["ko-KR", "en-US"]), "ko")
        XCTAssertEqual(L10n.preferredLanguage(["en-AU", "ko-KR"]), "en")
        XCTAssertEqual(L10n.preferredLanguage(["fr-FR", "ko-KR", "en"]), "ko")
        XCTAssertEqual(L10n.preferredLanguage(["de-DE", "ja"]), "en")
        XCTAssertEqual(L10n.preferredLanguage([]), "en")
    }

    private func read(_ name: String, language: String) throws -> [String: String] {
        let folder = try XCTUnwrap(L10n.resources.url(forResource: language, withExtension: "lproj"))
        let data = try Data(contentsOf: folder.appending(path: name + ".strings"))
        return try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
    }

    func testTranslationsCoverEveryKeyAndArgument() throws {
        for table in ["Localizable", "InfoPlist"] {
            let en = try read(table, language: "en")
            let ko = try read(table, language: "ko")
            XCTAssertFalse(en.isEmpty)
            XCTAssertEqual(Set(en.keys), Set(ko.keys))
            for (key, english) in en {
                let korean = try XCTUnwrap(ko[key])
                XCTAssertFalse(korean.isEmpty || english.isEmpty, key)
                XCTAssertNil(english.range(of: "[가-힣]", options: .regularExpression), key)
                let pattern = /%(?:[0-9]+\$)?@/
                XCTAssertEqual(
                    english.matches(of: pattern).map { $0.output }.sorted(),
                    korean.matches(of: pattern).map { $0.output }.sorted(), key)
                if table == "Localizable" {
                    XCTAssertEqual(L10n.text(key), L10n.language == "ko" ? korean : english)
                } else {
                    XCTAssertNotNil(en["NSAppleEventsUsageDescription"])
                    XCTAssertTrue(english.contains("Google Chrome") && korean.contains("Google Chrome"))
                }
            }
        }
    }

    func testUIStringsAndNamesStaySeparate() throws {
        let ko = L10n.language == "ko"
        XCTAssertEqual(Category.chrome.title, ko ? "Chrome 탭" : "Chrome Tabs")
        XCTAssertEqual(TabScope.opened.title, ko ? "열린 탭" : "Open Tabs")
        XCTAssertEqual(L10n.text("menu.preferences"), ko ? "단축키 설정…" : "Shortcut Settings…")
        for issue in Issue.allCases {
            XCTAssertFalse(issue.message.hasPrefix("error."), issue.rawValue)
            XCTAssertEqual(issue.localizedDescription, issue.message)
        }
        let label = "검토 100% · %@"
        XCTAssertEqual(L10n.format("row.open", label), ko ? "\(label) 열기" : "Open \(label)")
        XCTAssertEqual(L10n.format("tab.windowName", "2", label), ko ? "창 2 · \(label)" : "Window 2 · \(label)")
        var settings = Settings()
        XCTAssertTrue(settings.activeSlots.isEmpty)
        settings[.four] = try Destination.session(exampleID, title: label).named("週末")
        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(Settings.self, from: encoded)
        XCTAssertEqual(settings, decoded)
        XCTAssertEqual(decoded[.four]?.title, label)
        XCTAssertEqual(decoded[.four]?.label, "週末")
    }
}

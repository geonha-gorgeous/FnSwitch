import AppKit
import XCTest

@testable import FnSwitch

@MainActor
final class RouteTests: XCTestCase {
    /// Validate an actual Launch Services handoff with a dedicated, windowless test recipient.
    func testWorkspaceHandoff() async throws {
        guard let path = ProcessInfo.processInfo.environment["FNSWITCH_TEST_RECEIVER"] else {
            throw XCTSkip("Use Tools/test.sh to build the offscreen receiver.")
        }
        let app = URL(fileURLWithPath: path, isDirectory: true)
        let bundle = try XCTUnwrap(Bundle(url: app))
        guard bundle.bundleIdentifier == "io.github.geonha-gorgeous.FnSwitch.QA.Receiver",
            bundle.infoDictionary?["LSBackgroundOnly"] as? Bool == true
        else {
            return XCTFail("The test receiver must be background only.")
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let receipt = app.deletingLastPathComponent().appending(path: "receipt.txt")
        let navigation = try XCTUnwrap(URL(string: "fnswitch-test://threads/\(exampleID)"))
        try await Route.session(navigation, app).open()
        for _ in 0..<60 where !FileManager.default.fileExists(atPath: receipt.path) {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(try String(contentsOf: receipt, encoding: .utf8), navigation.absoluteString)
        XCTAssertEqual(front, NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }
}

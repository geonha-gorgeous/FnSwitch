import AppKit
import XCTest

@testable import FnSwitch

@MainActor
final class DesktopIntegrationTests: XCTestCase {
    /// Window IDs only. No window titles, images, global shortcuts, or saved user settings.
    private func visibleWindows() -> Set<CGWindowID> {
        let windows =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return Set(
            windows.compactMap { row in
                guard row[kCGWindowLayer as String] as? Int == 0 else { return nil }
                return row[kCGWindowNumber as String] as? CGWindowID
            })
    }

    func testRoundTrip() async throws {
        guard ProcessInfo.processInfo.environment["FNSWITCH_DESKTOP_ROUNDTRIP"] == "1" else {
            throw XCTSkip("Set FNSWITCH_DESKTOP_ROUNDTRIP=1 to switch to Desktop 2 and back to Desktop 1.")
        }
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let original = try DesktopList.current()
        guard original.displayCount == 1, original.items.count >= 2, original.items[0].isCurrent else {
            throw XCTSkip("Start on Desktop 1 with one display and at least two desktops.")
        }
        let before = visibleWindows()
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let outward = try Route(.desktop(2))
        let home = try Route(.desktop(1))
        let clock = ContinuousClock()
        let start = clock.now
        var failure: Error?
        do { try await outward.open() } catch { failure = error }
        let outbound = start.duration(to: clock.now)
        try? await Task.sleep(for: .milliseconds(240))
        let away = try? DesktopList.current().items.first(where: \.isCurrent)
        let middle = visibleWindows()

        // Restore using the original Space ID even if Mission Control reordered the desktops.
        let back = clock.now
        do {
            let current = try DesktopList.current()
            if let number = current.items.first(where: { $0.id == original.items[0].id })?.number {
                let restore = number == 1 ? home : try Route(.desktop(number))
                try await restore.open()
            } else {
                throw Issue.desktopMissing
            }
        } catch {
            failure = error
            try? await home.open()
        }
        let inbound = back.duration(to: clock.now)
        try? await Task.sleep(for: .milliseconds(300))
        let restored = try DesktopList.current().items.first(where: \.isCurrent)
        let after = visibleWindows()
        let sameApp = NSWorkspace.shared.frontmostApplication?.processIdentifier == front
        print("Desktop 1 → 2 → 1, confirmed in", outbound, "and", inbound)
        print(
            "Visible window counts", before.count, middle.count, after.count,
            "original windows restored", before == after, "front restored", sameApp)
        XCTAssertNil(failure)
        XCTAssertEqual(away?.id, original.items[1].id)
        XCTAssertEqual(restored?.id, original.items[0].id)
        XCTAssertEqual(restored?.number, 1)
        XCTAssertEqual(before, after)
        XCTAssertTrue(sameApp)
        if !before.isEmpty || !middle.isEmpty { XCTAssertNotEqual(before, middle) }
    }
}

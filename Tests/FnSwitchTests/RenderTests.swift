import AppKit
import SwiftUI
import XCTest

@testable import FnSwitch

@MainActor
final class RenderTests: XCTestCase {
    /// Read the actual AppKit window frame without ordering the window on the desktop.
    private func saveWindow(_ window: NSWindow, to url: URL) throws {
        let view = try XCTUnwrap(window.contentView?.superview)
        let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            view.cacheDisplay(in: view.bounds, to: image)
        }
        // Leave a transparent gutter for the window shadow on both GitHub themes.
        let margin = 28
        let pixels = Int(image.pixelsWide) + margin * 4
        let height = Int(image.pixelsHigh) + margin * 4
        let output = try XCTUnwrap(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: output))
        NSGraphicsContext.current = context
        defer { NSGraphicsContext.restoreGraphicsState() }
        let frame = NSRect(x: margin * 2, y: margin * 2, width: image.pixelsWide, height: image.pixelsHigh)
        let mask = NSBezierPath(roundedRect: frame, xRadius: 24, yRadius: 24)
        context.cgContext.setShadow(
            offset: CGSize(width: 0, height: -10), blur: 34, color: NSColor.black.withAlphaComponent(0.22).cgColor)
        NSColor.windowBackgroundColor.setFill()
        mask.fill()
        context.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
        mask.addClip()
        image.draw(in: frame)
        NSColor.gray.withAlphaComponent(0.36).setStroke()
        mask.lineWidth = 2
        mask.stroke()
        let png = try XCTUnwrap(output.representation(using: .png, properties: [:]))
        try png.write(to: url)
    }

    /// Native AppKit rendering in a never-ordered window. No system screenshots or key events.
    func testNativeViews() async throws {
        guard let path = ProcessInfo.processInfo.environment["FNSWITCH_PREVIEWS"] else {
            throw XCTSkip("Set FNSWITCH_PREVIEWS to save offscreen native renders.")
        }
        let directory = URL(fileURLWithPath: path)
        print("Preview language", L10n.language)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let scratch = try Scratch()
        let stateFile = scratch.directory.appending(path: "chrome-state")
        let demo = Model(
            file: scratch.file, keys: TestShortcuts(), applications: { PreviewData.apps },
            tabs: { PreviewData.meridian },
            chrome: {
                let state = try? String(contentsOf: stateFile, encoding: .utf8)
                if state == "offline" { throw Issue.chromeStopped }
                if state == "denied" { throw Issue.chromeDenied }
                return PreviewData.chrome
            },
            desktops: {
                if (try? String(contentsOf: stateFile, encoding: .utf8)) == "unsupported" {
                    throw Issue.desktopUnavailable
                }
                return try PreviewData.desktops
            })
        demo.assign(try PreviewData.session, to: .one)
        demo.assign(PreviewData.meridian[1].target, to: .two)
        demo.assign(try XCTUnwrap(PreviewData.apps.first?.destination), to: .three)
        demo.assign(PreviewData.chrome[1].target, to: .four)
        demo.assign(
            try Destination.link("https://developer.apple.com/documentation/swift").named(
                L10n.language == "ko" ? "Swift 문서" : "Swift documentation"), to: .five)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 524),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "FnSwitch"
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView: MainView(model: demo))
        host.sizingOptions = []
        window.contentView = host
        func capture(_ name: String, width: Int = 620, height: Int = 524, dark: Bool = false) async throws {
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.setContentSize(NSSize(width: width, height: height))
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(360))
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            XCTAssertFalse(window.isVisible)
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            window.effectiveAppearance.performAsCurrentDrawingAppearance {
                host.cacheDisplay(in: host.bounds, to: rep)
            }
            if ["meridian-dark", "meridian-light", "chrome-dark", "chrome-light"].contains(name) {
                // At 620 pt the tab filter label is between x=476 and x=532. Check the text and
                // native control background differ after a live theme change, including on Retina.
                let scale = CGFloat(rep.pixelsWide) / 620
                var low: CGFloat = 1
                var high: CGFloat = 0
                for x in 476..<532 {
                    for y in 123..<142 {
                        let sample = rep.colorAt(x: Int(CGFloat(x) * scale), y: Int(CGFloat(y) * scale))
                        let color = try XCTUnwrap(sample?.usingColorSpace(.sRGB))
                        low = min(low, color.greenComponent)
                        high = max(high, color.greenComponent)
                    }
                }
                XCTAssertGreaterThan(high - low, 0.35, "Unreadable tab filter in \(name)")
            }
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try data.write(to: directory.appending(path: "\(name).png"))
            XCTAssertGreaterThan(data.count, 3000)
            if ["overview", "dark", "meridian-dark", "chrome-light", "desktops-light"].contains(name) {
                try saveWindow(window, to: directory.appending(path: "\(name)-window.png"))
            }
        }
        try await capture("overview")
        try await capture("dark", dark: true)
        demo.edit(.six)
        try await capture("applications")
        demo.edit(nil)
        demo.error = Issue.write.message
        try await capture("error")
        demo.error = nil
        demo.zoom = 2
        try await capture("large", width: 320, height: 980)
        demo.zoom = 1
        try await capture("narrow", width: 320, height: 725)
        demo.edit(.two)
        try await capture("meridian-light")
        try await capture("meridian-dark", dark: true)
        try await capture("meridian-compact", width: 320, height: 404)
        demo.zoom = 2
        try await capture("meridian-large", width: 320, height: 700, dark: true)
        demo.edit(nil)
        demo.zoom = 1
        demo.edit(.four)
        try await capture("chrome-light")
        try await capture("chrome-dark", dark: true)
        try await capture("chrome-compact", width: 320, height: 404)
        demo.zoom = 2
        try await capture("chrome-large", width: 320, height: 730, dark: true)
        demo.edit(nil)
        demo.zoom = 1
        try await Task.sleep(for: .milliseconds(100))
        try "offline".write(to: stateFile, atomically: true, encoding: .utf8)
        demo.edit(.four)
        try await capture("chrome-stopped")
        demo.zoom = 2
        try await capture("chrome-stopped-large", width: 320, height: 550)
        demo.zoom = 1
        demo.edit(nil)
        try await Task.sleep(for: .milliseconds(90))
        try "denied".write(to: stateFile, atomically: true, encoding: .utf8)
        demo.edit(.four)
        try await capture("chrome-denied", width: 320, height: 404, dark: true)
        demo.zoom = 2
        try await capture("chrome-denied-large", width: 320, height: 750)
        demo.zoom = 1
        demo.assign(.desktop(2), to: .six)
        try await capture("overview-desktop")
        demo.edit(.six)
        try await capture("desktops-light")
        try await capture("desktops-dark", dark: true)
        try await capture("desktops-compact", width: 320, height: 404)
        demo.zoom = 2
        try await capture("desktops-large", width: 320, height: 540, dark: true)
        demo.edit(nil)
        try await Task.sleep(for: .milliseconds(90))
        try "unsupported".write(to: stateFile, atomically: true, encoding: .utf8)
        demo.edit(.six)
        try await capture("desktops-unavailable", width: 320, height: 500, dark: true)
        XCTAssertEqual(try scratch.file.load()[.six], .desktop(2))
        XCTAssertEqual(try scratch.file.load()[.four]?.value, "24")
        XCTAssertEqual(front, NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }
}

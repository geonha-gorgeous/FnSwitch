import AppKit

// Draw original vector artwork at each macOS icon size, independent of screen scale.
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func draw(_ pixels: Int, into destination: URL) throws {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    defer { NSGraphicsContext.restoreGraphicsState() }
    let factor = CGFloat(pixels) / 1024
    let cg = NSGraphicsContext.current!.cgContext
    cg.scaleBy(x: factor, y: factor)
    let dark = NSColor(srgbRed: 33 / 255, green: 29 / 255, blue: 38 / 255, alpha: 1)
    let accent = NSColor(srgbRed: 255 / 255, green: 132 / 255, blue: 191 / 255, alpha: 1)
    dark.setFill()
    NSBezierPath(
        roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
        xRadius: 184, yRadius: 184
    ).fill()
    let text = NSAttributedString(
        string: "fn",
        attributes: [
            .font: NSFont.systemFont(ofSize: 455, weight: .bold), .foregroundColor: NSColor.white,
        ])
    text.draw(at: NSPoint(x: 193, y: 143))
    let arrow = NSBezierPath()
    arrow.lineWidth = 65
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 578, y: 749))
    arrow.line(to: NSPoint(x: 758, y: 749))
    arrow.line(to: NSPoint(x: 758, y: 569))
    arrow.move(to: NSPoint(x: 758, y: 749))
    arrow.line(to: NSPoint(x: 585, y: 576))
    accent.setStroke()
    arrow.stroke()
    guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try data.write(to: destination)
}

for dimension in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(dimension)x\(dimension)\(scale == 2 ? "@2x" : "").png"
        try autoreleasepool { try draw(dimension * scale, into: folder.appending(path: name)) }
    }
}

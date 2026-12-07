#!/usr/bin/env swift
// Renders Support/AppIcon.icns (and a 1024px PNG preview). Run from the repo root:  swift scripts/make-icon.swift
// The icon is drawn in code (no source art): a gradient squircle with a glass monitor
// showing label and value rows, matching the menu bar glyph in MenuBarIcon.swift.
import AppKit

func render(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: pixels, height: pixels)

    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let scale = CGFloat(pixels) / 1024
    context.cgContext.scaleBy(x: scale, y: scale)

    // Body: the standard macOS icon grid is an 824pt squircle centred in 1024.
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: -14)
    shadow.shadowBlurRadius = 28
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.set()
    NSColor.black.setFill()
    body.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    body.addClip()
    NSGradient(colors: [
        NSColor(red: 0.08, green: 0.14, blue: 0.40, alpha: 1),
        NSColor(red: 0.50, green: 0.18, blue: 0.58, alpha: 1),
        NSColor(red: 0.96, green: 0.52, blue: 0.34, alpha: 1)
    ])!.draw(in: body.bounds, angle: -45)
    NSGradient(colors: [NSColor.cyan.withAlphaComponent(0.45), NSColor.cyan.withAlphaComponent(0)])!
        .draw(fromCenter: NSPoint(x: 330, y: 760), radius: 0, toCenter: NSPoint(x: 330, y: 760), radius: 330, options: [])
    NSGradient(colors: [NSColor.yellow.withAlphaComponent(0.35), NSColor.yellow.withAlphaComponent(0)])!
        .draw(fromCenter: NSPoint(x: 760, y: 300), radius: 0, toCenter: NSPoint(x: 760, y: 300), radius: 300, options: [])

    // Glass monitor.
    let screen = NSBezierPath(roundedRect: NSRect(x: 212, y: 400, width: 600, height: 400), xRadius: 72, yRadius: 72)
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.38), NSColor.white.withAlphaComponent(0.12)])!
        .draw(in: screen, angle: -90)
    NSColor.white.withAlphaComponent(0.6).setStroke()
    screen.lineWidth = 6
    screen.stroke()

    // Stand.
    NSColor.white.withAlphaComponent(0.55).setFill()
    NSBezierPath(rect: NSRect(x: 472, y: 330, width: 80, height: 70)).fill()
    NSBezierPath(roundedRect: NSRect(x: 372, y: 290, width: 280, height: 44), xRadius: 22, yRadius: 22).fill()

    // Rows: label bar and value bar.
    let valueWidths: [CGFloat] = [250, 200, 270, 160]
    for (index, width) in valueWidths.enumerated() {
        let y = 690 - CGFloat(index) * 70
        NSColor.white.withAlphaComponent(0.6).setFill()
        NSBezierPath(roundedRect: NSRect(x: 280, y: y, width: 100, height: 36), xRadius: 18, yRadius: 18).fill()
        NSColor.white.withAlphaComponent(0.95).setFill()
        NSBezierPath(roundedRect: NSRect(x: 410, y: y, width: width, height: 36), xRadius: 18, yRadius: 18).fill()
    }
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let root = FileManager.default.currentDirectoryPath

// ICNS is a header plus (type, length, PNG) entries, so write it directly instead of using iconutil.
let entries: [(type: String, pixels: Int)] = [
    ("icp4", 16), ("icp5", 32), ("ic11", 32), ("ic12", 64), ("ic07", 128),
    ("ic08", 256), ("ic13", 256), ("ic09", 512), ("ic14", 512), ("ic10", 1024)
]

func bigEndian(_ value: Int) -> Data {
    withUnsafeBytes(of: UInt32(value).bigEndian) { Data($0) }
}

var cache: [Int: Data] = [:]
var body = Data()
for entry in entries {
    let png = cache[entry.pixels] ?? render(pixels: entry.pixels)
    cache[entry.pixels] = png
    body.append(entry.type.data(using: .ascii)!)
    body.append(bigEndian(png.count + 8))
    body.append(png)
}
var icns = Data("icns".utf8)
icns.append(bigEndian(body.count + 8))
icns.append(body)

try icns.write(to: URL(fileURLWithPath: "\(root)/Support/AppIcon.icns"))
try cache[1024]!.write(to: URL(fileURLWithPath: "\(root)/Support/AppIcon-1024.png"))
print("Wrote Support/AppIcon.icns (\(icns.count) bytes)")

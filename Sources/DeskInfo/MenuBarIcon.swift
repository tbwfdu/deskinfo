import AppKit

/// The menu bar glyph: a small monitor showing label and value rows, like the overlay itself.
/// Drawn in code as a template image, so macOS tints it for light, dark and tinted menu bars.
/// Outline means the desktop overlay is off; filled means it is on.
enum MenuBarIcon {
    static func image(filled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let screen = NSRect(x: 1.25, y: 5, width: 15.5, height: 11)
            let screenPath = NSBezierPath(roundedRect: screen, xRadius: 2.6, yRadius: 2.6)

            NSColor.black.setFill()
            NSColor.black.setStroke()

            if filled {
                screenPath.fill()
            } else {
                screenPath.lineWidth = 1.4
                screenPath.stroke()
            }

            // Stand.
            NSBezierPath(roundedRect: NSRect(x: 5.5, y: 1.5, width: 7, height: 1.5), xRadius: 0.75, yRadius: 0.75).fill()
            NSBezierPath(rect: NSRect(x: 8.2, y: 3, width: 1.6, height: 2)).fill()

            // Rows: a short label bar and a longer value bar. Knocked out of the fill when filled.
            if filled {
                NSGraphicsContext.current?.compositingOperation = .clear
            }
            for y in [12.2, 9.7, 7.2] as [CGFloat] {
                NSBezierPath(roundedRect: NSRect(x: 4, y: y, width: 3, height: 1.4), xRadius: 0.7, yRadius: 0.7).fill()
                NSBezierPath(roundedRect: NSRect(x: 8.5, y: y, width: 5.5, height: 1.4), xRadius: 0.7, yRadius: 0.7).fill()
            }
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "DeskInfo"
        return image
    }
}

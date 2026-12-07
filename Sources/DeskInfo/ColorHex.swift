import AppKit
import SwiftUI

extension Color {
    /// Accepts #RRGGBB or #RRGGBBAA.
    init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6 || value.count == 8, let number = UInt64(value, radix: 16) else { return nil }

        let hasAlpha = value.count == 8
        let shift: UInt64 = hasAlpha ? 8 : 0
        let red = Double((number >> (16 + shift)) & 0xFF) / 255
        let green = Double((number >> (8 + shift)) & 0xFF) / 255
        let blue = Double((number >> shift) & 0xFF) / 255
        let alpha = hasAlpha ? Double(number & 0xFF) / 255 : 1
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    var hexString: String? {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let r = Int((color.redComponent * 255).rounded())
        let g = Int((color.greenComponent * 255).rounded())
        let b = Int((color.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

import SwiftUI

// Liquid Glass (macOS 26+) with a Material fallback for macOS 13 to 15.

extension View {
    /// A glass surface behind the view.
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 20, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            self.glassEffect(Glass.regular.tint(tint), in: shape)
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.fill(tint ?? .clear))
                .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
        }
    }

    /// A quiet translucent panel with no edge ring or shadow, for grouping controls.
    func flatCard(cornerRadius: CGFloat = 20) -> some View {
        background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }

    /// `onChange` without the macOS 14 signature change.
    @ViewBuilder
    func onValueChange<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View {
        if #available(macOS 14.0, *) {
            self.onChange(of: value) { _, new in action(new) }
        } else {
            self.onChange(of: value, perform: action)
        }
    }
}

/// Soft colour behind the settings panes so the glass has something to refract.
struct GlassBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.accentColor.opacity(0.28), Color.purple.opacity(0.20), Color.teal.opacity(0.22)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Circle().fill(Color.pink.opacity(0.22)).frame(width: 320).blur(radius: 70).offset(x: 180, y: -160)
            Circle().fill(Color.blue.opacity(0.22)).frame(width: 360).blur(radius: 80).offset(x: -200, y: 200)
        }
        .ignoresSafeArea()
    }
}

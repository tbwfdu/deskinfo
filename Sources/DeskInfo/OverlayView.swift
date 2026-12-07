import SwiftUI

struct OverlayView: View {
    @ObservedObject var store: InfoStore

    var body: some View {
        InfoPanel(rows: store.rows, appearance: store.appearance)
            .padding(store.appearance.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: store.appearance.position.alignment)
    }
}

struct InfoPanel: View {
    let rows: [InfoRow]
    let appearance: Appearance

    /// nil for "automatic" (zero or less), so the frame does not constrain anything.
    private func minimum(_ value: CGFloat) -> CGFloat? { value > 0 ? value : nil }

    @ViewBuilder
    private func valueCell(_ row: InfoRow, color: Color) -> some View {
        if let chart = row.chart {
            ChartCell(spec: chart, text: row.value, appearance: appearance, textColor: color)
        } else {
            Text(row.value).roleStyle(appearance, role: .value, color: color)
        }
    }

    var body: some View {
        let valueColor = Color(hex: appearance.textColor) ?? .white
        let labelColor = Color(hex: appearance.labelColor) ?? valueColor.opacity(0.75)
        let padded = appearance.panelStyle != .none
        let inset: CGFloat = padded ? max(appearance.fontSize * 0.9, appearance.cornerRadius * 0.6) : 0

        Grid(alignment: .leading, horizontalSpacing: appearance.fontSize, verticalSpacing: appearance.lineSpacing) {
            ForEach(rows) { row in
                GridRow {
                    if let label = row.label {
                        Text(label).roleStyle(appearance, role: .label, color: labelColor)
                            .frame(minWidth: minimum(appearance.labelColumnWidth), alignment: .leading)
                        valueCell(row, color: valueColor)
                            .frame(minWidth: minimum(appearance.valueColumnWidth), maxWidth: .infinity, alignment: .leading)
                    } else if let chart = row.chart {
                        ChartCell(spec: chart, text: row.value, appearance: appearance, textColor: valueColor)
                            .gridCellColumns(2)
                    } else {
                        // A line with no label is a heading or free text, so it takes the label font.
                        Text(row.value).roleStyle(appearance, role: .label, color: valueColor).gridCellColumns(2)
                    }
                }
            }
        }
        // Minimum panel size includes the padding, so take that off before sizing the content.
        .frame(
            minWidth: minimum(appearance.panelMinWidth - 2 * inset),
            minHeight: minimum(appearance.panelMinHeight - 2 * inset),
            alignment: .topLeading
        )
        .padding(inset)
        .modifier(PanelSurface(appearance: appearance))
        .fixedSize()
    }
}

/// The panel behind the text: nothing, a dark scrim, or Liquid Glass.
struct PanelSurface: ViewModifier {
    let appearance: Appearance

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: appearance.cornerRadius, style: .continuous)
        switch appearance.panelStyle {
        case .none:
            content
        case .dark:
            content.background(shape.fill(Color.black.opacity(appearance.darkOpacity)))
        case .glass, .clearGlass:
            glass(content, shape)
        }
    }

    @ViewBuilder
    private func glass(_ content: Content, _ shape: RoundedRectangle) -> some View {
        let tint: Color? = appearance.tintStrength > 0
            ? (Color(hex: appearance.tintColor) ?? .accentColor).opacity(appearance.tintStrength)
            : nil
        if #available(macOS 26.0, *) {
            let base: Glass = appearance.panelStyle == .clearGlass ? .clear : .regular
            content.glassEffect(base.tint(tint), in: shape)
        } else {
            content
                .background(appearance.panelStyle == .clearGlass ? Material.ultraThinMaterial : Material.regularMaterial, in: shape)
                .overlay(shape.fill(tint ?? .clear))
                .overlay(shape.strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5))
        }
    }
}

/// Outlines text by stacking four zero-blur shadows. Each shadow is cast by the result of the
/// previous one, so the left/right pair and then the up/down pair build a full ring at distance
/// `width` around every glyph, without drawing the text several times.
struct TextOutline: ViewModifier {
    let color: Color
    let width: CGFloat

    func body(content: Content) -> some View {
        if width > 0 {
            content
                .shadow(color: color, radius: 0, x: width, y: 0)
                .shadow(color: color, radius: 0, x: -width, y: 0)
                .shadow(color: color, radius: 0, x: 0, y: width)
                .shadow(color: color, radius: 0, x: 0, y: -width)
        } else {
            content
        }
    }
}

enum TextRole { case label, value }

extension View {
    /// Font, colour, outline and shadow for one role. Labels and values are styled independently.
    func roleStyle(_ appearance: Appearance, role: TextRole, color: Color) -> some View {
        let isLabel = role == .label
        let outline = Color(hex: isLabel ? appearance.labelOutlineColor : appearance.outlineColor) ?? .black
        let width = isLabel ? appearance.labelOutlineWidth : appearance.outlineWidth
        let shadow = isLabel ? appearance.labelShadow : appearance.shadow
        return self
            .font(isLabel ? appearance.labelFont : appearance.valueFont)
            .foregroundStyle(color)
            .modifier(TextOutline(color: outline, width: width))
            .shadow(color: shadow ? .black.opacity(0.85) : .clear, radius: 2, x: 0, y: 1)
    }
}

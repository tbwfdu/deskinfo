import Charts
import SwiftUI

/// A chart plus its percentage, for the value column. Bars and rings are drawn with shapes;
/// the sparkline uses Swift Charts (macOS 13+).
struct ChartCell: View {
    let spec: ChartSpec
    let text: String
    let appearance: Appearance
    let textColor: Color

    private var tint: Color {
        let base = Color(hex: appearance.chartColor) ?? .green
        guard appearance.chartAlerts else { return base }
        if spec.fraction >= 0.9 { return Color(red: 1.0, green: 0.27, blue: 0.23) }
        if spec.fraction >= 0.75 { return Color(red: 1.0, green: 0.62, blue: 0.04) }
        return base
    }

    private var track: Color { textColor.opacity(0.22) }

    var body: some View {
        HStack(spacing: appearance.fontSize * 0.6) {
            switch spec.kind {
            case .bar: bar
            case .ring: ring
            case .spark: spark
            }
            Text(text)
                .roleStyle(appearance, role: .value, color: textColor)
                .monospacedDigit()
                .fixedSize()
        }
    }

    private var bar: some View {
        let width = appearance.chartWidth
        let height = appearance.chartHeight
        return ZStack(alignment: .leading) {
            Capsule().fill(track)
            Capsule().fill(tint)
                .frame(width: max(height, width * spec.fraction))
                .opacity(spec.fraction > 0 ? 1 : 0)
        }
        .frame(width: width, height: height)
        .clipShape(Capsule())
    }

    private var ring: some View {
        let diameter = appearance.chartHeight * 1.8
        let line = max(2, diameter * 0.18)
        return ZStack {
            Circle().stroke(track, lineWidth: line)
            Circle()
                .trim(from: 0, to: spec.fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(line / 2)
        .frame(width: diameter, height: diameter)
    }

    private var spark: some View {
        // x is seconds relative to now, so a short history sits at the right and the axis always
        // spans the chosen period.
        let samples = spec.history
        return Chart {
            ForEach(Array(samples.enumerated()), id: \.offset) { _, point in
                AreaMark(x: .value("Time", -point.age), y: .value("Value", point.value))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.45), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Time", -point.age), y: .value("Value", point.value))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(tint)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartYScale(domain: 0...1)
        .chartXScale(domain: -spec.window...0)
        .frame(width: appearance.chartWidth, height: appearance.chartHeight * 2.2)
        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(track.opacity(0.5)))
    }
}

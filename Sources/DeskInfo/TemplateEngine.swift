import Foundation

/// Replaces %token% placeholders. Unknown tokens are left untouched so typos are visible.
/// `\t` and `\n` escape sequences are accepted so templates survive plist and MDM consoles.
enum TemplateEngine {
    static let blockTokens = ["interfaces", "cpu_cores"]
    private static let pattern = try! NSRegularExpression(pattern: "%([A-Za-z0-9_]+)%")

    static func render(_ template: String, values: [String: String]) -> String {
        var normalised = template
            .replacingOccurrences(of: "\\t", with: "\t")
            .replacingOccurrences(of: "\\n", with: "\n")

        // Block tokens expand to several rows (one per interface or core), so they replace the whole line.
        for key in blockTokens {
            guard let block = values[key] else { continue }
            normalised = normalised.components(separatedBy: "\n")
                .map { $0.lowercased().contains("%\(key)%") ? block : $0 }
                .joined(separator: "\n")
        }
        let source = normalised as NSString
        var output = ""
        var cursor = 0

        for match in pattern.matches(in: normalised, range: NSRange(location: 0, length: source.length)) {
            output += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let key = source.substring(with: match.range(at: 1)).lowercased()
            output += values[key] ?? source.substring(with: match.range)
            cursor = match.range.location + match.range.length
        }
        output += source.substring(from: cursor)
        return output
    }
}

enum ChartKind: String, CaseIterable, Identifiable {
    case bar, ring, spark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .bar: return "Bar"
        case .ring: return "Ring"
        case .spark: return "Sparkline"
        }
    }
}

/// A chart in the value column, written in a template as %bar:cpu_usage%, %ring:...% or %spark:...%.
/// One history sample: `age` is seconds before now, `value` is 0...1.
struct ChartPoint: Equatable {
    let age: Double
    let value: Double
}

struct ChartSpec: Equatable {
    let kind: ChartKind
    let metric: String
    let fraction: Double
    let history: [ChartPoint]
    /// Length of the sparkline's time axis, in seconds.
    let window: TimeInterval
}

/// One line of rendered output. A tab splits it into label and value columns.
struct InfoRow: Identifiable, Equatable {
    let id: Int
    let label: String?
    let value: String
    var chart: ChartSpec?

    private static let chartPattern = try! NSRegularExpression(pattern: "^%(bar|ring|spark):([A-Za-z0-9_]+)%$", options: .caseInsensitive)

    /// `metrics` and `history` hold 0...1 fractions. A chart whose metric is missing stays as plain
    /// text, so a typo is visible, like an unknown token.
    static func parse(
        _ text: String,
        metrics: [String: Double] = [:],
        history: [String: [ChartPoint]] = [:],
        texts: [String: String] = [:],
        window: TimeInterval = 3600
    ) -> [InfoRow] {
        var lines = text.components(separatedBy: "\n")
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeLast()
        }
        func build(_ index: Int, label: String?, value: String) -> InfoRow {
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            let range = NSRange(trimmed.startIndex..., in: trimmed)
            guard let match = chartPattern.firstMatch(in: trimmed, range: range),
                  let kindRange = Range(match.range(at: 1), in: trimmed),
                  let metricRange = Range(match.range(at: 2), in: trimmed),
                  let kind = ChartKind(rawValue: String(trimmed[kindRange]).lowercased())
            else { return InfoRow(id: index, label: label, value: value) }
            let metric = String(trimmed[metricRange]).lowercased()
            guard let fraction = metrics[metric] else {
                // A real metric with no reading yet (network speed in the first seconds) shows a dash.
                return InfoRow(id: index, label: label, value: SystemInfo.isChartMetric(metric) ? "\u{2013}" : value)
            }
            let spec = ChartSpec(kind: kind, metric: metric, fraction: fraction, history: history[metric] ?? [], window: window)
            return InfoRow(id: index, label: label, value: texts[metric] ?? "\(Int((fraction * 100).rounded()))%", chart: spec)
        }
        return lines.enumerated().map { index, line in
            guard let tab = line.firstIndex(of: "\t") else {
                return build(index, label: nil, value: line)
            }
            let label = String(line[..<tab]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: tab)...]).trimmingCharacters(in: .whitespaces)
            return build(index, label: label, value: value)
        }
    }
}

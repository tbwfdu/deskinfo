import Foundation

/// Timestamped samples of each metric, kept for up to a day and saved to disk so sparklines
/// survive a relaunch. Fractions are 0...1; network rates are bytes per second.
final class MetricHistory {
    struct Sample: Codable {
        var time: TimeInterval
        var values: [String: Double]
    }

    static let maxAge: TimeInterval = 24 * 3600

    private(set) var samples: [Sample] = []
    private let fileURL: URL?

    init(fileURL: URL? = MetricHistory.defaultURL) {
        self.fileURL = fileURL
        load()
    }

    static var defaultURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("DeskInfo", isDirectory: true)
            .appendingPathComponent("history.json")
    }

    /// Per-core readings are shown as live bars only, so they are not kept.
    func record(_ metrics: [String: Double], at date: Date = Date()) {
        let kept = metrics.filter { !$0.key.hasPrefix("cpu_core_") }
        guard !kept.isEmpty else { return }
        samples.append(Sample(time: date.timeIntervalSince1970, values: kept))
        let cutoff = date.timeIntervalSince1970 - Self.maxAge
        if let first = samples.firstIndex(where: { $0.time >= cutoff }), first > 0 {
            samples.removeFirst(first)
        }
    }

    /// The last `window` seconds of each metric, averaged into at most `buckets` points so a long
    /// window stays light to draw.
    func series(window: TimeInterval, buckets: Int, now: Date = Date()) -> [String: [ChartPoint]] {
        let end = now.timeIntervalSince1970
        let start = end - window
        let count = max(buckets, 1)
        let width = window / Double(count)
        var sums: [String: [Double]] = [:]
        var counts: [String: [Int]] = [:]

        // Samples are in time order, so walk back from the newest and stop at the window's edge.
        for sample in samples.reversed() {
            if sample.time < start { break }
            guard sample.time <= end else { continue }
            let bucket = min(Int((sample.time - start) / width), count - 1)
            for (name, value) in sample.values {
                sums[name, default: Array(repeating: 0, count: count)][bucket] += value
                counts[name, default: Array(repeating: 0, count: count)][bucket] += 1
            }
        }
        var result: [String: [ChartPoint]] = [:]
        for (name, buckets) in sums {
            let n = counts[name]!
            result[name] = buckets.indices.compactMap { index in
                guard n[index] > 0 else { return nil }
                // Age of the bucket centre, so the newest point sits just left of "now".
                let age = window - (Double(index) + 0.5) * width
                return ChartPoint(age: max(age, 0), value: buckets[index] / Double(n[index]))
            }
        }
        return result
    }

    /// Forgets every sample and deletes the file.
    func clear() {
        samples.removeAll()
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
    }

    /// Writes the samples to disk. By default the encoding and write happen in the background, so a
    /// day of samples never stalls the UI; pass `wait: true` when quitting.
    func save(wait: Bool = false) {
        guard let fileURL else { return }
        let snapshot = samples
        let work = {
            try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: fileURL, options: .atomic) }
        }
        if wait { work() } else { Self.writeQueue.async(execute: work) }
    }

    private static let writeQueue = DispatchQueue(label: "DeskInfo.HistoryWrite", qos: .utility)

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let stored = try? JSONDecoder().decode([Sample].self, from: data) else { return }
        let cutoff = Date().timeIntervalSince1970 - Self.maxAge
        samples = stored.filter { $0.time >= cutoff }.sorted { $0.time < $1.time }
        // Drop expired samples from the file straight away, not at the next scheduled save.
        if samples.count != stored.count { save() }
    }
}

extension Notification.Name {
    /// Posted by Settings; InfoStore clears its metric history in response.
    static let clearMetricHistory = Notification.Name("DeskInfo.clearMetricHistory")
}

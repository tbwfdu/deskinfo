import AppKit
import Combine
import Network

/// Owns the refresh cycles. Two timers run side by side:
/// - slow (`refreshInterval`): names, addresses, storage size, time. Also triggered by network
///   changes, wake, session switch and settings edits.
/// - live (`liveRefreshInterval`): CPU, memory, load, swap, network speed and the charts.
@MainActor
final class InfoStore: ObservableObject {
    @Published private(set) var rows: [InfoRow] = []
    @Published private(set) var appearance = Appearance()
    @Published private(set) var headline: String?
    private(set) var plainText = ""

    private var timer: Timer?
    private var timerInterval: TimeInterval = 0
    private var liveTimer: Timer?
    private var liveTimerInterval: TimeInterval = 0
    private var pendingRefresh: Task<Void, Never>?
    private let pathMonitor = NWPathMonitor()
    private var observers: [NSObjectProtocol] = []
    private var started = false

    // What the rows are built from.
    private var template = ""
    private var customFields: [String: String] = [:]
    private var staticValues: [String: String] = [:]
    private var liveValues: [String: String] = [:]
    private var lastAppearance = Appearance()

    /// Timestamped samples for sparklines, saved to disk. Live ticks can be as fast as every second,
    /// so they are averaged and recorded once per `historyInterval`.
    private let history = MetricHistory()
    private let historyInterval: TimeInterval = 10
    private var lastRecorded = Date()
    private var lastSave = Date()
    private var pending: [String: (sum: Double, count: Int)] = [:]
    private var cachedSeries: [String: [ChartPoint]] = [:]
    private var cachedWindow: TimeInterval = 0
    private var seriesDirty = true

    func start() {
        guard !started else { return }
        started = true

        observers.append(NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.scheduleRefresh(after: 0.3) }
        })

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.scheduleRefresh(after: 3) }
            })
        }

        // Addresses take a moment to settle after a path change, so debounce.
        pathMonitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in self?.scheduleRefresh(after: 2) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "DeskInfo.NetworkPath"))

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.history.save(wait: true) }
        })

        observers.append(NotificationCenter.default.addObserver(
            forName: .clearMetricHistory, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.history.clear()
                self?.pending = [:]
                self?.seriesDirty = true
                self?.rebuildRows()
            }
        })

        // The first network sample is only a baseline; a second one a moment later gives a rate.
        NetworkRate.shared.sample()
        refresh()
        liveTick()
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self?.liveTick()
        }
    }

    /// The slow refresh. Also re-reads settings and re-arms both timers.
    func refresh() {
        pendingRefresh?.cancel()
        pendingRefresh = nil

        template = AppSettings.template
        customFields = AppSettings.customFields
        let newAppearance = Appearance.current()
        updateTimer(interval: AppSettings.refreshInterval)
        updateLiveTimer(interval: AppSettings.liveRefreshInterval)

        Task.detached(priority: .utility) { [weak self] in
            let values = SystemInfo.collectStatic()
            await self?.applyStatic(values, appearance: newAppearance)
        }
    }

    func scheduleRefresh(after delay: TimeInterval) {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    func copyToPasteboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(plainText, forType: .string)
    }

    private func liveTick() {
        Task.detached(priority: .utility) { [weak self] in
            let values = SystemInfo.collectLive()
            await self?.applyLive(values)
        }
    }

    private func applyStatic(_ values: [String: String], appearance: Appearance) {
        staticValues = values
        lastAppearance = appearance
        if appearance != self.appearance { self.appearance = appearance }
        headline = [values["computer_name"], values["primary_ip"]]
            .compactMap { $0 }
            .filter { $0 != SystemInfo.unavailable }
            .joined(separator: " | ")
        rebuildRows()
    }

    private func applyLive(_ values: [String: String]) {
        liveValues = values
        accumulate(SystemInfo.metrics(from: values))
        rebuildRows()
    }

    /// Averages live ticks into one history sample per `historyInterval`.
    private func accumulate(_ metrics: [String: Double]) {
        for (name, value) in metrics {
            let entry = pending[name] ?? (0, 0)
            pending[name] = (entry.sum + value, entry.count + 1)
        }
        let now = Date()
        guard now.timeIntervalSince(lastRecorded) >= historyInterval - 0.5 else { return }
        lastRecorded = now
        history.record(pending.mapValues { $0.sum / Double($0.count) }, at: now)
        pending = [:]
        seriesDirty = true
        if now.timeIntervalSince(lastSave) > 300 {
            lastSave = now
            history.save()
        }
    }

    /// Renders the template against the latest values and history. Cheap, so every live tick does it.
    private func rebuildRows() {
        // Wait for both halves so the first frame does not show raw %tokens%.
        guard !staticValues.isEmpty, !liveValues.isEmpty else { return }

        var values = staticValues.merging(liveValues) { _, live in live }
        for (key, value) in customFields { values[key.lowercased()] = value }
        let text = TemplateEngine.render(template, values: values)

        let window = TimeInterval(lastAppearance.chartHistoryMinutes) * 60
        if seriesDirty || window != cachedWindow {
            cachedSeries = history.series(window: window, buckets: 120)
            cachedWindow = window
            seriesDirty = false
        }
        let inputs = SystemInfo.chartInputs(raw: SystemInfo.metrics(from: liveValues), series: cachedSeries)
        let rows = InfoRow.parse(text, metrics: inputs.fractions, history: inputs.series, texts: inputs.texts, window: window)
        if rows != self.rows { self.rows = rows }
        plainText = rows
            .map { row in row.label.map { "\($0): \(row.value)" } ?? row.value }
            .joined(separator: "\n")
    }

    private func updateTimer(interval: TimeInterval) {
        let clamped = max(5, interval)
        guard timer == nil || clamped != timerInterval else { return }
        timer?.invalidate()
        timerInterval = clamped
        timer = Timer.scheduledTimer(withTimeInterval: clamped, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer?.tolerance = clamped * 0.1
    }

    private func updateLiveTimer(interval: TimeInterval) {
        guard liveTimer == nil || interval != liveTimerInterval else { return }
        liveTimer?.invalidate()
        liveTimerInterval = interval
        liveTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.liveTick() }
        }
        // Generous tolerance lets macOS coalesce wake-ups, which is most of the energy saving.
        liveTimer?.tolerance = interval * 0.2
    }
}

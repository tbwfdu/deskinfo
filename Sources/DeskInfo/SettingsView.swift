import AppKit
import SwiftUI

/// One radius family: cards share an outer radius, controls inside them share a smaller one.
private enum Metrics {
    static let card: CGFloat = 22
    static let inner: CGFloat = 12
}

/// Source list on the left (Liquid Glass on macOS 26), a live preview and glass cards on the right.
struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable, Hashable {
        case content = "Content"
        case appearance = "Appearance"
        case general = "General"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .content: return "list.bullet.rectangle"
            case .appearance: return "paintbrush.pointed"
            case .general: return "gearshape"
            }
        }
    }

    @StateObject private var editor = FieldEditor()
    @State private var page: Page = .content

    var body: some View {
        ZStack {
            GlassBackdrop()
            HStack(alignment: .top, spacing: 0) {
                sidebar
                    .padding(.leading, 20)
                    .padding(.bottom, 20)
                Group {
                    switch page {
                    case .content: ContentPage(editor: editor)
                    case .appearance: AppearancePage(editor: editor)
                    case .general: GeneralPage(editor: editor)
                    }
                }
            }
            // The transparent title bar already insets content below the window buttons.
            .padding(.top, 4)
        }
        .frame(minWidth: 780, minHeight: 600)
    }

    /// A floating glass source list, drawn here so it is glass on every supported macOS.
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Page.allCases) { item in
                Button { page = item } label: {
                    Label(item.rawValue, systemImage: item.icon)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background {
                    if page == item {
                        RoundedRectangle(cornerRadius: Metrics.inner, style: .continuous)
                            .fill(Color.accentColor.opacity(0.28))
                    }
                }
            }
            Spacer()
        }
        .padding(10)
        .frame(width: 190)
        .frame(maxHeight: .infinity)
        .glassCard(cornerRadius: Metrics.card)
    }
}

// MARK: - Editing model

/// Holds the editable rows and writes them (and the derived template) on every change.
@MainActor
final class FieldEditor: ObservableObject {
    @Published var rows: [FieldRow] {
        didSet { FieldLayout.save(rows) }
    }

    init() {
        rows = FieldLayout.load()
    }

    func reload() {
        rows = FieldLayout.load()
    }
}

// MARK: - Content

private struct ContentPage: View {
    @ObservedObject var editor: FieldEditor
    @State private var showTemplate = false
    @State private var showInterfaces = false

    private var forced: Bool { AppSettings.isForced(AppSettings.Key.template) }

    var body: some View {
        VStack(spacing: 14) {
            PreviewPane(rows: editor.rows)

            Group {
                VStack(spacing: 10) {
                    toolbar
                    list
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(SystemInfo.tokens, id: \.name) { token in
                    Button(token.description) { editor.rows.append(FieldLayout.row(forToken: token.name)) }
                }
                Divider()
                ChartMenuItems { kind, metric in editor.rows.append(FieldLayout.chartRow(kind, metric: metric)) }
                let custom = AppSettings.customFields.keys.sorted()
                if !custom.isEmpty {
                    Divider()
                    ForEach(custom, id: \.self) { key in
                        Button("Custom: \(key)") { editor.rows.append(FieldLayout.row(forToken: key)) }
                    }
                }
            } label: {
                Label("Add Field", systemImage: "plus")
            }
            .menuStyle(.button)
            .glassButton()
            .fixedSize()

            Button { editor.rows.append(FieldRow(label: "", value: "Heading")) } label: {
                Label("Text", systemImage: "textformat")
            }
            .glassButton()

            Button { editor.rows.append(FieldRow()) } label: {
                Label("Blank Line", systemImage: "arrow.down.to.line")
            }
            .glassButton()

            Button { showInterfaces.toggle() } label: {
                Label("Network", systemImage: "network")
            }
            .glassButton()
            .popover(isPresented: $showInterfaces, arrowEdge: .bottom) { InterfacesEditor() }

            Spacer()

            Button { showTemplate.toggle() } label: {
                Label("Template", systemImage: "curlybraces")
            }
            .glassButton()
            .popover(isPresented: $showTemplate, arrowEdge: .bottom) { TemplatePopover(rows: editor.rows) }
        }
        .disabled(forced)
    }

    private var list: some View {
        Group {
            if forced {
                Label("The template is managed by your organisation.", systemImage: "building.2")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if editor.rows.isEmpty {
                Text("No fields. Use Add Field to start.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach($editor.rows) { $row in
                        FieldRowEditor(row: $row, onConfigure: { showInterfaces = true }) {
                            editor.rows.removeAll { $0.id == row.id }
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                    .onMove { editor.rows.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { editor.rows.remove(atOffsets: $0) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(ScrollerStyle())
            }
        }
        .padding(6)
        .flatCard(cornerRadius: Metrics.card)
    }
}

private struct FieldRowEditor: View {
    @Binding var row: FieldRow
    /// Shown on a %interfaces% row, to open the interface chooser. Declared before `onDelete`
    /// so a trailing closure still binds to `onDelete`.
    var onConfigure: (() -> Void)?
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.tertiary)
                .help("Drag to reorder")
            Toggle("Show", isOn: $row.enabled)
                .labelsHidden()
                .toggleStyle(.checkbox)
                .help("Show or hide this line")
            TextField("Label", text: $row.label)
                .textFieldStyle(.roundedBorder)
                .frame(width: 140)
            TextField("Value, for example %user%", text: $row.value)
                .textFieldStyle(.roundedBorder)
            Menu {
                ForEach(SystemInfo.tokens, id: \.name) { token in
                    Button(token.description) { row.value += "%\(token.name)%" }
                }
                Divider()
                ChartMenuItems { kind, metric in row.value = "%\(kind.rawValue):\(metric)%" }
            } label: {
                Image(systemName: "curlybraces")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Insert a token")
            if row.value.lowercased().contains("%interfaces%"), let onConfigure {
                Button(action: onConfigure) { Image(systemName: "network") }
                    .buttonStyle(.borderless)
                    .help("Choose interfaces and labels")
            }
            Button(action: onDelete) { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .help("Remove this line")
        }
        .opacity(row.enabled ? 1 : 0.5)
        .padding(.vertical, 2)
    }
}

/// Which interfaces the %interfaces% field lists, and what each row is called.
private struct InterfacesEditor: View {
    private typealias K = AppSettings.Key

    @State private var detected: [SystemInfo.NetworkInterface] = []
    @State private var tick = 0

    private var forced: Bool {
        AppSettings.isForced(K.interfaces) || AppSettings.isForced(K.interfaceLabels)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Network interfaces").font(.headline)
            Text("Pick the interfaces the Network interfaces field lists and name each one. The selection also limits %ip%, %ip_detail% and %ipv6%.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if forced {
                Label("Managed by your organisation.", systemImage: "building.2")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if detected.isEmpty {
                Text("No active interfaces found.").foregroundStyle(.secondary)
            }
            ForEach(detected) { item in
                HStack(spacing: 10) {
                    Toggle("Show \(item.displayName)", isOn: shownBinding(item.bsd))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.displayName)
                        Text((item.ipv4 + item.ipv6).joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    TextField("Label", text: labelBinding(item.bsd), prompt: Text("\(item.displayName):"))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                }
            }
            HStack(spacing: 12) {
                Button("Show All") {
                    UserDefaults.standard.removeObject(forKey: K.interfaces)
                    tick += 1
                }
                Button("Reset Labels") {
                    UserDefaults.standard.removeObject(forKey: K.interfaceLabels)
                    tick += 1
                }
                Spacer()
                Button("Rescan") { Task { await rescan() } }
            }
            .glassButton()
        }
        .padding(16)
        .frame(width: 560)
        .disabled(forced)
        .task { await rescan() }
    }

    private func rescan() async {
        detected = await Task.detached(priority: .utility) { SystemInfo.networkInterfaces() }.value
    }

    private func shownBinding(_ bsd: String) -> Binding<Bool> {
        Binding(
            get: {
                _ = tick
                return AppSettings.interfaceFilter?.contains(bsd) ?? true
            },
            set: { on in
                let everything = Set(detected.map(\.bsd))
                var selected = AppSettings.interfaceFilter ?? everything
                if on { selected.insert(bsd) } else { selected.remove(bsd) }
                if selected.isSuperset(of: everything) {
                    UserDefaults.standard.removeObject(forKey: K.interfaces)
                } else {
                    UserDefaults.standard.set(selected.sorted(), forKey: K.interfaces)
                }
                tick += 1
            }
        )
    }

    private func labelBinding(_ bsd: String) -> Binding<String> {
        Binding(
            get: {
                _ = tick
                return AppSettings.interfaceLabels[bsd] ?? ""
            },
            set: { text in
                var labels = AppSettings.interfaceLabels
                if text.trimmingCharacters(in: .whitespaces).isEmpty {
                    labels.removeValue(forKey: bsd)
                } else {
                    labels[bsd] = text
                }
                UserDefaults.standard.set(labels, forKey: K.interfaceLabels)
                tick += 1
            }
        )
    }
}

private struct TemplatePopover: View {
    let rows: [FieldRow]

    var body: some View {
        let text = FieldLayout.serialize(rows).replacingOccurrences(of: "\t", with: "\\t")
        VStack(alignment: .leading, spacing: 10) {
            Text("Template").font(.headline)
            Text("Paste this into the `template` key of your MDM profile.")
                .font(.caption)
                .foregroundStyle(.secondary)
            ScrollView {
                Text(verbatim: text.replacingOccurrences(of: "\n", with: "\\n\n"))
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 160)
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(FieldLayout.serialize(rows), forType: .string)
            }
            .glassButton()
        }
        .padding(16)
        .frame(width: 380)
    }
}

// MARK: - Appearance

private struct AppearancePage: View {
    private typealias K = AppSettings.Key

    @ObservedObject var editor: FieldEditor

    @AppStorage(K.fontName) private var fontName = "Menlo"
    @AppStorage(K.fontSize) private var fontSize = 13.0
    @AppStorage(K.fontWeight) private var fontWeight = TextWeight.regular.rawValue
    @AppStorage(K.labelFontName) private var labelFontName = ""
    @AppStorage(K.labelFontWeight) private var labelFontWeight = ""
    @AppStorage(K.labelFontSize) private var labelFontSize = 0.0
    @AppStorage(K.labelShadow) private var labelShadow = true
    @AppStorage(K.labelOutlineColor) private var labelOutlineColor = "#000000"
    @AppStorage(K.labelOutlineWidth) private var labelOutlineWidth = 0.0
    @AppStorage(K.lineSpacing) private var lineSpacing = 3.0
    @AppStorage(K.textColor) private var textColor = "#FFFFFF"
    @AppStorage(K.labelColor) private var labelColor = "#BBBBBB"
    @AppStorage(K.shadow) private var shadow = true
    @AppStorage(K.outlineColor) private var outlineColor = "#000000"
    @AppStorage(K.outlineWidth) private var outlineWidth = 0.0
    @AppStorage(K.panelStyle) private var panelStyle = ""
    @AppStorage(K.tintColor) private var tintColor = "#000000"
    @AppStorage(K.tintStrength) private var tintStrength = 0.35
    @AppStorage(K.backgroundOpacity) private var darkOpacity = 0.35
    @AppStorage(K.cornerRadius) private var cornerRadius = 18.0
    @AppStorage(K.position) private var position = OverlayPosition.topRight.rawValue
    @AppStorage(K.margin) private var margin = 24.0
    @AppStorage(K.panelMinWidth) private var panelMinWidth = 0.0
    @AppStorage(K.panelMinHeight) private var panelMinHeight = 0.0
    @AppStorage(K.labelColumnWidth) private var labelColumnWidth = 0.0
    @AppStorage(K.valueColumnWidth) private var valueColumnWidth = 0.0
    @AppStorage(K.chartColor) private var chartColor = "#32D74B"
    @AppStorage(K.chartWidth) private var chartWidth = 120.0
    @AppStorage(K.chartHeight) private var chartHeight = 12.0
    @AppStorage(K.chartAlerts) private var chartAlerts = true
    @AppStorage(K.chartHistory) private var chartHistory = 60
    @State private var historyCleared = false

    private static let families = NSFontManager.shared.availableFontFamilies

    /// The style actually in effect, which can come from a legacy profile that has no panelStyle.
    private var effectiveStyle: PanelStyle { Appearance.current().panelStyle }

    var body: some View {
        VStack(spacing: 14) {
            PreviewPane(rows: editor.rows)

            ScrollView {
                Group {
                    VStack(spacing: 14) {
                        labelCard
                        valueCard
                        chartCard
                        panelCard
                        sizeCard
                        placementCard
                    }
                    .padding(.bottom, 4)
                }
            }
            .background(ScrollerStyle())
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    private var labelCard: some View {
        SettingsCard("Labels and headings", icon: "tag") {
            SettingsRow("Font") {
                let families = labelFontName.isEmpty || Self.families.contains(labelFontName)
                    ? Self.families : [labelFontName] + Self.families
                Picker("Label font", selection: $labelFontName) {
                    Text("Same as values").tag("")
                    Divider()
                    ForEach(families, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(maxWidth: 280)
                .managed(K.labelFontName)
            }
            SettingsRow("Weight") {
                Picker("Label weight", selection: $labelFontWeight) {
                    Text("Same").tag("")
                    ForEach(TextWeight.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .managed(K.labelFontWeight)
            }
            SettingsRow("Size") {
                Slider(value: Binding(
                    get: { labelFontSize },
                    set: { labelFontSize = $0 < 8 ? 0 : $0.rounded() }
                ), in: 0...48)
                    .managed(K.labelFontSize)
                Text(labelFontSize == 0 ? "Same" : "\(Int(labelFontSize)) pt")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }
            SettingsRow("Colour") {
                ColorPicker("Label colour", selection: colorBinding($labelColor), supportsOpacity: false)
                    .labelsHidden()
                    .managed(K.labelColor)
                Toggle("Shadow", isOn: $labelShadow).managed(K.labelShadow)
            }
            OutlineRow(color: $labelOutlineColor, width: $labelOutlineWidth,
                       colorKey: K.labelOutlineColor, widthKey: K.labelOutlineWidth)
        }
    }

    private var valueCard: some View {
        SettingsCard("Values", icon: "textformat") {
            SettingsRow("Font") {
                let families = Self.families.contains(fontName) ? Self.families : [fontName] + Self.families
                Picker("Font", selection: $fontName) {
                    ForEach(families, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(maxWidth: 280)
                .managed(K.fontName)
            }
            SettingsRow("Weight") {
                Picker("Weight", selection: $fontWeight) {
                    ForEach(TextWeight.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .managed(K.fontWeight)
            }
            SliderRow(title: "Size", value: $fontSize, range: 8...48, step: 1, unit: "pt")
                .managed(K.fontSize)
            SettingsRow("Colour") {
                ColorPicker("Value colour", selection: colorBinding($textColor), supportsOpacity: false)
                    .labelsHidden()
                    .managed(K.textColor)
                Toggle("Shadow", isOn: $shadow).managed(K.shadow)
            }
            OutlineRow(color: $outlineColor, width: $outlineWidth,
                       colorKey: K.outlineColor, widthKey: K.outlineWidth)
        }
    }

    private var chartCard: some View {
        SettingsCard("Charts", icon: "chart.xyaxis.line") {
            SettingsRow("Colour") {
                ColorPicker("Chart colour", selection: colorBinding($chartColor), supportsOpacity: false)
                    .labelsHidden()
                    .managed(K.chartColor)
                Toggle("Warn when busy", isOn: $chartAlerts)
                    .managed(K.chartAlerts)
                Spacer(minLength: 0)
            }
            SettingsRow("History") {
                Picker("Sparkline period", selection: $chartHistory) {
                    Text("5 min").tag(5)
                    Text("15 min").tag(15)
                    Text("1 hour").tag(60)
                    Text("6 hours").tag(360)
                    Text("24 hours").tag(1440)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .managed(K.chartHistory)
            }
            SliderRow(title: "Width", value: $chartWidth, range: 40...400, step: 10, unit: "pt")
                .managed(K.chartWidth)
            SliderRow(title: "Height", value: $chartHeight, range: 4...40, step: 1, unit: "pt")
                .managed(K.chartHeight)
            SettingsRow("Saved data") {
                Button("Clear History") {
                    NotificationCenter.default.post(name: .clearMetricHistory, object: nil)
                    historyCleared = true
                    Task {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        historyCleared = false
                    }
                }
                .glassButton()
                .disabled(historyCleared)
                Text(historyCleared ? "Cleared. Sparklines start again." : "Deletes the saved samples for every sparkline.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            Text("Add charts from Add Field, or use %bar:cpu_usage%, %ring:memory_used_percent% or %spark:cpu_usage% as a value. Sparklines sample every 10 seconds, show the chosen period, and keep a day of history on disk. Network charts scale to the busiest point in the period. Amber above 75%, red above 90%.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var panelCard: some View {
        SettingsCard("Panel", icon: "square.on.square.dashed") {
            SettingsRow("Style") {
                Picker("Style", selection: styleBinding) {
                    ForEach(PanelStyle.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .managed(K.panelStyle)
            }

            if effectiveStyle == .glass || effectiveStyle == .clearGlass {
                SettingsRow("Tint") {
                    ColorPicker("Tint", selection: colorBinding($tintColor), supportsOpacity: false)
                        .labelsHidden()
                        .managed(K.tintColor)
                    Slider(value: $tintStrength, in: 0...0.8)
                        .managed(K.tintStrength)
                    Text("\(Int((tintStrength * 100).rounded()))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
                if #unavailable(macOS 26.0) {
                    Text("Liquid Glass needs macOS 26. This Mac shows a frosted material instead.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if effectiveStyle == .dark {
                SliderRow(title: "Opacity", value: $darkOpacity, range: 0.05...0.9, step: 0.05, percent: true)
                    .managed(K.backgroundOpacity)
            }
            if effectiveStyle != .none {
                SliderRow(title: "Corner radius", value: $cornerRadius, range: 0...40, step: 1, unit: "pt")
                    .managed(K.cornerRadius)
            }
        }
    }

    private var sizeCard: some View {
        SettingsCard("Size", icon: "arrow.up.left.and.arrow.down.right") {
            SliderRow(title: "Min width", value: $panelMinWidth, range: 0...800, step: 10, unit: "pt", zeroLabel: "Auto")
                .managed(K.panelMinWidth)
            SliderRow(title: "Min height", value: $panelMinHeight, range: 0...800, step: 10, unit: "pt", zeroLabel: "Auto")
                .managed(K.panelMinHeight)
            SliderRow(title: "Label column", value: $labelColumnWidth, range: 0...400, step: 5, unit: "pt", zeroLabel: "Auto")
                .managed(K.labelColumnWidth)
            SliderRow(title: "Value column", value: $valueColumnWidth, range: 0...600, step: 5, unit: "pt", zeroLabel: "Auto")
                .managed(K.valueColumnWidth)
            Text("Minimums only: the panel and columns still grow to fit longer text. A wider panel gives its extra room to the value column.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var placementCard: some View {
        SettingsCard("Placement", icon: "rectangle.inset.topright.filled") {
            SettingsRow("Position") {
                PositionPicker(selection: $position)
                    .managed(K.position)
            }
            SliderRow(title: "Margin", value: $margin, range: 0...200, step: 4, unit: "pt")
                .managed(K.margin)
            SliderRow(title: "Line spacing", value: $lineSpacing, range: 0...20, step: 1, unit: "pt")
                .managed(K.lineSpacing)
        }
    }

    private var styleBinding: Binding<PanelStyle> {
        Binding(
            get: { effectiveStyle },
            set: { panelStyle = $0.rawValue }
        )
    }
}

// MARK: - General

private struct GeneralPage: View {
    private typealias K = AppSettings.Key

    @ObservedObject var editor: FieldEditor

    @AppStorage(K.screens) private var screens = ScreenMode.all.rawValue
    @AppStorage(K.refreshInterval) private var refreshInterval = 60.0
    @AppStorage(K.liveRefreshInterval) private var liveRefreshInterval = 5.0
    @AppStorage(K.overlayVisible) private var overlayVisible = true
    @AppStorage(K.showMenuBarIcon) private var showMenuBarIcon = true
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var confirmReset = false

    private var anyForced: Bool {
        (K.userEditable + [K.launchAtLogin, K.showMenuBarIcon]).contains(where: AppSettings.isForced)
    }

    var body: some View {
        ScrollView {
            Group {
                VStack(spacing: 14) {
                    if anyForced {
                        Label("Some settings are managed by your organisation.", systemImage: "building.2")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .flatCard(cornerRadius: Metrics.card)
                    }

                    SettingsCard("Desktop", icon: "display") {
                        SettingsRow("Overlay") {
                            Toggle("Show info on the desktop", isOn: $overlayVisible).managed(K.overlayVisible)
                        }
                        SettingsRow("Show on") {
                            Picker("Show on", selection: $screens) {
                                ForEach(ScreenMode.allCases) { Text($0.label).tag($0.rawValue) }
                            }
                            .labelsHidden()
                            .fixedSize()
                            .managed(K.screens)
                        }
                        SettingsRow("Live values") {
                            Picker("Live values every", selection: $liveRefreshInterval) {
                                Text("Every second").tag(1.0)
                                Text("Every 2 seconds").tag(2.0)
                                Text("Every 5 seconds").tag(5.0)
                                Text("Every 10 seconds").tag(10.0)
                                Text("Every 30 seconds").tag(30.0)
                            }
                            .labelsHidden()
                            .fixedSize()
                            .managed(K.liveRefreshInterval)
                            Text("CPU, memory, load, swap, network speed and charts")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        SettingsRow("Other values") {
                            Picker("Refresh every", selection: $refreshInterval) {
                                Text("Every 15 seconds").tag(15.0)
                                Text("Every 30 seconds").tag(30.0)
                                Text("Every minute").tag(60.0)
                                Text("Every 5 minutes").tag(300.0)
                                Text("Every 15 minutes").tag(900.0)
                            }
                            .labelsHidden()
                            .fixedSize()
                            .managed(K.refreshInterval)
                        }
                    }

                    SettingsCard("App", icon: "menubar.rectangle") {
                        SettingsRow("Menu bar") {
                            Toggle("Show icon in the menu bar", isOn: $showMenuBarIcon)
                                .managed(K.showMenuBarIcon)
                        }
                        if !showMenuBarIcon {
                            Text("Open DeskInfo again from Finder or Spotlight to get back to these settings.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        SettingsRow("Startup") {
                            Toggle("Launch at login", isOn: $launchAtLogin)
                                .onValueChange(of: launchAtLogin) { LoginItem.setEnabled($0) }
                                .disabled(!LoginItem.isAvailable || AppSettings.isForced(K.launchAtLogin))
                        }
                    }

                    SettingsCard("Reset", icon: "arrow.counterclockwise") {
                        Button("Reset Content and Appearance…") { confirmReset = true }
                            .glassButton()
                            .confirmationDialog(
                                "Reset all fields and styling to the defaults?",
                                isPresented: $confirmReset
                            ) {
                                Button("Reset", role: .destructive) { reset() }
                            }
                        Text("Settings managed by your organisation are not changed.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
        .background(ScrollerStyle())
    }

    private func reset() {
        NotificationCenter.default.post(name: .clearMetricHistory, object: nil)
        for key in K.userEditable + [K.fields] where !AppSettings.isForced(key) {
            UserDefaults.standard.removeObject(forKey: key)
        }
        editor.reload()
    }
}

// MARK: - Preview

private struct PanelSizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

/// A miniature desktop showing the overlay as it will render, using this Mac's real values.
/// The panel shrinks as needed so it always fits, margin included.
private struct PreviewPane: View {
    let rows: [FieldRow]

    @State private var values: [String: String] = [:]
    @State private var tick = 0
    @State private var panelSize: CGSize = .zero

    private let height: CGFloat = 210
    private let maxScale: CGFloat = 0.62

    /// The preview has no real history, so it fakes a gentle wave around each current value.
    private static func previewInputs(values: [String: String], window: TimeInterval) -> ChartInputs {
        let raw = SystemInfo.metrics(from: values)
        var waves: [String: [ChartPoint]] = [:]
        for (name, base) in raw {
            let isRate = SystemInfo.rateMetrics.contains(name)
            waves[name] = (0..<30).map { index in
                let value = base * (1 + 0.3 * sin(Double(index) / 3))
                return ChartPoint(
                    age: window * (1 - (Double(index) + 0.5) / 30),
                    value: isRate ? max(value, 0) : min(max(value, 0), 1))
            }
        }
        return SystemInfo.chartInputs(raw: raw, series: waves)
    }

    var body: some View {
        let appearance = Appearance.current()
        let _ = tick
        let window = TimeInterval(appearance.chartHistoryMinutes) * 60
        let inputs = Self.previewInputs(values: values, window: window)
        let rendered = InfoRow.parse(
            TemplateEngine.render(FieldLayout.serialize(rows), values: values),
            metrics: inputs.fractions, history: inputs.series, texts: inputs.texts, window: window)

        GeometryReader { proxy in
            let margin = appearance.margin
            let fit = min(
                maxScale,
                height / (panelSize.height + 2 * margin),
                proxy.size.width / (panelSize.width + 2 * margin)
            )
            let scale = panelSize == .zero ? maxScale : max(0.2, fit)

            // The panel is an overlay so its unscaled layout size cannot stretch the preview.
            wallpaper
                .frame(width: proxy.size.width, height: height)
                .overlay(alignment: appearance.position.alignment) {
                    InfoPanel(rows: rendered, appearance: appearance)
                        .background(GeometryReader { geo in
                            Color.clear.preference(key: PanelSizeKey.self, value: geo.size)
                        })
                        .scaleEffect(scale, anchor: appearance.position.unitPoint)
                        .padding(margin * scale)
                }
            .onPreferenceChange(PanelSizeKey.self) { panelSize = $0 }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.card, style: .continuous))
        .overlay(alignment: .topLeading) {
            Text("Preview")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .glassCard(cornerRadius: Metrics.inner)
                .padding(10)
                .opacity(appearance.position == .topLeft ? 0 : 1)
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            tick &+= 1
        }
        .task {
            let custom = AppSettings.customFields
            var collected = await Task.detached(priority: .utility) { SystemInfo.collect() }.value
            for (key, value) in custom { collected[key.lowercased()] = value }
            values = collected
        }
    }

    private var wallpaper: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.14, blue: 0.40),
                    Color(red: 0.50, green: 0.18, blue: 0.58),
                    Color(red: 0.96, green: 0.52, blue: 0.34)
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Circle().fill(Color.cyan.opacity(0.55)).frame(width: 220).blur(radius: 50).offset(x: -150, y: -50)
            Circle().fill(Color.yellow.opacity(0.45)).frame(width: 180).blur(radius: 50).offset(x: 160, y: 70)
            Circle().fill(Color.pink.opacity(0.45)).frame(width: 200).blur(radius: 60).offset(x: 20, y: -90)
        }
    }
}

// MARK: - Controls

private struct SettingsCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: () -> Content

    init(_ title: String, icon: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .flatCard(cornerRadius: Metrics.card)
    }
}

/// A fixed-width label column so every control in a card starts at the same x.
private struct SettingsRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        HStack(spacing: 14) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: 104, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }
}

/// Chart choices for the Add Field and token menus: one submenu per chart style.
private struct ChartMenuItems: View {
    let pick: (ChartKind, String) -> Void

    var body: some View {
        ForEach(ChartKind.allCases) { kind in
            Menu(kind.label + " chart") {
                ForEach(SystemInfo.chartMetrics, id: \.name) { metric in
                    Button(metric.description) { pick(kind, metric.name) }
                }
            }
        }
    }
}

private struct OutlineRow: View {
    @Binding var color: String
    @Binding var width: Double
    let colorKey: String
    let widthKey: String

    var body: some View {
        SettingsRow("Outline") {
            ColorPicker("Outline colour", selection: colorBinding($color), supportsOpacity: false)
                .labelsHidden()
                .managed(colorKey)
            Slider(value: Binding(
                get: { width },
                set: { width = ($0 * 2).rounded() / 2 }
            ), in: 0...4)
                .managed(widthKey)
            Text(width == 0 ? "Off" : String(format: "%.1f pt", width))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
    }
}

private struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var unit = ""
    var percent = false
    /// Shown instead of the number when the value is zero, for settings where zero means automatic.
    var zeroLabel: String?

    var body: some View {
        SettingsRow(title) {
            // Snap in the binding rather than with Slider(step:), which draws tick marks.
            Slider(value: Binding(
                get: { value },
                set: { value = ($0 / step).rounded() * step }
            ), in: range)
            Text(value == 0 && zeroLabel != nil ? zeroLabel! : (percent ? "\(Int((value * 100).rounded()))%" : "\(Int(value.rounded())) \(unit)"))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
    }
}

/// A tiny screen with a button at each anchor point.
private struct PositionPicker: View {
    @Binding var selection: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(.secondary.opacity(0.5), lineWidth: 1)
            ForEach(OverlayPosition.allCases) { position in
                let selected = selection == position.rawValue
                Button { selection = position.rawValue } label: {
                    Circle()
                        .fill(selected ? Color.accentColor : Color.secondary.opacity(0.35))
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.plain)
                .help(position.label)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: position.alignment)
                .padding(7)
            }
        }
        .frame(width: 112, height: 70)
    }
}

private extension View {
    func managed(_ key: String) -> some View {
        disabled(AppSettings.isForced(key))
    }
}

private func colorBinding(_ hex: Binding<String>) -> Binding<Color> {
    Binding(
        get: { Color(hex: hex.wrappedValue) ?? .white },
        set: { hex.wrappedValue = $0.hexString ?? hex.wrappedValue }
    )
}

/// Switches the enclosing scroll view to the thin overlay scroller, so it matches the glass UI
/// even when macOS is set to always show the legacy bar. Place it beside or inside the scroll view.
private struct ScrollerStyle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView(frame: .zero) }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            var node: NSView? = nsView
            for _ in 0..<5 {
                node = node?.superview
                if let scroll = Self.firstScrollView(in: node) {
                    scroll.scrollerStyle = .overlay
                    scroll.autohidesScrollers = true
                    return
                }
            }
        }
    }

    private static func firstScrollView(in view: NSView?) -> NSScrollView? {
        guard let view else { return nil }
        if let scroll = view as? NSScrollView { return scroll }
        for child in view.subviews {
            if let found = firstScrollView(in: child) { return found }
        }
        return nil
    }
}

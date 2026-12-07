import Foundation
import SwiftUI

/// All configuration lives in UserDefaults so an MDM preference payload for the
/// app's bundle ID overrides it. Forced (managed) keys are read-only in the UI.
enum AppSettings {
    enum Key {
        static let template = "template"
        static let customFields = "customFields"
        static let fontName = "fontName"
        static let fontSize = "fontSize"
        static let textColor = "textColor"
        static let labelColor = "labelColor"
        static let shadow = "shadow"
        static let backgroundOpacity = "backgroundOpacity"
        static let position = "position"
        static let margin = "margin"
        static let screens = "screens"
        static let refreshInterval = "refreshInterval"
        static let liveRefreshInterval = "liveRefreshInterval"
        static let launchAtLogin = "launchAtLogin"
        static let allowUserSettings = "allowUserSettings"
        static let showMenuBarIcon = "showMenuBarIcon"
        static let overlayVisible = "overlayVisible"
        static let interfaces = "interfaces"
        static let panelMinWidth = "panelMinWidth"
        static let panelMinHeight = "panelMinHeight"
        static let labelColumnWidth = "labelColumnWidth"
        static let valueColumnWidth = "valueColumnWidth"
        static let interfaceLabels = "interfaceLabels"
        static let fields = "fields"
        static let fontWeight = "fontWeight"
        static let lineSpacing = "lineSpacing"
        static let panelStyle = "panelStyle"
        static let tintColor = "tintColor"
        static let tintStrength = "tintStrength"
        static let cornerRadius = "cornerRadius"
        static let labelFontName = "labelFontName"
        static let labelFontWeight = "labelFontWeight"
        static let labelFontSize = "labelFontSize"
        static let labelShadow = "labelShadow"
        static let labelOutlineColor = "labelOutlineColor"
        static let labelOutlineWidth = "labelOutlineWidth"
        static let outlineColor = "outlineColor"
        static let outlineWidth = "outlineWidth"
        static let chartColor = "chartColor"
        static let chartWidth = "chartWidth"
        static let chartHeight = "chartHeight"
        static let chartAlerts = "chartAlerts"
        static let chartHistory = "chartHistory"

        static let userEditable = [
            chartColor, chartWidth, chartHeight, chartAlerts, chartHistory,
            template, fontName, fontSize, textColor, labelColor, shadow,
            backgroundOpacity, position, margin, screens, refreshInterval, liveRefreshInterval,
            overlayVisible, fontWeight, lineSpacing, panelStyle, tintColor, tintStrength, cornerRadius,
            outlineColor, outlineWidth, labelFontName, labelFontWeight, labelFontSize,
            labelShadow, labelOutlineColor, labelOutlineWidth, interfaces, interfaceLabels,
            panelMinWidth, panelMinHeight, labelColumnWidth, valueColumnWidth
        ]
    }

    static let defaultTemplate = """
    Host Name:\t%computer_name%
    User:\t%user%
    OS:\t%os%
    Model:\t%model%
    Serial:\t%serial%
    CPU:\t%cpu% (%cores% cores)
    Memory:\t%memory%
    IP Address:\t%ip%
    MAC Address:\t%mac%
    Disk Free:\t%disk_free% of %disk_total%
    Uptime:\t%uptime%
    Updated:\t%timestamp%
    """

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.template: defaultTemplate,
            Key.fontName: "Menlo",
            Key.fontSize: 13.0,
            Key.textColor: "#FFFFFF",
            Key.labelColor: "#BBBBBB",
            Key.shadow: true,
            Key.fontWeight: TextWeight.regular.rawValue,
            Key.lineSpacing: 3.0,
            Key.tintColor: "#000000",
            Key.tintStrength: 0.35,
            Key.cornerRadius: 18.0,
            Key.labelShadow: true,
            Key.labelOutlineColor: "#000000",
            Key.labelOutlineWidth: 0.0,
            Key.outlineColor: "#000000",
            Key.outlineWidth: 0.0,
            Key.overlayVisible: true,
            Key.position: OverlayPosition.topRight.rawValue,
            Key.margin: 24.0,
            Key.screens: ScreenMode.all.rawValue,
            Key.refreshInterval: 60.0,
            Key.liveRefreshInterval: 5.0,
            Key.allowUserSettings: true,
            Key.showMenuBarIcon: true
        ])
    }

    private static var defaults: UserDefaults { .standard }

    static var template: String {
        defaults.string(forKey: Key.template) ?? defaultTemplate
    }

    /// Static values supplied by MDM (asset tag, cost centre, support phone...),
    /// available in the template as %key%.
    static var customFields: [String: String] {
        guard let raw = defaults.dictionary(forKey: Key.customFields) else { return [:] }
        return raw.reduce(into: [:]) { result, pair in result[pair.key] = "\(pair.value)" }
    }

    static var refreshInterval: TimeInterval {
        let value = defaults.double(forKey: Key.refreshInterval)
        return value > 0 ? value : 60
    }

    /// How often CPU, memory, load, swap and network speed update. Clamped to 1...60 seconds.
    static var liveRefreshInterval: TimeInterval {
        let value = defaults.double(forKey: Key.liveRefreshInterval)
        return value > 0 ? min(max(value, 1), 60) : 5
    }

    static var screenMode: ScreenMode {
        ScreenMode(rawValue: defaults.string(forKey: Key.screens) ?? "") ?? .all
    }

    /// BSD names of the interfaces to show. Unset means every interface.
    static var interfaceFilter: Set<String>? {
        (defaults.array(forKey: Key.interfaces) as? [String]).map(Set.init)
    }

    /// Custom row labels keyed by BSD name, for example ["en0": "Wi-Fi:"].
    static var interfaceLabels: [String: String] {
        (defaults.dictionary(forKey: Key.interfaceLabels) as? [String: String]) ?? [:]
    }

    static var overlayVisible: Bool {
        defaults.object(forKey: Key.overlayVisible) as? Bool ?? true
    }

    static var allowUserSettings: Bool {
        defaults.object(forKey: Key.allowUserSettings) as? Bool ?? true
    }

    static func isForced(_ key: String) -> Bool {
        defaults.objectIsForced(forKey: key)
    }
}

enum ScreenMode: String, CaseIterable, Identifiable {
    case all, primary
    var id: String { rawValue }
    var label: String { self == .all ? "All displays" : "Primary display only" }
}

enum OverlayPosition: String, CaseIterable, Identifiable {
    case topLeft, topRight, bottomLeft, bottomRight, center
    var id: String { rawValue }

    var label: String {
        switch self {
        case .topLeft: return "Top left"
        case .topRight: return "Top right"
        case .bottomLeft: return "Bottom left"
        case .bottomRight: return "Bottom right"
        case .center: return "Centre"
        }
    }

    var unitPoint: UnitPoint {
        switch self {
        case .topLeft: return .topLeading
        case .topRight: return .topTrailing
        case .bottomLeft: return .bottomLeading
        case .bottomRight: return .bottomTrailing
        case .center: return .center
        }
    }

    var alignment: Alignment {
        switch self {
        case .topLeft: return .topLeading
        case .topRight: return .topTrailing
        case .bottomLeft: return .bottomLeading
        case .bottomRight: return .bottomTrailing
        case .center: return .center
        }
    }
}

enum PanelStyle: String, CaseIterable, Identifiable {
    case none, glass, clearGlass, dark
    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return "None"
        case .glass: return "Glass"
        case .clearGlass: return "Clear"
        case .dark: return "Dark"
        }
    }
}

enum TextWeight: String, CaseIterable, Identifiable {
    case regular, medium, semibold, bold
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var weight: Font.Weight {
        switch self {
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        }
    }
}

extension Appearance {
    var valueFont: Font {
        .custom(fontName, size: fontSize).weight(fontWeight.weight)
    }

    var labelFont: Font {
        .custom(labelFontName ?? fontName, size: labelFontSize ?? fontSize)
            .weight((labelFontWeight ?? fontWeight).weight)
    }
}

struct Appearance: Equatable {
    var fontName = "Menlo"
    var fontSize: CGFloat = 13
    var fontWeight: TextWeight = .regular
    /// Labels and headings. nil means "same as the values".
    var labelFontName: String?
    var labelFontWeight: TextWeight?
    var labelFontSize: CGFloat?
    var labelShadow = true
    var labelOutlineColor = "#000000"
    var labelOutlineWidth: CGFloat = 0
    var lineSpacing: CGFloat = 3
    var textColor = "#FFFFFF"
    var labelColor = "#BBBBBB"
    var shadow = true
    var outlineColor = "#000000"
    var outlineWidth: CGFloat = 0
    var panelStyle: PanelStyle = .glass
    var tintColor = "#000000"
    var tintStrength = 0.35
    var darkOpacity = 0.35
    var cornerRadius: CGFloat = 18
    var position: OverlayPosition = .topRight
    var margin: CGFloat = 24
    /// Minimum sizes in points. 0 means automatic.
    var panelMinWidth: CGFloat = 0
    var panelMinHeight: CGFloat = 0
    var labelColumnWidth: CGFloat = 0
    var valueColumnWidth: CGFloat = 0
    /// Charts: bars, rings and sparklines. Alerts turn them amber above 75% and red above 90%.
    var chartColor = "#32D74B"
    var chartWidth: CGFloat = 120
    var chartHeight: CGFloat = 12
    var chartAlerts = true
    /// Time span of sparklines, in minutes (up to a day).
    var chartHistoryMinutes = 60

    static func current() -> Appearance {
        typealias K = AppSettings.Key
        let d = UserDefaults.standard
        var a = Appearance()
        if let v = d.string(forKey: K.fontName), !v.isEmpty { a.fontName = v }
        let size = d.double(forKey: K.fontSize)
        if size > 0 { a.fontSize = CGFloat(size) }
        if let v = d.string(forKey: K.fontWeight), let w = TextWeight(rawValue: v) { a.fontWeight = w }
        if let v = d.string(forKey: K.labelFontName), !v.isEmpty { a.labelFontName = v }
        if let v = d.string(forKey: K.labelFontWeight), let w = TextWeight(rawValue: v) { a.labelFontWeight = w }
        let labelSize = d.double(forKey: K.labelFontSize)
        if labelSize >= 6 { a.labelFontSize = CGFloat(labelSize) }
        if d.object(forKey: K.lineSpacing) != nil { a.lineSpacing = CGFloat(max(0, d.double(forKey: K.lineSpacing))) }
        if let v = d.string(forKey: K.textColor) { a.textColor = v }
        if let v = d.string(forKey: K.labelColor) { a.labelColor = v }
        if d.object(forKey: K.shadow) != nil { a.shadow = d.bool(forKey: K.shadow) }
        if d.object(forKey: K.labelShadow) != nil { a.labelShadow = d.bool(forKey: K.labelShadow) }
        if let v = d.string(forKey: K.labelOutlineColor) { a.labelOutlineColor = v }
        a.labelOutlineWidth = CGFloat(min(max(d.double(forKey: K.labelOutlineWidth), 0), 6))
        if let v = d.string(forKey: K.outlineColor) { a.outlineColor = v }
        a.outlineWidth = CGFloat(min(max(d.double(forKey: K.outlineWidth), 0), 6))
        if let v = d.string(forKey: K.tintColor) { a.tintColor = v }
        if d.object(forKey: K.tintStrength) != nil { a.tintStrength = min(max(d.double(forKey: K.tintStrength), 0), 1) }
        if d.object(forKey: K.cornerRadius) != nil { a.cornerRadius = CGFloat(max(0, d.double(forKey: K.cornerRadius))) }

        // backgroundOpacity predates panelStyle. A profile that sets only it keeps its old look:
        // above zero is a dark panel, an explicit zero is no panel. Unset means the new glass default.
        let storedOpacity = d.object(forKey: K.backgroundOpacity) as? Double
        a.darkOpacity = min(max(storedOpacity ?? 0.35, 0), 1)
        if let v = d.string(forKey: K.panelStyle), let style = PanelStyle(rawValue: v) {
            a.panelStyle = style
        } else if let storedOpacity {
            a.panelStyle = storedOpacity > 0 ? .dark : .none
        } else {
            a.panelStyle = .glass
        }

        func points(_ key: String) -> CGFloat { CGFloat(min(max(d.double(forKey: key), 0), 2000)) }
        a.panelMinWidth = points(K.panelMinWidth)
        a.panelMinHeight = points(K.panelMinHeight)
        a.labelColumnWidth = points(K.labelColumnWidth)
        a.valueColumnWidth = points(K.valueColumnWidth)
        if let v = d.string(forKey: K.chartColor) { a.chartColor = v }
        if d.object(forKey: K.chartWidth) != nil { a.chartWidth = CGFloat(min(max(d.double(forKey: K.chartWidth), 40), 400)) }
        if d.object(forKey: K.chartHeight) != nil { a.chartHeight = CGFloat(min(max(d.double(forKey: K.chartHeight), 4), 40)) }
        if d.object(forKey: K.chartHistory) != nil { a.chartHistoryMinutes = min(max(d.integer(forKey: K.chartHistory), 1), 1440) }
        if d.object(forKey: K.chartAlerts) != nil { a.chartAlerts = d.bool(forKey: K.chartAlerts) }
        if let v = d.string(forKey: K.position), let p = OverlayPosition(rawValue: v) { a.position = p }
        if d.object(forKey: K.margin) != nil { a.margin = CGFloat(max(0, d.double(forKey: K.margin))) }
        return a
    }
}

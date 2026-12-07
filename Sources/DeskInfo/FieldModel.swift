import Foundation

/// One editable line of the overlay. The template string stays the source of truth for MDM,
/// so the editor serialises to it and parses it back.
struct FieldRow: Identifiable, Codable, Equatable {
    var id = UUID()
    var label = ""
    var value = ""
    var enabled = true
}

enum FieldLayout {
    typealias K = AppSettings.Key

    static let defaultLabels: [String: String] = [
        "computer_name": "Host Name:", "hostname": "BSD Host Name:", "local_hostname": "Bonjour Name:",
        "user": "User:", "full_name": "Full Name:", "os": "OS:", "os_version": "OS Version:",
        "os_build": "OS Build:", "model": "Model:", "serial": "Serial:", "cpu": "CPU:",
        "cores": "Cores:", "memory": "Memory:", "ip": "IP Address:", "ip_detail": "IP Detail:",
        "ipv6": "IPv6:", "interfaces": "",
        "cpu_usage": "CPU Use:", "cpu_user": "CPU User:", "cpu_system": "CPU System:", "load_avg": "Load:",
        "memory_used": "Memory Used:", "memory_free": "Memory Free:", "memory_used_percent": "Memory Use:",
        "swap_used": "Swap Used:", "primary_interface": "Interface:", "primary_ip": "Primary IP:",
        "mac": "MAC Address:", "disk_free": "Disk Free:", "disk_total": "Disk Size:",
        "load": "Load:", "cpu_cores": "", "net_down": "Download:", "net_up": "Upload:", "disk_used_percent": "Disk Use:",
        "boot_time": "Last Boot:", "uptime": "Uptime:", "timezone": "Time Zone:", "timestamp": "Updated:"
    ]

    static func row(forToken token: String) -> FieldRow {
        let label = defaultLabels[token]
            ?? token.replacingOccurrences(of: "_", with: " ").capitalized + ":"
        return FieldRow(label: label, value: "%\(token)%")
    }

    static func chartRow(_ kind: ChartKind, metric: String) -> FieldRow {
        let description = SystemInfo.chartMetrics.first { $0.name == metric }?.description ?? metric
        return FieldRow(label: defaultLabels[metric] ?? description + ":", value: "%\(kind.rawValue):\(metric)%")
    }

    static func serialize(_ rows: [FieldRow]) -> String {
        rows.filter(\.enabled).map { row in
            let label = row.label.replacingOccurrences(of: "\t", with: " ")
            let value = row.value.replacingOccurrences(of: "\t", with: " ")
            return label.isEmpty ? value : "\(label)\t\(value)"
        }
        .joined(separator: "\n")
    }

    static func parse(_ template: String) -> [FieldRow] {
        var lines = unescape(template).components(separatedBy: "\n")
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeLast()
        }
        return lines.map { line in
            guard let tab = line.firstIndex(of: "\t") else { return FieldRow(value: line) }
            return FieldRow(
                label: String(line[..<tab]).trimmingCharacters(in: .whitespaces),
                value: String(line[line.index(after: tab)...]).trimmingCharacters(in: .whitespaces)
            )
        }
    }

    /// Prefers the stored editor rows (they remember disabled lines), but only while they still
    /// match the live template. If MDM or `defaults write` changed the template, parse that instead.
    static func load() -> [FieldRow] {
        let template = AppSettings.template
        if let json = UserDefaults.standard.string(forKey: K.fields),
           let data = json.data(using: .utf8),
           let rows = try? JSONDecoder().decode([FieldRow].self, from: data),
           canonical(serialize(rows)) == canonical(template) {
            return rows
        }
        return parse(template)
    }

    static func save(_ rows: [FieldRow]) {
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(rows), let json = String(data: data, encoding: .utf8) {
            defaults.set(json, forKey: K.fields)
        }
        if !AppSettings.isForced(K.template) {
            defaults.set(serialize(rows), forKey: K.template)
        }
    }

    private static func unescape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\t", with: "\t").replacingOccurrences(of: "\\n", with: "\n")
    }

    private static func canonical(_ text: String) -> String {
        var value = unescape(text)
        while let last = value.last, last.isWhitespace { value.removeLast() }
        return value
    }
}

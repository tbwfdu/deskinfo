import Foundation
import Darwin
import IOKit
import SystemConfiguration

/// Collects the values exposed to the template. Safe to call off the main thread.
enum SystemInfo {
    static let unavailable = "n/a"

    static let tokens: [(name: String, description: String)] = [
        ("computer_name", "Computer name (Sharing settings)"),
        ("hostname", "BSD host name"),
        ("local_hostname", "Bonjour name (.local)"),
        ("user", "Short user name"),
        ("full_name", "Full user name"),
        ("os", "macOS name, version and build"),
        ("os_version", "macOS version"),
        ("os_build", "macOS build"),
        ("model", "Model identifier"),
        ("serial", "Serial number"),
        ("cpu", "Processor"),
        ("cores", "Logical CPU count"),
        ("memory", "Installed memory"),
        ("interfaces", "Network interfaces, one line each"),
        ("ip", "IPv4 addresses"),
        ("ip_detail", "IPv4 addresses with interface"),
        ("ipv6", "Global IPv6 addresses"),
        ("primary_interface", "Primary network interface"),
        ("primary_ip", "IPv4 address of primary interface"),
        ("mac", "MAC address of primary interface"),
        ("cpu_usage", "CPU in use (percent)"),
        ("cpu_user", "CPU used by apps (percent)"),
        ("cpu_system", "CPU used by the system (percent)"),
        ("cpu_cores", "CPU cores, one bar each"),
        ("load_avg", "Load average (1, 5, 15 min)"),
        ("net_down", "Download speed"),
        ("net_up", "Upload speed"),
        ("memory_used", "Memory in use"),
        ("memory_free", "Memory not in use"),
        ("memory_used_percent", "Memory in use (percent)"),
        ("swap_used", "Swap in use"),
        ("disk_free", "Free space on startup volume"),
        ("disk_total", "Size of startup volume"),
        ("boot_time", "Last boot"),
        ("uptime", "Time since boot"),
        ("timezone", "Time zone"),
        ("timestamp", "Time of last refresh")
    ]

    /// Metrics a chart can show. Each has a raw 0...1 fraction in `collect()` under "~name".
    static let chartMetrics: [(name: String, description: String)] = [
        ("cpu_usage", "CPU in use"),
        ("cpu_user", "CPU used by apps"),
        ("cpu_system", "CPU used by the system"),
        ("load", "Load per core"),
        ("memory_used_percent", "Memory in use"),
        ("disk_used_percent", "Startup volume in use"),
        ("net_down", "Download speed"),
        ("net_up", "Upload speed")
    ]

    /// Metrics measured in bytes per second. Charts scale them to the busiest point in the window.
    static let rateMetrics: Set<String> = ["net_down", "net_up"]

    static func isChartMetric(_ name: String) -> Bool {
        chartMetrics.contains { $0.name == name } || name.hasPrefix("cpu_core_")
    }

    /// Pulls the raw fractions out of `collect()` output.
    static func metrics(from values: [String: String]) -> [String: Double] {
        var result: [String: Double] = [:]
        for (key, value) in values where key.hasPrefix("~") {
            guard let number = Double(value) else { continue }
            let name = String(key.dropFirst())
            result[name] = rateMetrics.contains(name) ? max(number, 0) : min(max(number, 0), 1)
        }
        return result
    }

    /// Everything: the slow values plus the live ones. The overlay refreshes the two sets on
    /// separate timers; this is for callers that want one snapshot (the Settings preview).
    static func collect() -> [String: String] {
        collectStatic().merging(collectLive()) { _, live in live }
    }

    /// Identity, OS, hardware, addresses, storage size and time. Slow to gather and slow to change.
    static func collectStatic() -> [String: String] {
        var values: [String: String] = [:]
        func set(_ key: String, _ value: String?) {
            if let value, !value.isEmpty { values[key] = value } else { values[key] = unavailable }
        }

        let info = ProcessInfo.processInfo

        // Identity
        set("computer_name", SCDynamicStoreCopyComputerName(nil, nil) as String?)
        set("hostname", hostName())
        set("local_hostname", (SCDynamicStoreCopyLocalHostName(nil) as String?).map { $0 + ".local" })
        set("user", NSUserName())
        set("full_name", NSFullUserName())

        // OS
        let os = info.operatingSystemVersion
        var version = "\(os.majorVersion).\(os.minorVersion)"
        if os.patchVersion > 0 { version += ".\(os.patchVersion)" }
        let build = sysctlString("kern.osversion")
        let name = marketingName(for: os.majorVersion).map { " \($0)" } ?? ""
        set("os_version", version)
        set("os_build", build)
        set("os", "macOS\(name) \(version)" + (build.map { " (\($0))" } ?? ""))

        // Hardware
        set("model", sysctlString("hw.model"))
        set("serial", serialNumber())
        set("cpu", sysctlString("machdep.cpu.brand_string"))
        set("cores", String(info.processorCount))
        set("memory", ByteCountFormatter.string(fromByteCount: Int64(info.physicalMemory), countStyle: .memory))

        // Network
        let addresses = interfaceAddresses()
        let primary = primaryInterface()
        // The user's interface selection limits the lists below, but not the primary address.
        let filter = AppSettings.interfaceFilter
        func visible(_ a: InterfaceAddress) -> Bool { filter?.contains(a.interface) ?? true }
        let allIPv4 = addresses.filter { $0.family == AF_INET }
        let ipv4 = allIPv4.filter(visible)
        set("ip", ipv4.map(\.address).joined(separator: ", "))
        set("ip_detail", ipv4.map { "\($0.address) (\($0.interface))" }.joined(separator: ", "))
        set("ipv6", addresses.filter { $0.family == AF_INET6 && visible($0) }.map(\.address).joined(separator: ", "))
        set("primary_interface", primary)
        set("primary_ip", allIPv4.first { $0.interface == primary }?.address)
        // One "label<TAB>value" line per interface; TemplateEngine expands %interfaces% into these.
        let customLabels = AppSettings.interfaceLabels
        set("interfaces", group(addresses.filter(visible)).map { item in
            let custom = customLabels[item.bsd]?.trimmingCharacters(in: .whitespaces) ?? ""
            return "\(custom.isEmpty ? item.displayName + ":" : custom)\t\((item.ipv4 + (item.ipv4.isEmpty ? item.ipv6 : [])).joined(separator: ", "))"
        }.joined(separator: "\n"))
        set("mac", primary.flatMap { macAddress(for: $0) })

        // Storage
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        let volume = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys)
        set("disk_free", volume?.volumeAvailableCapacityForImportantUsage.map {
            ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)
        })
        set("disk_total", volume?.volumeTotalCapacity.map {
            ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file)
        })

        // Time
        let now = Date()
        let boot = bootTime()
        set("boot_time", boot?.formatted(date: .abbreviated, time: .shortened))
        set("uptime", boot.flatMap { formatDuration(now.timeIntervalSince($0)) })
        set("timezone", TimeZone.current.identifier)
        set("timestamp", now.formatted(date: .abbreviated, time: .shortened))

        return values
    }

    /// CPU, memory, load, swap, network speed and disk usage: cheap to read and worth refreshing often.
    /// Raw 0...1 fractions (and byte rates) are added under "~name" keys for the charts.
    static func collectLive() -> [String: String] {
        var values: [String: String] = [:]
        func set(_ key: String, _ value: String?) {
            if let value, !value.isEmpty { values[key] = value } else { values[key] = unavailable }
        }
        let info = ProcessInfo.processInfo

        if let cpu = CPUMeter.shared.usage() {
            set("cpu_usage", percent(cpu.user + cpu.system))
            set("cpu_user", percent(cpu.user))
            set("cpu_system", percent(cpu.system))
            values["~cpu_usage"] = String(cpu.user + cpu.system)
            values["~cpu_user"] = String(cpu.user)
            values["~cpu_system"] = String(cpu.system)
            for (index, core) in cpu.cores.enumerated() { values["~cpu_core_\(index + 1)"] = String(core) }
            set("cpu_cores", cpu.cores.indices.map { "Core \($0 + 1):\t%bar:cpu_core_\($0 + 1)%" }.joined(separator: "\n"))
        } else {
            for key in ["cpu_usage", "cpu_user", "cpu_system", "cpu_cores"] { set(key, nil) }
        }
        var load = [Double](repeating: 0, count: 3)
        set("load_avg", getloadavg(&load, 3) == 3 ? load.map { String(format: "%.2f", $0) }.joined(separator: " ") : nil)
        // One-minute load per core, so 1.0 means every core is busy.
        if load[0] >= 0 { values["~load"] = String(min(load[0] / Double(max(info.processorCount, 1)), 1)) }
        if let memory = memoryUsage(total: info.physicalMemory) {
            set("memory_used", ByteCountFormatter.string(fromByteCount: Int64(memory.used), countStyle: .memory))
            set("memory_free", ByteCountFormatter.string(fromByteCount: Int64(memory.total - memory.used), countStyle: .memory))
            set("memory_used_percent", percent(Double(memory.used) / Double(memory.total)))
            values["~memory_used_percent"] = String(Double(memory.used) / Double(memory.total))
        } else {
            for key in ["memory_used", "memory_free", "memory_used_percent"] { set(key, nil) }
        }
        set("swap_used", swapUsed().map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .memory) })

        // Throughput needs two samples, so the first tick after launch has no rate yet.
        if let rate = NetworkRate.shared.sample() {
            set("net_down", formatRate(rate.down))
            set("net_up", formatRate(rate.up))
            values["~net_down"] = String(rate.down)
            values["~net_up"] = String(rate.up)
        } else {
            set("net_down", nil)
            set("net_up", nil)
        }

        if let used = diskUsedFraction() { values["~disk_used_percent"] = String(used) }
        return values
    }

    // MARK: - sysctl

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    private static func bootTime() -> Date? {
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        var tv = timeval()
        var size = MemoryLayout<timeval>.stride
        guard sysctl(&mib, 2, &tv, &size, nil, 0) == 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec) + TimeInterval(tv.tv_usec) / 1_000_000)
    }

    private static func hostName() -> String? {
        // gethostname avoids ProcessInfo.hostName, which can block on reverse DNS.
        var buffer = [CChar](repeating: 0, count: 256)
        guard gethostname(&buffer, buffer.count) == 0 else { return nil }
        return String(cString: buffer)
    }

    private static func marketingName(for major: Int) -> String? {
        switch major {
        case 13: return "Ventura"
        case 14: return "Sonoma"
        case 15: return "Sequoia"
        case 26: return "Tahoe"
        default: return nil
        }
    }

    // MARK: - IOKit

    private static func serialNumber() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, "IOPlatformSerialNumber" as CFString, kCFAllocatorDefault, 0)
        return value?.takeRetainedValue() as? String
    }

    // MARK: - CPU and memory

    private static func percent(_ fraction: Double) -> String {
        "\(Int((min(max(fraction, 0), 1) * 100).rounded()))%"
    }

    fileprivate struct CPUTicks { var user: UInt64 = 0, system: UInt64 = 0, idle: UInt64 = 0 }

    /// Ticks for each logical CPU, in index order.
    fileprivate static func cpuCoreTicks() -> [CPUTicks]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        return (0..<Int(cpuCount)).map { cpu in
            let base = cpu * Int(CPU_STATE_MAX)
            return CPUTicks(
                user: UInt64(info[base + Int(CPU_STATE_USER)]) + UInt64(info[base + Int(CPU_STATE_NICE)]),
                system: UInt64(info[base + Int(CPU_STATE_SYSTEM)]),
                idle: UInt64(info[base + Int(CPU_STATE_IDLE)])
            )
        }
    }

    fileprivate struct CPUReading {
        var user = 0.0
        var system = 0.0
        var cores: [Double] = []
    }

    /// Share of CPU time used between two tick snapshots, overall and per core.
    fileprivate static func cpuReading(from first: [CPUTicks], to second: [CPUTicks]) -> CPUReading? {
        guard first.count == second.count else { return nil }
        var user = 0.0, system = 0.0, idle = 0.0
        var cores: [Double] = []
        for (a, b) in zip(first, second) {
            let u = Double(b.user &- a.user), s = Double(b.system &- a.system), i = Double(b.idle &- a.idle)
            cores.append(u + s + i > 0 ? (u + s) / (u + s + i) : 0)
            user += u; system += s; idle += i
        }
        let total = user + system + idle
        guard total > 0 else { return nil }
        return CPUReading(user: user / total, system: system / total, cores: cores)
    }

    /// "Used" the way Activity Monitor counts it: app memory + wired + compressed.
    /// Cached files are treated as free, since macOS gives them back on demand.
    private static func memoryUsage(total: UInt64) -> (used: UInt64, total: UInt64)? {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        var pageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &pageSize) == KERN_SUCCESS else { return nil }

        let appPages = UInt64(stats.internal_page_count) &- UInt64(stats.purgeable_count)
        let pages = appPages + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return (min(pages * UInt64(pageSize), total), total)
    }

    private static func swapUsed() -> UInt64? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.stride
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return nil }
        return usage.xsu_used
    }

    // MARK: - Network

    struct InterfaceAddress {
        let interface: String
        let address: String
        let family: Int32
    }

    /// Interfaces that are never useful on a desktop info panel.
    private static let ignoredPrefixes = ["lo", "awdl", "llw", "anpi", "ap", "gif", "stf", "bridge"]

    private static func interfaceAddresses() -> [InterfaceAddress] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        var result: [InterfaceAddress] = []
        for ifa in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(ifa.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0,
                  let addr = ifa.pointee.ifa_addr else { continue }

            let family = Int32(addr.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }

            let name = String(cString: ifa.pointee.ifa_name)
            guard !ignoredPrefixes.contains(where: { name.hasPrefix($0) }) else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }

            var address = String(cString: host)
            if family == AF_INET6 {
                if address.lowercased().hasPrefix("fe80") { continue }
                if let scope = address.firstIndex(of: "%") { address = String(address[..<scope]) }
            }
            result.append(InterfaceAddress(interface: name, address: address, family: family))
        }
        return result
    }

    struct NetworkInterface: Identifiable {
        let bsd: String
        let name: String
        let ipv4: [String]
        let ipv6: [String]
        var id: String { bsd }
        /// "Wi-Fi (en0)", or just "en8" when macOS has no friendlier name.
        var displayName: String { name == bsd ? bsd : "\(name) (\(bsd))" }
    }

    /// Every interface that currently has an address, ignoring the selection filter.
    static func networkInterfaces() -> [NetworkInterface] {
        group(interfaceAddresses())
    }

    private static func group(_ addresses: [InterfaceAddress]) -> [NetworkInterface] {
        let names = interfaceNames()
        var order: [String] = []
        var byName: [String: [InterfaceAddress]] = [:]
        for address in addresses {
            if byName[address.interface] == nil { order.append(address.interface) }
            byName[address.interface, default: []].append(address)
        }
        return order
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { bsd in
                let list = byName[bsd] ?? []
                let fallback = bsd.hasPrefix("utun") ? "VPN" : bsd
                return NetworkInterface(
                    bsd: bsd,
                    name: names[bsd] ?? fallback,
                    ipv4: list.filter { $0.family == AF_INET }.map(\.address),
                    ipv6: list.filter { $0.family == AF_INET6 }.map(\.address)
                )
            }
    }

    /// BSD name to the name shown in System Settings, such as en0 to Wi-Fi.
    private static func interfaceNames() -> [String: String] {
        var result: [String: String] = [:]
        for interface in (SCNetworkInterfaceCopyAll() as? [SCNetworkInterface]) ?? [] {
            guard let bsd = SCNetworkInterfaceGetBSDName(interface) as String?,
                  let name = SCNetworkInterfaceGetLocalizedDisplayName(interface) as String? else { continue }
            result[bsd] = name
        }
        return result
    }

    private static func primaryInterface() -> String? {
        guard let store = SCDynamicStoreCreate(nil, "DeskInfo" as CFString, nil, nil),
              let global = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any]
        else { return nil }
        return global["PrimaryInterface"] as? String
    }

    private static func macAddress(for interface: String) -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }

        for ifa in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let addr = ifa.pointee.ifa_addr,
                  Int32(addr.pointee.sa_family) == AF_LINK,
                  String(cString: ifa.pointee.ifa_name) == interface else { continue }

            return addr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { sdl -> String? in
                let nameLength = Int(sdl.pointee.sdl_nlen)
                let addressLength = Int(sdl.pointee.sdl_alen)
                guard addressLength == 6 else { return nil }
                let dataOffset = MemoryLayout<sockaddr_dl>.offset(of: \sockaddr_dl.sdl_data) ?? 8
                let bytes = UnsafeRawPointer(sdl).advanced(by: dataOffset + nameLength)
                return (0..<addressLength)
                    .map { String(format: "%02x", bytes.load(fromByteOffset: $0, as: UInt8.self)) }
                    .joined(separator: ":")
            }
        }
        return nil
    }

    // MARK: - Formatting

    private static func formatDuration(_ interval: TimeInterval) -> String? {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = interval >= 86_400 ? [.day, .hour, .minute] : [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: interval)
    }
}

// MARK: - Sampling for charts

struct ChartInputs {
    var fractions: [String: Double] = [:]
    var series: [String: [ChartPoint]] = [:]
    var texts: [String: String] = [:]
}

extension SystemInfo {
    static func formatRate(_ bytesPerSecond: Double) -> String {
        switch bytesPerSecond {
        case ..<1_000: return String(format: "%.0f B/s", bytesPerSecond)
        case ..<1_000_000: return String(format: "%.0f KB/s", bytesPerSecond / 1_000)
        case ..<1_000_000_000: return String(format: "%.1f MB/s", bytesPerSecond / 1_000_000)
        default: return String(format: "%.2f GB/s", bytesPerSecond / 1_000_000_000)
        }
    }

    /// Share of the startup volume in use. "Important usage" free space counts purgeable files as
    /// free, like Finder; if the system reports zero for it, fall back to plain free space.
    /// The query is slow (several milliseconds) and the answer barely moves, so it is cached for 30 s.
    static func diskUsedFraction() -> Double? {
        diskCache.value(maxAge: 30) {
            let keys: Set<URLResourceKey> = [
                .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey, .volumeTotalCapacityKey
            ]
            guard let volume = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
                  let total = volume.volumeTotalCapacity, total > 0 else { return nil }
            let important = volume.volumeAvailableCapacityForImportantUsage ?? 0
            let free = important > 0 ? important : Int64(volume.volumeAvailableCapacity ?? 0)
            return min(max(1 - Double(free) / Double(total), 0), 1)
        }
    }

    /// Turns raw metrics and their history into what the chart views draw. Rates have no natural
    /// maximum, so they scale to the busiest point in the window (with a 100 KB/s floor, so an idle
    /// link does not look saturated).
    static func chartInputs(raw: [String: Double], series: [String: [ChartPoint]]) -> ChartInputs {
        var inputs = ChartInputs()
        for (name, value) in raw {
            let points = series[name] ?? []
            if rateMetrics.contains(name) {
                let peak = max(points.map(\.value).max() ?? 0, value, 100_000)
                inputs.fractions[name] = value / peak
                inputs.series[name] = points.map { ChartPoint(age: $0.age, value: $0.value / peak) }
                inputs.texts[name] = formatRate(value)
            } else {
                inputs.fractions[name] = min(max(value, 0), 1)
                inputs.series[name] = points
            }
        }
        return inputs
    }

    /// Per-interface byte counters (32-bit in getifaddrs, so deltas wrap per interface).
    fileprivate static func interfaceCounters() -> [String: (rx: UInt32, tx: UInt32)] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [:] }
        defer { freeifaddrs(list) }
        let filter = AppSettings.interfaceFilter
        var counters: [String: (rx: UInt32, tx: UInt32)] = [:]
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK),
                  let data = entry.ifa_data else { continue }
            let name = String(cString: entry.ifa_name)
            // VPN tunnels carry the same bytes as the physical link, so counting both would double them.
            guard !ignoredPrefixes.contains(where: name.hasPrefix), !name.hasPrefix("utun") else { continue }
            if let filter, !filter.contains(name) { continue }
            let stats = data.assumingMemoryBound(to: if_data.self).pointee
            counters[name] = (stats.ifi_ibytes, stats.ifi_obytes)
        }
        return counters
    }
}

/// Throughput from the difference between two counter snapshots.
final class NetworkRate: @unchecked Sendable {
    static let shared = NetworkRate()

    private let lock = NSLock()
    private var last: (time: Date, counters: [String: (rx: UInt32, tx: UInt32)])?
    private var latest: (down: Double, up: Double)?

    /// The most recent rate, or nil until two samples exist.
    var current: (down: Double, up: Double)? {
        lock.lock(); defer { lock.unlock() }
        return latest
    }

    @discardableResult
    func sample() -> (down: Double, up: Double)? {
        lock.lock(); defer { lock.unlock() }
        let now = Date()
        let counters = SystemInfo.interfaceCounters()
        defer { last = (now, counters) }
        guard let last else { return nil }
        let elapsed = now.timeIntervalSince(last.time)
        guard elapsed >= 0.5 else { return latest }
        var down = 0.0, up = 0.0
        for (name, now) in counters {
            guard let before = last.counters[name] else { continue }
            down += Double(now.rx &- before.rx)
            up += Double(now.tx &- before.tx)
        }
        latest = (down / elapsed, up / elapsed)
        return latest
    }
}

fileprivate let diskCache = TimedCache()

fileprivate final class TimedCache: @unchecked Sendable {
    private let lock = NSLock()
    private var stamp: Date?
    private var cached: Double?

    func value(maxAge: TimeInterval, compute: () -> Double?) -> Double? {
        lock.lock(); defer { lock.unlock() }
        if let stamp, Date().timeIntervalSince(stamp) < maxAge { return cached }
        cached = compute()
        stamp = Date()
        return cached
    }
}

/// CPU usage from the difference between consecutive snapshots, so a fast refresh does not need to
/// sleep between two reads. The first reading, or one after a long gap, takes a short sample.
final class CPUMeter: @unchecked Sendable {
    static let shared = CPUMeter()

    private let lock = NSLock()
    private var previous: (time: Date, ticks: [SystemInfo.CPUTicks])?
    private var latest: SystemInfo.CPUReading?

    fileprivate func usage() -> SystemInfo.CPUReading? {
        lock.lock(); defer { lock.unlock() }
        guard let first = SystemInfo.cpuCoreTicks() else { return nil }
        let time = Date()
        if let previous {
            let elapsed = time.timeIntervalSince(previous.time)
            // Two callers in quick succession share one reading; a short window is too noisy.
            if elapsed < 0.5, let latest { return latest }
            if elapsed <= 30, let reading = SystemInfo.cpuReading(from: previous.ticks, to: first) {
                self.previous = (time, first)
                latest = reading
                return reading
            }
        }
        Thread.sleep(forTimeInterval: 0.25)
        guard let second = SystemInfo.cpuCoreTicks(), let reading = SystemInfo.cpuReading(from: first, to: second) else {
            return nil
        }
        previous = (Date(), second)
        latest = reading
        return reading
    }
}

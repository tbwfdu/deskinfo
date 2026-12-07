import Foundation
import ServiceManagement

enum LoginItem {
    static var isAvailable: Bool { Bundle.main.bundleIdentifier != nil }

    static var isEnabled: Bool {
        isAvailable && SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) {
        guard isAvailable else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("DeskInfo: login item change failed: \(error.localizedDescription)")
        }
    }

    /// If MDM forces `launchAtLogin`, make the registration match on every launch.
    static func applyManagedPolicy() {
        guard AppSettings.isForced(AppSettings.Key.launchAtLogin) else { return }
        let wanted = UserDefaults.standard.bool(forKey: AppSettings.Key.launchAtLogin)
        if wanted != isEnabled { setEnabled(wanted) }
    }
}

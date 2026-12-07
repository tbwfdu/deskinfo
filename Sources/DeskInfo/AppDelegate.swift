import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = InfoStore()
    private var overlay: OverlayController?
    private var settingsWindow: NSWindow?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Keeps the Dock icon hidden when run unbundled via `swift run`.
        // The bundled app gets the same behaviour from LSUIElement.
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Single instance guard: the pkg LaunchAgent and the in-app login item can both start us.
        if let bundleID = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0 != NSRunningApplication.current }
            if !others.isEmpty {
                NSApp.terminate(nil)
                return
            }
        }

        AppSettings.registerDefaults()
        LoginItem.applyManagedPolicy()
        store.start()

        let overlay = OverlayController(store: store)
        overlay.start()
        self.overlay = overlay

        // The app has no Dock icon or window, so show Settings once to prove it is running.
        let seenKey = "hasShownWelcome"
        if !UserDefaults.standard.bool(forKey: seenKey) {
            UserDefaults.standard.set(true, forKey: seenKey)
            showSettings()
        }
    }

    /// Opening the app again (Finder, Spotlight) brings up settings, which is the way back in
    /// when the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func showSettings() {
        guard AppSettings.allowUserSettings else { return }
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            window.title = "DeskInfo Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 880, height: 700))
            window.minSize = NSSize(width: 780, height: 600)
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

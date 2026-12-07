import SwiftUI

@main
struct DeskInfoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(AppSettings.Key.showMenuBarIcon) private var showMenuBarIcon = true
    @AppStorage(AppSettings.Key.overlayVisible) private var overlayVisible = true

    var body: some Scene {
        MenuBarExtra(isInserted: $showMenuBarIcon) {
            MenuContent(store: appDelegate.store, openSettings: { appDelegate.showSettings() })
        } label: {
            // Custom template glyph (see MenuBarIcon): outline when the overlay is off, filled when on.
            Image(nsImage: MenuBarIcon.image(filled: overlayVisible))
        }
    }
}

/// A native menu, so macOS draws it (in Liquid Glass on macOS 26) and it behaves like every other menu.
struct MenuContent: View {
    @ObservedObject var store: InfoStore
    let openSettings: () -> Void
    @AppStorage(AppSettings.Key.overlayVisible) private var overlayVisible = true
    @AppStorage(AppSettings.Key.allowUserSettings) private var allowUserSettings = true

    var body: some View {
        Toggle(isOn: $overlayVisible) {
            Label("Show on Desktop", systemImage: "display")
        }

        Divider()

        Button { store.refresh() } label: {
            Label("Refresh Now", systemImage: "arrow.clockwise")
        }
        .keyboardShortcut("r")

        Button { store.copyToPasteboard() } label: {
            Label("Copy Info", systemImage: "doc.on.doc")
        }
        .keyboardShortcut("c")

        if allowUserSettings {
            Divider()
            Button { openSettings() } label: {
                Label("Settings…", systemImage: "slider.horizontal.3")
            }
            .keyboardShortcut(",")
        }

        Divider()

        Button { NSApp.terminate(nil) } label: {
            Label("Quit DeskInfo", systemImage: "power")
        }
        .keyboardShortcut("q")
    }
}

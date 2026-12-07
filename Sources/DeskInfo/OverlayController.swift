import AppKit
import SwiftUI

/// One transparent, click-through window per display, pinned just above the wallpaper
/// and below Finder's desktop icons, present on every Space.
@MainActor
final class OverlayController {
    private let store: InfoStore
    private var windows: [NSWindow] = []
    private var observers: [NSObjectProtocol] = []
    private var lastScreenMode: ScreenMode?
    private var lastVisible: Bool?

    init(store: InfoStore) {
        self.store = store
    }

    func start() {
        rebuild()

        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuild() }
        })
        observers.append(center.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuildIfScreenModeChanged() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuild() }
        })
    }

    private func rebuildIfScreenModeChanged() {
        if AppSettings.screenMode != lastScreenMode || AppSettings.overlayVisible != lastVisible { rebuild() }
    }

    func rebuild() {
        windows.forEach { $0.close() }
        windows.removeAll()

        let mode = AppSettings.screenMode
        lastScreenMode = mode
        lastVisible = AppSettings.overlayVisible
        guard AppSettings.overlayVisible else { return }
        // screens.first is the display with the menu bar, which macOS treats as primary.
        let screens = mode == .primary ? Array(NSScreen.screens.prefix(1)) : NSScreen.screens
        windows = screens.map { makeWindow(for: $0) }
    }

    private func makeWindow(for screen: NSScreen) -> NSWindow {
        let frame = screen.visibleFrame
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false, screen: screen)
        window.setFrame(frame, display: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isMovable = false
        window.contentView = NSHostingView(rootView: OverlayView(store: store))
        window.orderFrontRegardless()
        return window
    }
}

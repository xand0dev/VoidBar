import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 680),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = localized("VoidBar Preferences")
        window.center()
        window.setFrameAutosaveName("VoidBarPreferencesWindow")
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// A closed window keeps drawing its views; without them it costs nothing.
    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.window, !window.isVisible else { return }
            window.contentViewController = nil
        }
    }

    func show(_ vm: NotchViewModel) {
        if window?.contentViewController == nil {
            let settingsView = SettingsView(tabManager: vm.tabManager, tickTick: vm.tickTick)
            let hostingController = NSHostingController(rootView: settingsView)
            window?.contentViewController = hostingController
        }
        
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

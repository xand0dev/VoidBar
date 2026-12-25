import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var controller: NotchController?
    private var statusItem: NSStatusItem?
    private var clearVaultItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Resolve the saved look before anything is drawn.
        _ = Appearance.shared
        controller = NotchController()
        controller?.install()
        installStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.teardown()
    }

    /// Opening the app again is what one tries when the menu bar is full and
    /// the notch hides the icon, so that shows Preferences.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller?.showPreferences()
        return false
    }

    // MARK: - Menu bar item

    /// The app icon's eye in one colour: a six-sided lens with a cube for a pupil.
    private static func statusGlyph() -> NSImage {
        func path(_ points: [(CGFloat, CGFloat)], closed: Bool = true) -> NSBezierPath {
            let path = NSBezierPath()
            path.move(to: NSPoint(x: points[0].0, y: points[0].1))
            points.dropFirst().forEach { path.line(to: NSPoint(x: $0.0, y: $0.1)) }
            if closed { path.close() }
            path.lineJoinStyle = .round
            return path
        }
        let image = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
            NSColor.black.set()
            let lens = path([(1.2, 8), (6, 2.4), (14, 2.4), (18.8, 8), (14, 13.6), (6, 13.6)])
            lens.lineWidth = 1.6
            lens.stroke()
            path([(10, 4.4), (13.1, 6.2), (13.1, 9.8), (10, 11.6), (6.9, 9.8), (6.9, 6.2)]).fill()
            NSGraphicsContext.current?.compositingOperation = .clear
            for edge in [[(6.9, 9.8), (10, 8), (13.1, 9.8)], [(10, 8), (10, 4.4)]] as [[(CGFloat, CGFloat)]] {
                let line = path(edge, closed: false)
                line.lineWidth = 0.8
                line.stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "VoidBar"
        return image
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.statusGlyph()

        let menu = NSMenu()
        // Enabling is decided here, not guessed from the responder chain: the
        // clear item below is disabled exactly when the folder is empty.
        menu.autoenablesItems = false
        menu.delegate = self
        menu.addItem(withTitle: "VoidBar \(Bundle.main.shortVersion)", action: nil, keyEquivalent: "")
        menu.addItem(.separator())

        let toggle = NSMenuItem(
            title: localized("Open Panel"),
            action: #selector(togglePanel),
            keyEquivalent: ""
        )
        toggle.target = self
        menu.addItem(toggle)

        let prefs = NSMenuItem(
            title: localized("Preferences..."),
            action: #selector(openPreferences),
            keyEquivalent: ","
        )
        prefs.target = self
        menu.addItem(prefs)

        let login = NSMenuItem(
            title: localized("Launch at Login"),
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        login.target = self
        login.state = launchAtLoginEnabled ? .on : .off
        menu.addItem(login)

        let saveShots = NSMenuItem(
            title: localized("Save Clipboard Screenshots"),
            action: #selector(toggleSaveClipboardImages),
            keyEquivalent: ""
        )
        saveShots.target = self
        saveShots.state = NotchViewModel.saveClipboardImagesEnabled ? .on : .off
        menu.addItem(saveShots)

        let openFolder = NSMenuItem(
            title: localized("Show Screenshots Folder"),
            action: #selector(revealScreenshots),
            keyEquivalent: ""
        )
        openFolder.target = self
        menu.addItem(openFolder)

        // Screenshots accumulate forever by design — nothing in that folder is
        // deleted behind the user's back. This is the other half of that deal:
        // one visible, hand-operated way out, with the current size right in
        // the title so the offer names its price.
        let clearVault = NSMenuItem(
            title: localized("Clear Screenshots Folder"),
            action: #selector(clearScreenshots),
            keyEquivalent: ""
        )
        clearVault.target = self
        menu.addItem(clearVault)
        clearVaultItem = clearVault

        let openSnippets = NSMenuItem(
            title: localized("Show Snippets File"),
            action: #selector(revealSnippets),
            keyEquivalent: ""
        )
        openSnippets.target = self
        menu.addItem(openSnippets)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: localized("Quit"), action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
    }

    @objc private func togglePanel() {
        controller?.toggle()
    }
    
    @objc private func openPreferences() {
        controller?.showPreferences()
    }

    /// The size is measured when the menu opens, not kept fresh in between: a
    /// folder nobody is looking at deserves no bookkeeping.
    func menuWillOpen(_ menu: NSMenu) {
        guard let clearVaultItem else { return }
        let usage = ScreenshotVault.usage()
        if usage.files == 0 {
            clearVaultItem.title = localized("Clear Screenshots Folder")
            clearVaultItem.isEnabled = false
        } else {
            let size = ByteCountFormatter.string(fromByteCount: usage.bytes, countStyle: .file)
            clearVaultItem.title = localized("Clear Screenshots Folder (%@)", size)
            clearVaultItem.isEnabled = true
        }
    }

    @objc private func clearScreenshots() {
        ScreenshotVault.clear()
        // The cards pointing into that folder just went to the Trash with it.
        controller?.reloadShelf()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func toggleSaveClipboardImages(_ sender: NSMenuItem) {
        UserDefaults.standard.set(
            !NotchViewModel.saveClipboardImagesEnabled,
            forKey: NotchViewModel.saveClipboardImagesKey
        )
        sender.state = NotchViewModel.saveClipboardImagesEnabled ? .on : .off
    }

    @objc private func revealScreenshots() {
        ScreenshotVault.reveal()
    }

    @objc private func revealSnippets() {
        SnippetStore.reveal()
    }

    private var launchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        do {
            if launchAtLoginEnabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("VoidBar: launch-at-login failed: \(error.localizedDescription)")
        }
        sender.state = launchAtLoginEnabled ? .on : .off
    }
}

extension Bundle {
    var shortVersion: String {
        (infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
    }
}


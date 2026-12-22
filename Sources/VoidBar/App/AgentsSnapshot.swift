#if DEBUG
import AppKit
import SwiftUI

/// Debug builds only: renders the real panel on the Agents tab, fed by the
/// live hook feed, to PNG files — the open panel and the folded island — every
/// couple of seconds, then quits. For checking the tab against real sessions
/// without hovering the notch.
///
///     VOIDBAR_AGENTS_SNAPSHOT=/tmp/shots [VOIDBAR_AGENTS_SNAPSHOT_SECONDS=60] VoidBar
///
/// Preferences are rendered too. With VOIDBAR_AGENTS_SNAPSHOT_SETUP=1 it sets
/// the hooks up after four seconds, as the button does: point HOME and
/// CFFIXED_USER_HOME at a made-up home folder first. With
/// VOIDBAR_AGENTS_SNAPSHOT_DENY=1 it denies each request after a few seconds.
@MainActor
enum AgentsSnapshot {
    static let environmentKey = "VOIDBAR_AGENTS_SNAPSHOT"

    static func requestedDirectory() -> URL? {
        guard let path = ProcessInfo.processInfo.environment[environmentKey], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    private static var windows: [(name: String, window: NSWindow, vm: NotchViewModel)] = []

    static func run(_ app: NSApplication, into directory: URL) {
        app.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let seconds = Double(ProcessInfo.processInfo.environment["VOIDBAR_AGENTS_SNAPSHOT_SECONDS"] ?? "") ?? 60
        let suite = "dev.xand0.VoidBar.agents-snapshot"
        UserDefaults().removePersistentDomain(forName: suite)

        for open in [true, false] {
            guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
            let geometry = NotchGeometry(
                screen: screen, notchSize: CGSize(width: 185, height: 32),
                notchCenterX: screen.frame.midX, isPhysical: true
            )
            let vm = NotchViewModel(geometry: geometry)
            vm.tabManager = TabManager(defaults: UserDefaults(suiteName: suite) ?? .standard)
            if let index = vm.tabManager.configs.firstIndex(where: { $0.id == .agents }) {
                vm.tabManager.configs[index].isEnabled = true
            }
            vm.tab = .agents
            vm.isOpen = open
            // One socket, one owner: the open panel answers.
            vm.agents.start(answersAsks: open)
            let size = geometry.windowSize
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.backgroundColor = NSColor(white: 0.12, alpha: 1)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = NSHostingView(rootView:
                NotchContentView(vm: vm).frame(width: size.width, height: size.height)
            )
            // On screen so SwiftUI lays out and animates, but invisible.
            window.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 1)
            window.alphaValue = 0.01
            window.orderFrontRegardless()
            windows.append((open ? "open" : "island", window, vm))
        }

        let settings = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 440, height: 680),
                                styleMask: .titled, backing: .buffered, defer: false)
        settings.isReleasedWhenClosed = false
        settings.appearance = NSAppearance(named: .darkAqua)
        if let vm = windows.first?.vm {
            settings.contentView = NSHostingView(rootView: SettingsView(tabManager: vm.tabManager))
            settings.alphaValue = 0.01
            settings.orderFrontRegardless()
            windows.append(("settings", settings, vm))
        }
        let setsUp = ProcessInfo.processInfo.environment["VOIDBAR_AGENTS_SNAPSHOT_SETUP"] == "1"

        var frame = 0
        let started = Date()
        let timer = Timer(timeInterval: 2, repeats: true) { timer in
            MainActor.assumeIsolated {
                frame += 1
                if let agents = windows.first?.vm.agents, let ask = agents.asks.first,
                   ProcessInfo.processInfo.environment["VOIDBAR_AGENTS_SNAPSHOT_DENY"] == "1",
                   Date().timeIntervalSince(ask.receivedAt) > 5 {
                    agents.answer(ask, .deny)
                }
                if setsUp, frame == 2 { AgentHookSetup.shared.run(.install) }
                for entry in windows {
                    guard let view = entry.window.contentView,
                          let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                    view.cacheDisplay(in: view.bounds, to: rep)
                    let name = String(format: "agents-%@-%03d.png", entry.name, frame)
                    try? rep.representation(using: .png, properties: [:])?
                        .write(to: directory.appendingPathComponent(name))
                }
                if Date().timeIntervalSince(started) > seconds {
                    timer.invalidate()
                    NSApp.terminate(nil)
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        app.run()
    }
}
#endif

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
///
/// VOIDBAR_AGENTS_SNAPSHOT_T3=1 connects to the T3 Code server T3CODE_HOME
/// points at, allows what its threads ask, picks the first option of their
/// questions, and disconnects at the end. Never aim it at your own T3 Code.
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
            settings.contentView = NSHostingView(rootView: SettingsView(tabManager: vm.tabManager, tickTick: TickTickStore(defaults: UserDefaults(suiteName: "dev.xand0.VoidBar.snapshot") ?? .standard)))
            settings.alphaValue = 0.01
            settings.orderFrontRegardless()
            windows.append(("settings", settings, vm))
        }
        let setsUp = ProcessInfo.processInfo.environment["VOIDBAR_AGENTS_SNAPSHOT_SETUP"] == "1"

        let usesT3 = ProcessInfo.processInfo.environment["VOIDBAR_AGENTS_SNAPSHOT_T3"] == "1"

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
                if usesT3, let agents = windows.first?.vm.agents {
                    driveT3(agents, frame: frame, remaining: seconds - Date().timeIntervalSince(started))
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

    private static var said: String?
    private static var stopped = false

    /// Connects, settles what threads ask, sends one finished thread a message,
    /// stops the turn it starts, and disconnects: each through the same calls
    /// as the buttons.
    private static func driveT3(_ agents: AgentActivityStore, frame: Int, remaining: TimeInterval) {
        let t3 = agents.t3
        print(String(format: "%03d", frame), t3.status, "problem:", t3.problem.map { "\($0)" } ?? "none", "failed:", t3.actionFailed,
              agents.sessions.map { "\($0.source.rawValue)[\($0.task ?? "")|\($0.recordedState)|\($0.lastTool?.label ?? "-")|helpers \($0.runningSubagents)]" },
              "asks", agents.asks.map { "\($0.source.rawValue):\($0.tool):\($0.text.prefix(40))" })
        fflush(stdout)
        if frame == 1 { t3.connect() }
        if remaining < 6 { return t3.disconnect() }
        if let ask = agents.asks.first(where: { $0.t3 != nil }), let request = ask.t3 {
            guard Date().timeIntervalSince(ask.receivedAt) > 6 else { return }
            switch request.kind {
            case .approval: agents.answer(ask, .allow)
            case .questions(let questions):
                t3.answer(request, Dictionary(uniqueKeysWithValues: questions.map {
                    ($0.id, $0.multiSelect ? .many([$0.options.first?.value ?? ""]) : .one($0.options.first?.value ?? "ok"))
                }))
            case .elsewhere: break
            }
            return
        }
        let threads = agents.sessions.filter { $0.source == .t3 }
        if said == nil, frame > 12, let idle = threads.first(where: { $0.recordedState == .done }) {
            said = idle.id
            agents.focusedID = idle.id
            Task { print("say:", await t3.say("Count from 1 to 400, one number per line. No tools.", to: idle)) }
        } else if let said, !stopped, let busy = threads.first(where: { $0.id == said && $0.t3?.runID != nil }) {
            stopped = true
            t3.stopRun(busy)
        }
    }
}
#endif

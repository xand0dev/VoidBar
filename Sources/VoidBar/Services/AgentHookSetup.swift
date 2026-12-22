import Foundation

/// One tool's settings file and whether VoidBar's hook is registered in it.
struct AgentHookTarget: Decodable, Equatable, Identifiable {
    enum State: String, Decodable {
        case installed, partial, missing
        /// Not valid JSON, not readable, not writable: left as it was.
        case invalid, unreadable, unwritable
    }

    let source: AgentSource
    let path: String
    let state: State

    var id: String { path }
    var isBroken: Bool { [.invalid, .unreadable, .unwritable].contains(state) }
}

/// Registers the agent hook in Claude Code and Codex. The editing is done by
/// `setup-hooks.py`, shipped in the bundle: the hook needs Python anyway, and
/// unlike `JSONSerialization` it keeps the order of keys in the user's file.
@MainActor
final class AgentHookSetup: ObservableObject {
    static let shared = AgentHookSetup()

    enum Action: String { case status, install, remove }

    @Published private(set) var targets: [AgentHookTarget] = []
    @Published private(set) var checked = false
    @Published private(set) var busy = false
    /// `/usr/bin/python3` is a stub until Apple's command line tools are in
    /// place, and running it would only raise an installer dialog.
    @Published private(set) var needsTools = false
    @Published private(set) var failed = false

    var complete: Bool { !targets.isEmpty && targets.allSatisfy { $0.state == .installed } }
    var registered: Bool { targets.contains { $0.state == .installed || $0.state == .partial } }
    var hasCodexHook: Bool { targets.contains { $0.source == .codex && $0.state == .installed } }

    /// Whether this Mac has a tool to set up at all.
    nonisolated static func toolsFound(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        [".claude", ".codex"].contains { FileManager.default.fileExists(atPath: home.appendingPathComponent($0).path) }
    }

    nonisolated static var toolsMessage: String {
        localized("The hook runs on Python from Apple's command line tools, which are not installed.")
    }
    nonisolated static var failedMessage: String {
        localized("The setup did not run. Try again.")
    }

    func run(_ action: Action) {
        #if DEBUG
        if showsDemo { return }
        #endif
        guard !busy else { return }
        guard let script = Bundle.main.url(forResource: "setup-hooks", withExtension: "py", subdirectory: "hooks") else {
            failed = action != .status
            checked = true
            return
        }
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { Self.execute(script, action) }.value
            busy = false
            checked = true
            needsTools = result == .needsTools
            failed = result == .failed
            if case .targets(let found) = result { targets = found }
        }
    }

    /// Opens Apple's own installer for the command line tools.
    func installTools() {
        _ = Self.output("/usr/bin/xcode-select", ["--install"])
    }

    enum Result: Equatable, Sendable {
        case targets([AgentHookTarget]), needsTools, failed
    }

    nonisolated static func execute(_ script: URL, _ action: Action,
                                    home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Result {
        guard output("/usr/bin/xcode-select", ["-p"]) != nil else { return .needsTools }
        let arguments = ["-I", script.path, action.rawValue, "--home", home.path]
        guard let data = output("/usr/bin/python3", arguments),
              let report = try? JSONDecoder().decode(Report.self, from: data) else { return .failed }
        return .targets(report.targets)
    }

    private struct Report: Decodable { let targets: [AgentHookTarget] }

    /// Standard output, or nil when the command did not end well.
    nonisolated private static func output(_ path: String, _ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    #if DEBUG
    private var showsDemo = false

    /// Capture-only: a made-up state. See `DemoCapture`.
    func showDemo(_ targets: [AgentHookTarget]) {
        showsDemo = true
        checked = true
        self.targets = targets
    }
    #endif
}

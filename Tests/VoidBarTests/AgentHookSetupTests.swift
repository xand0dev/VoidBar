import XCTest
@testable import VoidBar

/// Runs the real script against made-up home folders, never the user's own.
final class AgentHookSetupTests: XCTestCase {
    private var home: URL!
    private let script = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Scripts/hooks/setup-hooks.py")

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("voidbar hooks \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: home) }

    private func write(_ path: String, _ text: String) throws {
        let url = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: home.appendingPathComponent(path), encoding: .utf8)
    }

    private func run(_ action: AgentHookSetup.Action) throws -> [AgentHookTarget] {
        guard case .targets(let targets) = AgentHookSetup.execute(script, action, home: home) else {
            XCTFail("The script did not report"); return []
        }
        return targets
    }

    private let settings = """
    {
        "zeta": 0.1,
        "hooks": {
            "PreToolUse": [
                {
                    "matcher": "Bash",
                    "hooks": [
                        {
                            "type": "command",
                            "command": "echo \\"їжак/€\\""
                        }
                    ]
                }
            ]
        },
        "alpha": true
    }

    """

    func testInstallKeepsOtherHooksAndRemoveRestoresTheFile() throws {
        try write(".claude/settings.json", settings)
        try write(".codex/config.toml", "")
        XCTAssertEqual(try run(.status).map(\.state), [.missing, .missing])
        XCTAssertEqual(try read(".claude/settings.json"), settings)

        XCTAssertEqual(try run(.install).map(\.state), [.installed, .installed])
        let once = try read(".claude/settings.json")
        XCTAssertTrue(once.contains("\"matcher\": \"Bash\""))
        XCTAssertTrue(once.contains("claude-cli || true"))
        XCTAssertEqual(try read(".claude/settings.json.voidbar-backup"), settings)

        _ = try run(.install)
        XCTAssertEqual(try read(".claude/settings.json"), once, "A second install changes nothing")

        XCTAssertEqual(try run(.remove).map(\.state), [.missing, .missing])
        XCTAssertEqual(try read(".claude/settings.json"), settings, "Order, indent and other hooks survive")
    }

    func testAFileThatIsNotJSONIsLeftAlone() throws {
        try write(".claude/settings.json", "{ // mine\n}")
        XCTAssertEqual(try run(.install).map(\.state), [.invalid])
        XCTAssertEqual(try read(".claude/settings.json"), "{ // mine\n}")
    }

    func testAManualSetupIsReplacedByTheCopyVoidBarUpdates() throws {
        let manual = #"{"hooks": {"Stop": [{"hooks": [{"type": "command", "command": "/usr/bin/python3 ~/.claude/hooks/agent-events.py claude-cli"}]}]}}"#
        try write(".claude/settings.json", manual)
        XCTAssertEqual(try run(.status).map(\.state), [.missing], "Its script is not there")
        try write(".claude/hooks/agent-events.py", "")
        XCTAssertEqual(try run(.status).map(\.state), [.partial])
        XCTAssertEqual(try run(.install).map(\.state), [.installed])
        XCTAssertFalse(try read(".claude/settings.json").contains("~/.claude/hooks"))
    }

    func testASymlinkedSettingsFileStaysASymlink() throws {
        try write("dotfiles/claude.json", "{}")
        try write(".claude/.keep", "")
        let link = home.appendingPathComponent(".claude/settings.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: home.appendingPathComponent("dotfiles/claude.json"))
        XCTAssertEqual(try run(.install).map(\.state), [.installed])
        XCTAssertNoThrow(try FileManager.default.destinationOfSymbolicLink(atPath: link.path))
        XCTAssertTrue(try read("dotfiles/claude.json").contains("agent-events.py"))
    }

    /// The registered command itself: it writes the feed, and once the script
    /// is gone it still exits 0 rather than blocking the agent.
    func testTheRegisteredCommandRuns() throws {
        try write(".claude/settings.json", "")
        _ = try run(.install)
        let object = try JSONSerialization.jsonObject(with: Data(read(".claude/settings.json").utf8)) as? [String: Any]
        let groups = (object?["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]]
        let command = try XCTUnwrap((groups?.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String)

        XCTAssertEqual(try shell("echo '{\"hook_event_name\":\"PreToolUse\",\"session_id\":\"s\"}' | \(command)"), 0)
        XCTAssertTrue(try read("Library/Application Support/VoidBar/agents/events.jsonl").contains("\"src\":\"claude-cli\""))

        try FileManager.default.removeItem(at: home.appendingPathComponent("Library/Application Support/VoidBar/hooks"))
        XCTAssertEqual(try shell("echo '{}' | \(command)"), 0)
    }

    private func shell(_ command: String) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin"]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}

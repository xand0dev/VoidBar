import XCTest
@testable import VoidBar

/// The real hook script on one end, the app's socket on the other.
final class AgentAskServerTests: XCTestCase {
    private var home: URL!
    private var server: AgentAskServer!
    private let script = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Scripts/hooks/agent-events.py")

    override func setUpWithError() throws {
        // Socket paths are limited to 104 bytes.
        home = URL(fileURLWithPath: "/tmp/vb-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDown() {
        server?.stop()
        try? FileManager.default.removeItem(at: home)
    }

    private func serve(_ onChange: @escaping @Sendable ([AgentAsk]) -> Void) {
        let path = home.appendingPathComponent("Library/Application Support/VoidBar/agents/ask.sock").path
        server = AgentAskServer(path: path, onChange: onChange)
        XCTAssertTrue(server.start())
    }

    private func hook(_ source: String = "claude-cli", tool: String = "Bash",
                      input: String = #"{"command":"rm -rf build && echo done","description":"Tidy up"}"#) throws -> (Process, Pipe) {
        let process = Process(), stdin = Pipe(), stdout = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = [script.path, source]
        process.environment = ["HOME": home.path]
        process.standardInput = stdin
        process.standardOutput = stdout
        try process.run()
        stdin.fileHandleForWriting.write(Data(#"{"hook_event_name":"PermissionRequest","session_id":"s1","tool_name":"\#(tool)","tool_input":\#(input)}"#.utf8))
        try stdin.fileHandleForWriting.close()
        return (process, stdout)
    }

    private func behavior(_ pipe: Pipe) throws -> String? {
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard !data.isEmpty else { return nil }
        let output = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let specific = output?["hookSpecificOutput"] as? [String: Any]
        return (specific?["decision"] as? [String: Any])?["behavior"] as? String
    }

    func testAnswersReachTheHook() throws {
        for answer in [AgentAskServer.Answer.allow, .deny] {
            let asked = expectation(description: "asked"), gone = expectation(description: "gone")
            nonisolated(unsafe) var seen: AgentAsk?
            serve { asks in
                if let ask = asks.first { seen = ask; asked.fulfill() } else { gone.fulfill() }
            }
            let (process, stdout) = try hook()
            wait(for: [asked], timeout: 10)
            XCTAssertEqual(seen?.text, "rm -rf build && echo done")
            XCTAssertEqual(seen?.agentID, "claude-cli/s1")
            server.answer(try XCTUnwrap(seen).id, answer)
            XCTAssertEqual(try behavior(stdout), answer.rawValue)
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
            wait(for: [gone], timeout: 5)
            server.stop()
        }
    }

    /// Claude Code ends the hook once it is answered there.
    func testAnEndedHookTakesItsRequestAway() throws {
        let asked = expectation(description: "asked"), gone = expectation(description: "gone")
        serve { $0.isEmpty ? gone.fulfill() : asked.fulfill() }
        let (process, _) = try hook()
        wait(for: [asked], timeout: 10)
        process.terminate()
        wait(for: [gone], timeout: 5)
    }

    func testQuittingAnswersNothing() throws {
        let asked = expectation(description: "asked")
        serve { if !$0.isEmpty { asked.fulfill() } }
        let (_, stdout) = try hook()
        wait(for: [asked], timeout: 10)
        server.stop()
        XCTAssertNil(try behavior(stdout))
    }

    func testNoAnswerWithoutTheAppOrForOtherPrompts() throws {
        XCTAssertNil(try behavior(hook().1), "VoidBar is not running")
        serve { _ in XCTFail("Not a yes-or-no request") }
        XCTAssertNil(try behavior(hook("codex").1))
        XCTAssertNil(try behavior(hook(tool: "AskUserQuestion").1))
        XCTAssertNil(try behavior(hook(input: #"{"command":"\#(String(repeating: "x", count: 30_000))"}"#).1))
    }

    func testHiddenCharactersAreSpelledOut() {
        XCTAssertEqual(AgentAskCard.visible("ls\u{202E}\u{1B}[2K\nпривіт"), "ls<U+202E><U+1B>[2K\nпривіт")
    }
}

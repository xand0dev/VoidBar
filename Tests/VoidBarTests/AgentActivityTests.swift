import XCTest
@testable import VoidBar

final class AgentActivityTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_797_000_000)

    private func line(_ ev: String, at offset: TimeInterval = 0, sid: String = "s1",
                      src: String = "claude-cli", extra: String = "") -> String {
        let ts = t0.timeIntervalSince1970 + offset
        return #"{"v":1,"ts":\#(ts),"src":"\#(src)","sid":"\#(sid)","ev":"\#(ev)","cwd":"/dev/VoidBar","proj":"VoidBar"\#(extra)}"#
    }

    private func feed(_ lines: [String]) -> AgentFeed {
        var feed = AgentFeed()
        feed.apply(lines: Substring(lines.joined(separator: "\n")))
        return feed
    }

    private func session(_ lines: [String], sid: String = "s1", src: String = "claude-cli") throws -> AgentSession {
        try XCTUnwrap(feed(lines).sessions["\(src)/\(sid)"])
    }

    // MARK: Parsing

    func testParsesFeedLine() throws {
        let event = try XCTUnwrap(AgentEvent.parse(Substring(line(
            "PreToolUse", at: 1.5, src: "codex",
            extra: #","tool":"Bash","sum":"swift test","aid":"a1","atype":"Explore""#
        ))))
        XCTAssertEqual(event.source, .codex)
        XCTAssertEqual(event.sessionID, "s1")
        XCTAssertEqual(event.name, "PreToolUse")
        XCTAssertEqual(event.tool, "Bash")
        XCTAssertEqual(event.summary, "swift test")
        XCTAssertEqual(event.agentID, "a1")
        XCTAssertEqual(event.agentType, "Explore")
        XCTAssertEqual(event.project, "VoidBar")
        XCTAssertEqual(event.time.timeIntervalSince1970, t0.timeIntervalSince1970 + 1.5, accuracy: 0.001)
    }

    func testRejectsBrokenLines() {
        XCTAssertNil(AgentEvent.parse("not json"))
        XCTAssertNil(AgentEvent.parse(#"{"ts":1,"sid":"x"}"#))            // no event
        XCTAssertNil(AgentEvent.parse(#"{"ts":1,"ev":"Stop"}"#))           // no session
        XCTAssertNil(AgentEvent.parse(#"{"sid":"x","ev":"Stop"}"#))        // no time
        // Unknown source falls back rather than dropping the event.
        XCTAssertEqual(AgentEvent.parse(#"{"ts":1,"sid":"x","ev":"Stop","src":"other"}"#)?.source, .claudeCLI)
    }

    // MARK: State derivation

    func testTurnGoesThinkingWorkingThinkingDone() throws {
        var lines = [line("SessionStart"), line("UserPromptSubmit", at: 1, extra: #","task":"Fix the build""#)]
        XCTAssertEqual(try session(lines).recordedState, .thinking)
        XCTAssertEqual(try session(lines).task, "Fix the build")

        lines.append(line("PreToolUse", at: 2, extra: #","tool":"Bash","sum":"swift build""#))
        var s = try session(lines)
        XCTAssertEqual(s.recordedState, .working)
        XCTAssertEqual(s.lastTool, ToolActivity(name: "Bash", summary: "swift build", running: true))

        lines.append(line("PostToolUse", at: 5, extra: #","tool":"Bash""#))
        s = try session(lines)
        XCTAssertEqual(s.recordedState, .thinking)
        XCTAssertEqual(s.lastTool?.running, false)

        lines.append(line("Stop", at: 9))
        s = try session(lines)
        XCTAssertEqual(s.recordedState, .done)
        XCTAssertEqual(s.turnStartedAt, t0.addingTimeInterval(1))
        XCTAssertEqual(s.turnEndedAt, t0.addingTimeInterval(9))
    }

    func testJourneyCountsWhatTheSessionDid() throws {
        let s = try session([
            line("UserPromptSubmit", at: 0, extra: #","task":"Fix the build""#),
            line("PreToolUse", at: 1, extra: #","tool":"Read","sum":"A.swift""#),
            line("PreToolUse", at: 2, extra: #","tool":"Edit","sum":"A.swift""#),
            line("PreToolUse", at: 3, extra: #","tool":"Edit","sum":"A.swift""#),
            line("PreToolUse", at: 4, extra: #","tool":"Agent","sub":"Explore","sum":"Look around""#),
            line("SubagentStart", at: 5, extra: #","aid":"a1","atype":"Explore""#),
            line("PreToolUse", at: 6, extra: #","tool":"Grep","sum":"hooks","aid":"a1""#),
            line("SubagentStop", at: 7, extra: #","aid":"a1""#),
            line("PostToolUseFailure", at: 8, extra: #","tool":"Bash""#),
            line("Stop", at: 10),
            // Automated prompts are not the user asking: not counted.
            line("UserPromptSubmit", at: 11, extra: #","auto":true"#),
        ])
        let journey = s.journey
        XCTAssertEqual(journey.prompts, 1)
        XCTAssertEqual(journey.turnsDone, 1)
        XCTAssertEqual(journey.toolCalls, 5)
        XCTAssertEqual(journey.toolCounts["Edit"], 2)
        XCTAssertEqual(journey.filesEdited, ["A.swift"])
        XCTAssertEqual(journey.subagentsLaunched, 1)
        XCTAssertEqual(journey.failures, 1)
        XCTAssertEqual(journey.activeSeconds, 10, accuracy: 0.001)
        XCTAssertEqual(journey.steps.first?.kind, .prompt)
        XCTAssertEqual(journey.steps.last?.kind, .done)
        XCTAssertEqual(journey.steps.first(where: { $0.title == "Grep" })?.nested, true)
    }

    func testJourneyKeepsOnlyRecentSteps() {
        var journey = AgentJourney()
        for index in 0..<(AgentJourney.keptSteps + 10) {
            journey.add(.tool, "Bash", "\(index)", at: t0)
        }
        XCTAssertEqual(journey.steps.count, AgentJourney.keptSteps)
        XCTAssertEqual(journey.steps.first?.detail, "10")
    }

    func testPermissionHoldsWaitingUntilToolRuns() throws {
        var lines = [
            line("UserPromptSubmit", at: 0, extra: #","task":"Deploy""#),
            line("PreToolUse", at: 1, extra: #","tool":"Bash","sum":"rm -rf build""#),
            line("PermissionRequest", at: 1.1, extra: #","tool":"Bash","sum":"rm -rf build""#),
            line("Notification", at: 1.2, extra: #","ntype":"permission_prompt","msg":"Claude needs your permission to use Bash""#),
        ]
        var s = try session(lines)
        XCTAssertEqual(s.recordedState, .waiting)
        XCTAssertEqual(s.waitingReason, "Bash · rm -rf build")
        XCTAssertEqual(AgentSummary(sessions: [s], now: t0.addingTimeInterval(2)).waiting, 1)

        lines.append(line("PostToolUse", at: 20, extra: #","tool":"Bash""#))
        s = try session(lines)
        XCTAssertEqual(s.recordedState, .thinking)
        XCTAssertNil(s.waitingReason)
    }

    func testNotificationWithoutTypeStillDetectsPermission() throws {
        let s = try session([line("Notification", extra: #","msg":"Claude needs your permission to use Edit""#)])
        XCTAssertEqual(s.recordedState, .waiting)
    }

    func testIdlePromptAfterStopKeepsDone() throws {
        let s = try session([
            line("UserPromptSubmit"), line("Stop", at: 3),
            line("Notification", at: 63, extra: #","ntype":"idle_prompt","msg":"Claude is waiting for your input""#),
        ])
        XCTAssertEqual(s.recordedState, .done)
    }

    func testSubagentsFormATreeAndDeferStop() throws {
        var lines = [
            line("UserPromptSubmit", extra: #","task":"Review the PR""#),
            line("PreToolUse", at: 1, extra: #","tool":"Agent","sum":"Find the hooks","sub":"Explore""#),
            line("PreToolUse", at: 1.1, extra: #","tool":"Agent","sum":"Write the tests","sub":"general-purpose""#),
            line("SubagentStart", at: 1.2, extra: #","aid":"a2","atype":"general-purpose""#),
            line("SubagentStart", at: 1.3, extra: #","aid":"a1","atype":"Explore""#),
            line("PreToolUse", at: 2, extra: #","aid":"a1","atype":"Explore","tool":"Grep","sum":"hook_event_name""#),
        ]
        var s = try session(lines)
        XCTAssertEqual(s.recordedState, .working)
        XCTAssertEqual(s.runningSubagents, 2)
        let explore = try XCTUnwrap(s.subagents.first { $0.id == "a1" })
        XCTAssertEqual(explore.task, "Find the hooks", "matched to its launch by type, not by order")
        XCTAssertEqual(explore.lastTool?.label, "Grep · hook_event_name")
        XCTAssertEqual(s.subagents.first { $0.id == "a2" }?.task, "Write the tests")
        // The parent's own last tool is the launch, not the child's grep.
        XCTAssertEqual(s.lastTool?.name, "Agent")

        // A Stop raised inside a child is not the session finishing.
        lines.append(line("Stop", at: 3, extra: #","aid":"a1""#))
        XCTAssertEqual(try session(lines).recordedState, .working)

        // The root Stop while children still run is deferred …
        lines.append(line("SubagentStop", at: 4, extra: #","aid":"a1","atype":"Explore""#))
        lines.append(line("Stop", at: 5))
        s = try session(lines)
        XCTAssertEqual(s.recordedState, .working)
        XCTAssertTrue(s.stopDeferred)
        XCTAssertEqual(s.runningSubagents, 1)

        // … until the last one finishes.
        lines.append(line("SubagentStop", at: 8, extra: #","aid":"a2","atype":"general-purpose""#))
        s = try session(lines)
        XCTAssertEqual(s.recordedState, .done)
        XCTAssertEqual(s.visibleSubagents.count, 2, "finished children stay visible for the turn")

        // A new prompt clears the finished children.
        lines.append(line("UserPromptSubmit", at: 30, extra: #","task":"Next""#))
        XCTAssertTrue(try session(lines).subagents.isEmpty)
    }

    func testBackgroundResultsDoNotReplaceTheTask() throws {
        let s = try session([
            line("UserPromptSubmit", extra: #","task":"Review the PR""#),
            line("PreToolUse", at: 1, extra: #","tool":"Agent","sum":"Read app","sub":"Explore""#),
            line("SubagentStart", at: 1.1, extra: #","aid":"a1","atype":"Explore""#),
            line("PostToolUse", at: 1.2, extra: #","tool":"Agent""#),
            line("Stop", at: 2),
            line("UserPromptSubmit", at: 3, extra: #","auto":1"#),
        ])
        XCTAssertEqual(s.task, "Review the PR")
        XCTAssertEqual(s.turnStartedAt, t0)
        XCTAssertEqual(s.recordedState, .working, "the background child is still running")
        XCTAssertEqual(s.subagents.count, 1)
    }

    func testPermissionInsideSubagentMarksSessionWaiting() throws {
        let s = try session([
            line("UserPromptSubmit"),
            line("SubagentStart", at: 1, extra: #","aid":"a1","atype":"Plan""#),
            line("PermissionRequest", at: 2, extra: #","aid":"a1","tool":"WebFetch","sum":"example.com""#),
        ])
        XCTAssertEqual(s.recordedState, .waiting)
        XCTAssertEqual(s.waitingReason, "WebFetch · example.com")
    }

    func testTimeoutsAndVisibility() throws {
        let working = try session([line("UserPromptSubmit"), line("PreToolUse", at: 1, extra: #","tool":"Bash""#)])
        XCTAssertEqual(working.state(at: t0.addingTimeInterval(60)), .working)
        XCTAssertEqual(working.state(at: t0.addingTimeInterval(20 * 60)), .idle, "a silent session went away")
        XCTAssertTrue(working.isVisible(at: t0.addingTimeInterval(20 * 60)))
        XCTAssertFalse(working.isVisible(at: t0.addingTimeInterval(2 * 3600)))

        let waiting = try session([line("PermissionRequest", extra: #","tool":"Bash""#)])
        XCTAssertEqual(waiting.state(at: t0.addingTimeInterval(30 * 60)), .waiting)

        let ended = try session([line("UserPromptSubmit"), line("SessionEnd", at: 2)])
        XCTAssertFalse(ended.isVisible(at: t0.addingTimeInterval(3)))
    }

    func testSourcesAreSeparateAndOrderedByUrgency() {
        let feed = feed([
            line("UserPromptSubmit", at: 0, sid: "a", src: "claude-cli"),
            line("UserPromptSubmit", at: 0, sid: "a", src: "claude-app"),
            line("PermissionRequest", at: 1, sid: "a", src: "claude-app", extra: #","tool":"Bash""#),
            line("UserPromptSubmit", at: 2, sid: "c", src: "codex"),
            line("Stop", at: 3, sid: "c", src: "codex"),
        ])
        XCTAssertEqual(feed.sessions.count, 3, "the same id under two sources is two sessions")
        let visible = feed.visible(at: t0.addingTimeInterval(5))
        XCTAssertEqual(visible.map(\.id), ["claude-app/a", "claude-cli/a", "codex/c"])
        let summary = AgentSummary(sessions: visible, now: t0.addingTimeInterval(5))
        XCTAssertEqual(summary.waiting, 1)
        XCTAssertEqual(summary.active, 1)
    }

    func testOrderIsStableWhileTwoSessionsWork() {
        var feed = feed([
            line("UserPromptSubmit", at: 0, sid: "old"),
            line("UserPromptSubmit", at: 5, sid: "new"),
        ])
        let first = feed.visible(at: t0.addingTimeInterval(6)).map(\.sessionID)
        feed.apply(lines: Substring(line("PreToolUse", at: 7, sid: "old", extra: #","tool":"Bash""#)))
        XCTAssertEqual(feed.visible(at: t0.addingTimeInterval(8)).map(\.sessionID), first)
        XCTAssertEqual(first, ["new", "old"])
    }

    // MARK: Reading the file

    func testTailReadsAppendsAndStartsOverAfterTrim() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("voidbar-feed-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        try (line("UserPromptSubmit") + "\n").write(to: url, atomically: false, encoding: .utf8)
        let tail = AgentFeedTail(url: url)
        XCTAssertTrue(tail.poll())
        XCTAssertEqual(tail.feed.sessions["claude-cli/s1"]?.recordedState, .thinking)
        XCTAssertFalse(tail.poll(), "nothing new")

        // A half-written line waits for its newline.
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        let partial = line("Stop", at: 2)
        try handle.write(contentsOf: Data(partial.prefix(20).utf8))
        XCTAssertFalse(tail.poll())
        try handle.write(contentsOf: Data((partial.dropFirst(20) + "\n").utf8))
        try handle.close()
        XCTAssertTrue(tail.poll())
        XCTAssertEqual(tail.feed.sessions["claude-cli/s1"]?.recordedState, .done)

        // The hook trims by replacing the file: start over from the new one.
        try (line("UserPromptSubmit", sid: "s2") + "\n").write(to: url, atomically: true, encoding: .utf8)
        XCTAssertTrue(tail.poll())
        XCTAssertNil(tail.feed.sessions["claude-cli/s1"])
        XCTAssertNotNil(tail.feed.sessions["claude-cli/s2"])
    }

    // MARK: Codex logs

    func testCodexRolloutFallback() throws {
        let head = #"{"timestamp":"2026-12-21T10:00:00.000Z","type":"session_meta","payload":{"id":"abc","session_id":"abc","cwd":"/Users/me/wp-zero-audit"}}"#
        let tail = [
            #"{"timestamp":"2026-12-21T10:00:01.000Z","type":"event_msg","payload":{"type":"task_started"}}"#,
            #"{"timestamp":"2026-12-21T10:00:01.100Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"<environment_context>x</environment_context>\nAudit the plugin"}]}}"#,
            #"{"timestamp":"2026-12-21T10:00:02.000Z","type":"response_item","payload":{"type":"function_call","name":"exec_command"}}"#,
        ].joined(separator: "\n")
        let modified = Date()
        var s = try XCTUnwrap(CodexRolloutActivity.session(head: head, tail: tail, modified: modified, now: modified))
        XCTAssertEqual(s.id, "codex/abc")
        XCTAssertEqual(s.project, "wp-zero-audit")
        XCTAssertEqual(s.task, "Audit the plugin")
        XCTAssertEqual(s.recordedState, .working)
        XCTAssertEqual(s.lastTool?.name, "exec_command")
        XCTAssertTrue(s.fromRolloutLog)

        let finished = tail + "\n" + #"{"timestamp":"2026-12-21T10:00:09.000Z","type":"event_msg","payload":{"type":"task_complete"}}"#
        s = try XCTUnwrap(CodexRolloutActivity.session(head: head, tail: finished, modified: modified, now: modified))
        XCTAssertEqual(s.recordedState, .done)

        // A log quiet mid-turn belongs to a closed session.
        s = try XCTUnwrap(CodexRolloutActivity.session(
            head: head, tail: tail, modified: modified, now: modified.addingTimeInterval(600)))
        XCTAssertEqual(s.recordedState, .idle)

        // Hook sessions win over the log for the same id.
        var hooks = AgentFeed()
        hooks.apply(lines: Substring(line("UserPromptSubmit", sid: "abc", src: "codex")))
        let visible = hooks.visible(at: t0.addingTimeInterval(1), extra: [s])
        XCTAssertEqual(visible.count, 1)
        XCTAssertFalse(visible[0].fromRolloutLog)
    }

    // MARK: The hook script

    /// Runs the shipped hook with a throwaway HOME and reads what it wrote.
    func testHookScriptWritesRedactedCompactEvents() throws {
        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("scripts/hooks/agent-events.py")
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/python3") else {
            throw XCTSkip("no /usr/bin/python3")
        }
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("voidbar-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)

        func run(_ json: String, source: String) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            process.arguments = [script.path, source]
            process.environment = ["HOME": home.path]
            let input = Pipe()
            let output = Pipe()
            process.standardInput = input
            process.standardOutput = output
            try process.run()
            input.fileHandleForWriting.write(Data(json.utf8))
            try input.fileHandleForWriting.close()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
            XCTAssertTrue(output.fileHandleForReading.readDataToEndOfFile().isEmpty, "hooks must print nothing")
        }

        try run(#"{"hook_event_name":"UserPromptSubmit","session_id":"x1","cwd":"/a/VoidBar","prompt":"<system-reminder>\nThis session's memory moved\n</system-reminder>\nShip it, API_KEY=supersecret\nsecond line"}"#, source: "claude-app")
        try run(#"{"hook_event_name":"PreToolUse","session_id":"x1","cwd":"/a/VoidBar","tool_name":"Write","tool_input":{"file_path":"/a/VoidBar/secret.txt","content":"TOP SECRET BODY"}}"#, source: "claude-app")
        try run(#"{"hook_event_name":"PreToolUse","session_id":"x1","cwd":"/a/VoidBar","tool_name":"Bash","tool_input":{"command":"curl -H 'Authorization: Bearer sk-abcdefghijklmnopqrstu' https://x"}}"#, source: "codex")
        try run(#"{"hook_event_name":"UserPromptSubmit","session_id":"x1","cwd":"/a/VoidBar","prompt":"<task-notification>\n<task-id>1</task-id>\nresult text\n</task-notification>"}"#, source: "claude-app")
        try run("not json at all", source: "codex")

        let feedURL = home.appendingPathComponent("Library/Application Support/VoidBar/agents/events.jsonl")
        let text = try String(contentsOf: feedURL, encoding: .utf8)
        XCTAssertFalse(text.contains("supersecret"))
        XCTAssertFalse(text.contains("TOP SECRET BODY"))
        XCTAssertFalse(text.contains("sk-abcdefghijklmnopqrstu"))
        let events = text.split(separator: "\n").compactMap(AgentEvent.parse)
        XCTAssertEqual(events.count, 4)
        XCTAssertTrue(events[3].automated)
        XCTAssertNil(events[3].task)
        XCTAssertEqual(events[0].source, .claudeApp)
        XCTAssertEqual(events[0].task, "Ship it, API_KEY=•••")
        XCTAssertEqual(events[0].project, "VoidBar")
        XCTAssertEqual(events[1].summary, "secret.txt")
        XCTAssertEqual(events[2].source, .codex)
        XCTAssertEqual(events[2].tool, "Bash")
    }
}

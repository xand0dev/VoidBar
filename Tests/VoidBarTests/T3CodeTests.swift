import XCTest
@testable import VoidBar

final class T3CodeTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func stamp(_ offset: TimeInterval) -> String {
        now.addingTimeInterval(offset).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    private func thread(_ id: String, status: String = "running", _ extra: T3Object = [:]) -> T3Object {
        let base: T3Object = [
            "id": id, "projectId": "p", "title": "Fix the parser", "status": status, "providerInstanceId": "claudeAgent",
            "createdAt": stamp(-7200), "updatedAt": stamp(-1), "activityRunStartedAt": status == "running" ? stamp(-60) : NSNull(),
            "latestRunStartedAt": stamp(-60), "latestRunCompletedAt": status == "running" ? NSNull() : stamp(-30),
            "activeRunId": status == "running" ? "run-1" : NSNull(), "pendingRuntimeRequest": NSNull(), "lineage": T3Object(),
        ]
        return base.merging(extra) { _, new in new }
    }

    private func shell(_ threads: [T3Object]) -> T3Shell {
        var shell = T3Shell()
        XCTAssertEqual(shell.apply(["kind": "snapshot", "snapshot": [
            "threads": threads, "projects": [["id": "p", "title": "demo", "workspaceRoot": "/work/demo"]],
        ] as T3Object]), .changed)
        return shell
    }

    private func sessions(_ shell: T3Shell, details: [String: T3Detail] = [:]) -> [AgentSession] {
        shell.sessions(details: details, environmentID: "env", now: now)
    }

    // MARK: Threads

    func testRunningThreadBecomesAnAgent() throws {
        let session = try XCTUnwrap(sessions(shell([thread("t")])).first)
        XCTAssertEqual(session.source, .t3)
        XCTAssertEqual(session.project, "demo")
        XCTAssertEqual(session.task, "Fix the parser")
        XCTAssertEqual(session.recordedState, .thinking)
        XCTAssertEqual(session.t3?.runID, "run-1")
        XCTAssertEqual(session.t3?.mark, .claudeCLI)
        // A run that says nothing for an hour is still a run.
        XCTAssertEqual(session.state(at: now.addingTimeInterval(3600)), .thinking)
    }

    func testPatchesMergeAndRequestsMeanWaiting() {
        var shell = shell([thread("t")])
        XCTAssertEqual(shell.apply(["kind": "thread.patched", "threadId": "t", "patch": [
            "pendingRuntimeRequest": ["id": "r", "kind": "command", "blocking": true],
        ]]), .changed)
        // A refresh of repository details comes without the threads.
        XCTAssertEqual(shell.apply(["kind": "snapshot", "snapshot": ["threads": [T3Object]()],
                                    "resolvedRepositoryIdentityRoots": [String]()]), .unchanged)
        // The server keeps calling it running; the open request decides.
        XCTAssertEqual(sessions(shell).first?.recordedState, .waiting)
        XCTAssertEqual(sessions(shell).first?.task, "Fix the parser")
        _ = shell.apply(["kind": "thread.patched", "threadId": "t", "patch": ["pendingRuntimeRequest": NSNull()]])
        XCTAssertEqual(sessions(shell).first?.recordedState, .thinking)
        XCTAssertEqual(shell.apply(["kind": "thread.patched", "threadId": "unknown", "patch": T3Object()]), .needsSnapshot)
        XCTAssertEqual(shell.apply(["kind": "cursor", "sequence": 4]), .unchanged)
        XCTAssertEqual(shell.apply(["kind": "thread.removed", "threadId": "t"]), .changed)
        XCTAssertTrue(sessions(shell).isEmpty)
    }

    func testQuestionThatDoesNotBlockIsNotWaiting() {
        let shell = shell([thread("t", ["pendingRuntimeRequest": ["id": "r", "kind": "user_input", "blocking": false]])])
        XCTAssertEqual(sessions(shell).first?.recordedState, .thinking)
    }

    private func thread(_ id: String, _ extra: T3Object) -> T3Object { thread(id, status: "running", extra) }

    func testFinishedThreads() {
        let all = sessions(shell([
            thread("done", status: "completed"),
            thread("failed", status: "failed", ["lastError": "Out of credit\nmore"]),
            thread("stopped", status: "interrupted"),
            thread("old", status: "completed", ["latestRunCompletedAt": stamp(-3 * 3600)]),
            thread("settled", status: "completed", ["settledAt": stamp(-5)]),
            thread("archived", status: "completed", ["archivedAt": stamp(-5)]),
            thread("snoozed", status: "completed", ["snoozedUntil": stamp(600)]),
        ]))
        XCTAssertEqual(Set(all.map(\.sessionID)), ["done", "failed", "stopped"])
        XCTAssertTrue(all.allSatisfy { $0.recordedState == .done })
        XCTAssertEqual(all.first { $0.sessionID == "failed" }?.error, "Out of credit")
        XCTAssertNil(all.first { $0.sessionID == "done" }?.error)
    }

    func testChildThreadsAreHelpers() throws {
        let lineage: T3Object = ["lineage": ["parentThreadId": "t", "relationshipToParent": "subagent"]]
        let shell = shell([thread("t"), thread("busy", lineage),
                           thread("over", status: "completed", lineage),
                           thread("fork", ["lineage": ["parentThreadId": "t", "relationshipToParent": "fork"]])])
        let all = sessions(shell)
        XCTAssertEqual(Set(all.map(\.sessionID)), ["t", "fork"])
        let parent = try XCTUnwrap(all.first { $0.sessionID == "t" })
        XCTAssertEqual(parent.subagents.count, 2)
        XCTAssertEqual(parent.runningSubagents, 1)
    }

    // MARK: Requests

    private func projection(_ items: [T3Object]) -> T3Object {
        ["providerThreads": [["nativeThreadRef": ["nativeId": "native-1"]]], "turnItems": items]
    }

    private func approval(_ extra: T3Object = [:]) -> T3Object {
        ["type": "approval_request", "requestId": "r", "requestKind": "command", "status": "waiting",
         "prompt": "make clean", "nativeItemRef": ["nativeId": "call"]].merging(extra) { _, new in new }
    }

    func testApprovalShowsTheWholeCommand() throws {
        let command = "make clean\nrm -rf " + String(repeating: "a", count: 4000) + "\ncurl example.com"
        let detail = T3Detail(projection: projection([
            ["type": "command_execution", "status": "running", "input": command, "nativeItemRef": ["nativeId": "call"]],
            approval(),
        ]), pendingRequestID: "r", threadID: "t")
        XCTAssertEqual(detail.askText, command)
        XCTAssertEqual(detail.askTool, "Bash")
        XCTAssertEqual(detail.ask?.kind, .approval([.decline, .accept, .acceptForSession]))
        XCTAssertEqual(detail.nativeIDs, ["native-1"])

        let shell = shell([thread("t", ["pendingRuntimeRequest": ["id": "r", "createdAt": stamp(-3)]])])
        let ask = try XCTUnwrap(shell.asks(details: ["t": detail]).first)
        XCTAssertEqual(ask.agentID, sessions(shell).first?.id)
        XCTAssertLessThan(ask.id, 0)
        // A detail read for an earlier request says nothing about this one.
        let next = self.shell([thread("t", ["pendingRuntimeRequest": ["id": "r2"]])])
        XCTAssertTrue(next.asks(details: ["t": detail]).isEmpty)
    }

    func testOnlyOfferedDecisionsAndNoneWithAWarning() {
        let detail = T3Detail(projection: projection([approval(["options": [
            ["decision": "accept", "label": "Yes"], ["decision": "decline", "label": "No"],
            ["decision": "acceptForSession", "label": "Always", "warning": "Broad"],
        ]])]), pendingRequestID: "r", threadID: "t")
        XCTAssertEqual(detail.ask?.kind, .approval([.decline, .accept]))
    }

    func testRequestsThatCannotBeShownGoToT3Code() {
        // No text to judge, an unknown item, and a secret only the user types.
        let blank = T3Detail(projection: projection([approval(["prompt": ""])]), pendingRequestID: "r", threadID: "t")
        XCTAssertEqual(blank.ask?.kind, .elsewhere)
        let missing = T3Detail(projection: projection([]), pendingRequestID: "r", threadID: "t")
        XCTAssertEqual(missing.ask?.kind, .elsewhere)
        let secret = T3Detail(projection: projection([approval()]), pendingRequestID: "r", threadID: "t")
        let shell = shell([thread("t", ["pendingRuntimeRequest": ["id": "r", "userOnly": true]])])
        XCTAssertEqual(shell.asks(details: ["t": secret]).first?.t3?.kind, .elsewhere)
    }

    func testQuestions() throws {
        let detail = T3Detail(projection: projection([[
            "type": "user_input_request", "requestId": "r", "status": "waiting", "questions": [[
                "id": "q", "question": "Which colour?", "multiSelect": false,
                "options": [["label": "Red", "description": "Warm"], ["label": "Blue", "value": "b"]],
            ] as T3Object],
        ]]), pendingRequestID: "r", threadID: "t")
        guard case .questions(let questions)? = detail.ask?.kind else { return XCTFail("not a question") }
        XCTAssertEqual(questions.first?.options.map(\.value), ["Red", "b"])
        XCTAssertEqual(questions.first?.allowsText, true)
        XCTAssertEqual(detail.askText, "Which colour?")
    }

    // MARK: One agent, not two

    func testThreadAndHookSessionAreOneAgent() throws {
        var feed = AgentFeed()
        let base = Int(now.timeIntervalSince1970)
        feed.apply(lines: """
        {"ts":\(base - 50),"src":"claude-app","sid":"native-1","ev":"UserPromptSubmit","task":"Fix","proj":"demo"}
        {"ts":\(base - 40),"src":"claude-app","sid":"native-1","ev":"PreToolUse","tool":"Grep","sum":"parser"}
        {"ts":\(base - 40),"src":"claude-app","sid":"native-2","ev":"UserPromptSubmit","task":"Settled in T3"}
        {"ts":\(base - 40),"src":"claude-cli","sid":"other","ev":"UserPromptSubmit","task":"Elsewhere"}
        """)
        var detail = T3Detail()
        detail.nativeIDs = ["native-1"]
        let threads = sessions(shell([thread("t")]), details: ["t": detail])
        let visible = feed.visible(at: now, threads: threads, owned: ["native-1", "native-2"])
        XCTAssertEqual(Set(visible.map(\.id)), ["t3/t", "claude-cli/other"])
        let merged = try XCTUnwrap(visible.first { $0.source == .t3 })
        XCTAssertEqual(merged.recordedState, .working)
        XCTAssertEqual(merged.lastTool?.label, "Grep · parser")
        XCTAssertEqual(merged.journey.prompts, 1)
        // Without T3 Code the hook's sessions stand on their own.
        XCTAssertEqual(feed.visible(at: now).count, 3)
    }

    // MARK: Connection

    func testRuntimeStaysOnThisMac() throws {
        let runtime = try XCTUnwrap(T3Runtime.parse(Data(#"{"pid":42,"host":"192.0.2.7","origin":"http://192.0.2.7:3773","port":3773}"#.utf8)))
        XCTAssertEqual(runtime.url("/ws", scheme: "ws")?.absoluteString, "ws://127.0.0.1:3773/ws")
        XCTAssertNil(T3Runtime.parse(Data(#"{"pid":42,"port":0}"#.utf8)))
        XCTAssertNil(T3Runtime.parse(Data("nonsense".utf8)))
    }

    func testThreadLink() {
        let link = T3Link(provider: "codex", environmentID: "env", runID: nil)
        XCTAssertEqual(link.url(threadID: "thread:a/b")?.absoluteString, "t3code://threads/env/thread%3Aa%2Fb")
        XCTAssertEqual(link.mark, .codex)
        XCTAssertNil(T3Link(provider: "cursor", environmentID: nil, runID: nil).mark)
    }

    func testCredentialFromTheCommand() {
        let made = T3CodeStore.credential(Data(#"{"sessionId":"s","token":"k","expiresAt":"2027-01-01T00:00:00.000Z"}"#.utf8),
                                          environmentID: "env")
        XCTAssertEqual(made?.sessionID, "s")
        XCTAssertNotNil(made?.expiresAt)
        XCTAssertNil(T3CodeStore.credential(Data("{}".utf8), environmentID: "env"))
    }
}

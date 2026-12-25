import Foundation

// Live activity of coding agents: Claude Code (terminal and desktop app) and
// Codex, plus the threads of T3 Code (see `T3Threads.swift`). Read from the feed that `~/.claude/hooks/agent-events.py` appends to.
//
// How hook events map to a session's state follows the same reading as
// agent-notch (github.com/tosaka07/agent-notch, MIT) and CodeIsland
// (github.com/wxtsky/CodeIsland, MIT): a permission request holds the session
// in "waiting" until a tool actually runs or the user speaks again; a `Stop`
// from inside a child agent is not the root session finishing; and an idle
// notification right after `Stop` does not clobber "done". No code is copied.

/// Which subscription and tool a session belongs to.
enum AgentSource: String, CaseIterable, Codable, Identifiable {
    case claudeCLI = "claude-cli"
    case claudeApp = "claude-app"
    case codex
    /// A thread in T3 Code, whichever provider runs it.
    case t3

    var id: String { rawValue }

    var title: String {
        switch self {
        case .claudeCLI: return localized("Claude Code · Terminal")
        case .claudeApp: return localized("Claude Code · App")
        case .codex: return "Codex"
        case .t3: return "T3 Code"
        }
    }

    var symbol: String {
        switch self {
        case .claudeCLI: return "terminal"
        case .claudeApp: return "sparkle"
        case .codex: return "chevron.left.forwardslash.chevron.right"
        case .t3: return "square.stack.3d.up"
        }
    }
}

/// One line of the feed.
struct AgentEvent: Equatable {
    var time: Date
    var source: AgentSource
    var sessionID: String
    /// The hook event name, as the tool sends it ("PreToolUse", "Stop", …).
    var name: String
    var cwd: String?
    var project: String?
    /// Set when the event comes from inside a subagent.
    var agentID: String?
    var agentType: String?
    var tool: String?
    var summary: String?
    /// For an `Agent`/`Task` launch: the subagent type it asks for.
    var subagentKind: String?
    var task: String?
    var notificationType: String?
    var message: String?
    /// A prompt the agent injected itself — a background subagent or shell
    /// reporting back — rather than the user asking for something.
    var automated = false

    /// Parses one feed line; nil for anything that is not a usable event.
    static func parse(_ line: Substring) -> AgentEvent? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["ev"] as? String, !name.isEmpty,
              let sessionID = object["sid"] as? String, !sessionID.isEmpty,
              let time = (object["ts"] as? NSNumber)?.doubleValue else { return nil }
        let source = (object["src"] as? String).flatMap(AgentSource.init(rawValue:)) ?? .claudeCLI
        func text(_ key: String) -> String? {
            guard let value = object[key] as? String, !value.isEmpty else { return nil }
            return value
        }
        return AgentEvent(
            time: Date(timeIntervalSince1970: time),
            source: source,
            sessionID: sessionID,
            name: name,
            cwd: text("cwd"),
            project: text("proj"),
            agentID: text("aid"),
            agentType: text("atype"),
            tool: text("tool"),
            summary: text("sum"),
            subagentKind: text("sub"),
            task: text("task"),
            notificationType: text("ntype"),
            message: text("msg"),
            automated: (object["auto"] as? NSNumber)?.boolValue ?? false
        )
    }
}

enum AgentState: String, Equatable {
    /// A tool is running.
    case working
    /// The model is between tools.
    case thinking
    /// Blocked on the user: a permission prompt or a question.
    case waiting
    /// The turn finished; the session sits at its prompt.
    case done
    /// Nothing has happened for a while, or the session has just started.
    case idle

    var isActive: Bool { self == .working || self == .thinking }
}

struct ToolActivity: Equatable {
    var name: String
    var summary: String?
    var running: Bool

    /// "Bash · swift test" — what the row shows.
    var label: String {
        guard let summary else { return name }
        return "\(name) · \(summary)"
    }
}

/// What a session has been through, kept for the "journey" card: every
/// prompt, tool and subagent since the feed began, counted, plus the most
/// recent steps in order.
struct AgentJourney: Equatable {
    struct Step: Equatable, Identifiable {
        enum Kind: String, Equatable { case prompt, tool, edit, subagent, waiting, done, failed }
        var id: Int
        var time: Date
        var kind: Kind
        var title: String
        var detail: String?
        /// Raised inside a subagent.
        var nested = false
    }

    /// Prompts the user sent.
    var prompts = 0
    /// Turns that ran to the end.
    var turnsDone = 0
    var toolCounts: [String: Int] = [:]
    /// Files written or edited, in the order first touched.
    var filesEdited: [String] = []
    var filesRead = Set<String>()
    var subagentsLaunched = 0
    var failures = 0
    var permissionAsks = 0
    /// Seconds spent inside finished turns.
    var activeSeconds: TimeInterval = 0
    var steps: [Step] = []
    private var nextID = 0

    static let keptSteps = 80
    static let editTools: Set<String> = ["Edit", "Write", "MultiEdit", "NotebookEdit", "apply_patch", "edit_file", "write_file"]
    static let readTools: Set<String> = ["Read", "read_file", "view"]

    var toolCalls: Int { toolCounts.values.reduce(0, +) }

    /// Tools by how often they ran, most first.
    var topTools: [(name: String, count: Int)] {
        toolCounts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { (name: $0.key, count: $0.value) }
    }

    mutating func add(_ kind: Step.Kind, _ title: String, _ detail: String? = nil, at time: Date, nested: Bool = false) {
        steps.append(Step(id: nextID, time: time, kind: kind, title: title, detail: detail, nested: nested))
        nextID += 1
        if steps.count > Self.keptSteps { steps.removeFirst(steps.count - Self.keptSteps) }
    }

    mutating func record(_ event: AgentEvent, nested: Bool) {
        switch event.name {
        case "UserPromptSubmit" where !event.automated && !nested:
            prompts += 1
            add(.prompt, event.task ?? localized("New prompt"), at: event.time)
        case "PreToolUse":
            let tool = event.tool ?? "Tool"
            toolCounts[tool, default: 0] += 1
            if tool == "Agent" || tool == "Task" {
                subagentsLaunched += 1
                add(.subagent, event.subagentKind ?? localized("Subagent"), event.summary, at: event.time, nested: nested)
            } else if Self.editTools.contains(tool) {
                if let file = event.summary, !filesEdited.contains(file) { filesEdited.append(file) }
                add(.edit, tool, event.summary, at: event.time, nested: nested)
            } else {
                if Self.readTools.contains(tool), let file = event.summary { filesRead.insert(file) }
                add(.tool, tool, event.summary, at: event.time, nested: nested)
            }
        case "PostToolUseFailure":
            failures += 1
            add(.failed, event.tool ?? "Tool", event.message ?? event.summary, at: event.time, nested: nested)
        case "PermissionRequest":
            permissionAsks += 1
            add(.waiting, event.tool ?? "Tool", event.summary, at: event.time, nested: nested)
        case "StopFailure":
            failures += 1
            add(.failed, localized("The turn failed"), event.message, at: event.time)
        default:
            break
        }
    }
}

struct SubagentActivity: Identifiable, Equatable {
    var id: String
    var kind: String?
    /// The description the parent gave when launching it.
    var task: String?
    var startedAt: Date
    var endedAt: Date?
    var lastTool: ToolActivity?

    var isRunning: Bool { endedAt == nil }
}

struct AgentSession: Identifiable, Equatable {
    var source: AgentSource
    var sessionID: String
    var cwd: String?
    var project: String?
    /// The state the events left it in, before timeouts.
    var recordedState: AgentState = .idle
    /// The first line of the latest prompt.
    var task: String?
    var turnStartedAt: Date?
    var turnEndedAt: Date?
    var startedAt: Date
    var lastEventAt: Date
    var lastTool: ToolActivity?
    var waitingReason: String?
    var error: String?
    var subagents: [SubagentActivity] = []
    var ended = false
    /// Read from Codex's own logs rather than from hooks.
    var fromRolloutLog = false
    /// `Stop` arrived while subagents were still running.
    var stopDeferred = false
    /// Descriptions of `Agent`/`Task` launches not yet matched to a
    /// `SubagentStart`.
    var pendingLaunches: [(kind: String?, task: String?)] = []
    /// Everything it has done since the feed began.
    var journey = AgentJourney()
    /// The provider sessions a T3 Code thread runs on: hooks report the same
    /// work under these.
    var nativeIDs: Set<String> = []
    /// Set for threads of T3 Code.
    var t3: T3Link?

    var id: String { "\(source.rawValue)/\(sessionID)" }

    var runningSubagents: Int { subagents.filter(\.isRunning).count }

    static func == (lhs: AgentSession, rhs: AgentSession) -> Bool {
        lhs.id == rhs.id && lhs.cwd == rhs.cwd && lhs.project == rhs.project
            && lhs.recordedState == rhs.recordedState && lhs.task == rhs.task
            && lhs.turnStartedAt == rhs.turnStartedAt && lhs.turnEndedAt == rhs.turnEndedAt
            && lhs.startedAt == rhs.startedAt && lhs.lastEventAt == rhs.lastEventAt
            && lhs.lastTool == rhs.lastTool && lhs.waitingReason == rhs.waitingReason
            && lhs.error == rhs.error && lhs.subagents == rhs.subagents && lhs.ended == rhs.ended
            && lhs.fromRolloutLog == rhs.fromRolloutLog && lhs.stopDeferred == rhs.stopDeferred
            && lhs.journey == rhs.journey && lhs.nativeIDs == rhs.nativeIDs && lhs.t3 == rhs.t3
            && lhs.pendingLaunches.map { "\($0.kind ?? "")|\($0.task ?? "")" }
                == rhs.pendingLaunches.map { "\($0.kind ?? "")|\($0.task ?? "")" }
    }

    init(source: AgentSource, sessionID: String, at time: Date) {
        self.source = source
        self.sessionID = sessionID
        self.startedAt = time
        self.lastEventAt = time
    }

    // MARK: Timeouts

    /// A working session that has said nothing for this long is presumed
    /// gone — a closed terminal sends no `SessionEnd`. Long enough for a slow
    /// test run.
    static let activeTimeout: TimeInterval = 15 * 60
    /// A session waiting on the user stays visible longer: that is the one
    /// worth not missing.
    static let waitingTimeout: TimeInterval = 2 * 3600
    /// Finished or idle sessions drop off the list after this.
    static let hideAfter: TimeInterval = 45 * 60

    /// The state to show at `now`, with timeouts applied.
    func state(at now: Date) -> AgentState {
        // T3 Code says when a run ends, so silence means nothing there.
        if source == .t3 { return recordedState }
        let quiet = now.timeIntervalSince(lastEventAt)
        switch recordedState {
        case .working, .thinking:
            return quiet > Self.activeTimeout ? .idle : recordedState
        case .waiting:
            return quiet > Self.waitingTimeout ? .idle : .waiting
        case .done, .idle:
            return recordedState
        }
    }

    func isVisible(at now: Date) -> Bool {
        if ended { return false }
        switch state(at: now) {
        case .working, .thinking, .waiting: return true
        case .done, .idle: return now.timeIntervalSince(lastEventAt) < Self.hideAfter
        }
    }

    /// Subagents worth showing: the running ones and those finished during
    /// the current turn.
    var visibleSubagents: [SubagentActivity] {
        subagents.filter { agent in
            agent.isRunning || turnStartedAt.map { agent.startedAt >= $0 } ?? true
        }
    }

    // MARK: Reducer

    mutating func apply(_ event: AgentEvent) {
        lastEventAt = max(lastEventAt, event.time)
        if let cwd = event.cwd { self.cwd = cwd }
        if let project = event.project { self.project = project }
        journey.record(event, nested: event.agentID != nil && event.name != "SubagentStart" && event.name != "SubagentStop")

        // Events raised inside a subagent update that subagent; the parent
        // only picks up that work is going on, or that it needs the user.
        if let agentID = event.agentID, event.name != "SubagentStart", event.name != "SubagentStop" {
            applySubagent(event, agentID: agentID)
            return
        }

        switch event.name {
        case "SessionStart":
            ended = false
            if recordedState != .waiting { recordedState = .idle }
        case "UserPromptSubmit" where event.automated:
            // Same turn, carried on: keep the task, the clock and the tree.
            turnEndedAt = nil
            if recordedState != .waiting { recordedState = runningSubagents > 0 ? .working : .thinking }
        case "UserPromptSubmit":
            if let task = event.task { self.task = task }
            turnStartedAt = event.time
            turnEndedAt = nil
            recordedState = .thinking
            waitingReason = nil
            error = nil
            lastTool = nil
            stopDeferred = false
            subagents.removeAll { !$0.isRunning }
        case "PreToolUse":
            lastTool = ToolActivity(name: event.tool ?? "Tool", summary: event.summary, running: true)
            if event.tool == "Agent" || event.tool == "Task" {
                pendingLaunches.append((event.subagentKind, event.summary))
            }
            if recordedState != .waiting { recordedState = .working }
            if turnStartedAt == nil { turnStartedAt = event.time }
        case "PostToolUse", "PostToolUseFailure":
            lastTool?.running = false
            waitingReason = nil
            recordedState = runningSubagents > 0 ? .working : .thinking
        case "PermissionRequest":
            recordedState = .waiting
            waitingReason = ToolActivity(name: event.tool ?? "Tool", summary: event.summary, running: false).label
        case "Notification":
            applyNotification(event)
        case "Stop":
            lastTool?.running = false
            if runningSubagents > 0 {
                stopDeferred = true
                if recordedState != .waiting { recordedState = .working }
            } else {
                finishTurn(at: event.time)
            }
        case "StopFailure":
            error = event.message ?? localized("The turn failed")
            finishTurn(at: event.time)
        case "SubagentStart":
            let launch = takeLaunch(kind: event.agentType)
            subagents.append(SubagentActivity(
                id: event.agentID ?? "agent-\(subagents.count + 1)",
                kind: event.agentType ?? launch?.kind,
                task: launch?.task,
                startedAt: event.time
            ))
            if recordedState != .waiting { recordedState = .working }
        case "SubagentStop":
            if let index = subagentIndex(id: event.agentID, kind: event.agentType) {
                subagents[index].endedAt = event.time
                subagents[index].lastTool?.running = false
            }
            if runningSubagents == 0 {
                if stopDeferred {
                    finishTurn(at: event.time)
                } else if recordedState == .working {
                    recordedState = .thinking
                }
            }
        case "SessionEnd":
            ended = true
            recordedState = .idle
        default:
            break
        }
    }

    private mutating func finishTurn(at time: Date) {
        if recordedState != .done {
            journey.turnsDone += 1
            if let start = turnStartedAt { journey.activeSeconds += max(0, time.timeIntervalSince(start)) }
            journey.add(.done, localized("Turn finished"), task, at: time)
        }
        recordedState = .done
        turnEndedAt = time
        waitingReason = nil
        stopDeferred = false
    }

    private mutating func applyNotification(_ event: AgentEvent) {
        let kind = event.notificationType ?? ""
        let message = event.message ?? ""
        if kind == "permission_prompt" || kind == "elicitation_dialog"
            || (kind.isEmpty && message.localizedCaseInsensitiveContains("permission")) {
            recordedState = .waiting
            if waitingReason == nil { waitingReason = event.message }
        } else if kind == "idle_prompt" || message.localizedCaseInsensitiveContains("waiting for your input") {
            // Arrives a minute after `Stop`; "done" says more than "idle".
            if recordedState != .done { recordedState = .idle }
        }
    }

    private mutating func applySubagent(_ event: AgentEvent, agentID: String) {
        var index = subagents.firstIndex { $0.id == agentID }
        if index == nil, event.name != "Stop" {
            subagents.append(SubagentActivity(id: agentID, kind: event.agentType, task: nil, startedAt: event.time))
            index = subagents.count - 1
        }
        guard let index else { return }
        switch event.name {
        case "PreToolUse":
            subagents[index].lastTool = ToolActivity(name: event.tool ?? "Tool", summary: event.summary, running: true)
            if recordedState != .waiting { recordedState = .working }
        case "PostToolUse", "PostToolUseFailure":
            subagents[index].lastTool?.running = false
            if recordedState == .waiting {
                waitingReason = nil
                recordedState = .working
            }
        case "PermissionRequest":
            recordedState = .waiting
            waitingReason = ToolActivity(name: event.tool ?? "Tool", summary: event.summary, running: false).label
        case "Notification":
            applyNotification(event)
        default:
            // A child's `Stop` is not the session finishing.
            break
        }
    }

    private mutating func takeLaunch(kind: String?) -> (kind: String?, task: String?)? {
        guard !pendingLaunches.isEmpty else { return nil }
        if let kind, let match = pendingLaunches.firstIndex(where: { $0.kind == kind }) {
            return pendingLaunches.remove(at: match)
        }
        return pendingLaunches.removeFirst()
    }

    private func subagentIndex(id: String?, kind: String?) -> Int? {
        if let id, let index = subagents.firstIndex(where: { $0.id == id }) { return index }
        // No id: the oldest running one of that kind.
        return subagents.firstIndex { $0.isRunning && (kind == nil || $0.kind == kind) }
    }
}

/// Folds feed events into sessions.
struct AgentFeed {
    private(set) var sessions: [String: AgentSession] = [:]

    mutating func apply(_ event: AgentEvent) {
        let key = "\(event.source.rawValue)/\(event.sessionID)"
        var session = sessions[key] ?? AgentSession(source: event.source, sessionID: event.sessionID, at: event.time)
        session.apply(event)
        sessions[key] = session
    }

    mutating func apply(lines text: Substring) {
        for line in text.split(separator: "\n") {
            if let event = AgentEvent.parse(line) { apply(event) }
        }
    }

    /// Forgets sessions nobody has heard from in hours.
    mutating func prune(now: Date, olderThan age: TimeInterval = 6 * 3600) {
        sessions = sessions.filter { now.timeIntervalSince($0.value.lastEventAt) < age }
    }

    /// What the tab shows: visible sessions, the ones that need the user
    /// first, then the busy ones, then the finished; newest session first
    /// within each.
    /// `threads` come from T3 Code, `owned` are the provider sessions it runs.
    func visible(at now: Date, extra: [AgentSession] = [], threads: [AgentSession] = [],
                 owned: Set<String> = []) -> [AgentSession] {
        let known = Set(sessions.values.map(\.sessionID))
        let all = Array(sessions.values) + extra.filter { !known.contains($0.sessionID) }
        return Self.merge(all, threads: threads, owned: owned)
            .filter { $0.isVisible(at: now) }
            .sorted { lhs, rhs in
                let l = Self.rank(lhs.state(at: now)), r = Self.rank(rhs.state(at: now))
                if l != r { return l < r }
                // Stable within a group: ordering by the latest event would
                // swap two busy sessions on every tool call.
                if lhs.startedAt != rhs.startedAt { return lhs.startedAt > rhs.startedAt }
                return lhs.id < rhs.id
            }
    }

    private static func rank(_ state: AgentState) -> Int {
        switch state {
        case .waiting: return 0
        case .working, .thinking: return 1
        case .done: return 2
        case .idle: return 3
        }
    }
}

/// What the collapsed island needs to know.
struct AgentSummary: Equatable {
    var active = 0
    var waiting = 0

    init(sessions: [AgentSession] = [], now: Date = Date()) {
        for session in sessions {
            switch session.state(at: now) {
            case .waiting: waiting += 1
            case .working, .thinking: active += 1
            default: break
            }
        }
    }

    var isEmpty: Bool { active == 0 && waiting == 0 }
}

// MARK: - Codex logs, the fallback

/// Codex sessions read from its own rollout logs, for when its hooks have
/// not been trusted yet (`/hooks` in Codex). Coarser than the feed: the
/// state comes from the last turn marker and the file's modification time.
enum CodexRolloutActivity {
    /// Recently written logs only; a quiet log is a finished session.
    static func recent(now: Date = Date(), root: URL = AgentUsageFiles.codexSessions,
                       within window: TimeInterval = 20 * 60) -> [AgentSession] {
        let fm = FileManager.default
        let calendar = Calendar(identifier: .gregorian)
        var sessions: [AgentSession] = []
        for offset in 0..<2 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            guard let year = parts.year, let month = parts.month, let dayOfMonth = parts.day else { continue }
            let folder = root.appendingPathComponent(
                String(format: "%04d/%02d/%02d", year, month, dayOfMonth), isDirectory: true
            )
            guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { continue }
            for name in names where name.hasPrefix("rollout-") && name.hasSuffix(".jsonl") {
                let url = folder.appendingPathComponent(name)
                guard let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate, now.timeIntervalSince(modified) < window else { continue }
                if let session = session(at: url, modified: modified, now: now) { sessions.append(session) }
            }
        }
        return sessions
    }

    static func session(at url: URL, modified: Date, now: Date) -> AgentSession? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 64 * 1024)) ?? Data()
        let size = (try? handle.seekToEnd()) ?? 0
        let tailSize: UInt64 = 256 * 1024
        try? handle.seek(toOffset: size > tailSize ? size - tailSize : 0)
        let tail = (try? handle.readToEnd()) ?? Data()
        return session(head: String(decoding: head, as: UTF8.self),
                       tail: String(decoding: tail, as: UTF8.self),
                       modified: modified, now: now)
    }

    /// Pure, for tests: the first lines of a log and its last lines.
    static func session(head: String, tail: String, modified: Date, now: Date) -> AgentSession? {
        guard let firstLine = head.split(separator: "\n").first,
              let meta = json(firstLine), meta["type"] as? String == "session_meta",
              let payload = meta["payload"] as? [String: Any],
              let id = (payload["session_id"] ?? payload["id"]) as? String else { return nil }
        var session = AgentSession(source: .codex, sessionID: id, at: modified)
        session.fromRolloutLog = true
        if let cwd = payload["cwd"] as? String {
            session.cwd = cwd
            session.project = URL(fileURLWithPath: cwd).lastPathComponent
        }
        // A subagent thread has its own log; it belongs under its parent,
        // which this coarse reading cannot place, so it is left out.
        if payload["parent_thread_id"] != nil || (payload["source"] as? [String: Any])?["subagent"] != nil {
            return nil
        }
        var state: AgentState = .idle
        for line in tail.split(separator: "\n") {
            guard let object = json(line), let item = object["payload"] as? [String: Any] else { continue }
            let type = item["type"] as? String
            switch (object["type"] as? String, type) {
            case ("event_msg", "task_started"):
                state = .thinking
                session.turnStartedAt = (object["timestamp"] as? String).flatMap(parseDate)
                session.lastTool = nil
            case ("event_msg", "task_complete"), ("event_msg", "turn_aborted"):
                state = .done
                session.turnEndedAt = (object["timestamp"] as? String).flatMap(parseDate)
            case ("response_item", "function_call"), ("response_item", "custom_tool_call"),
                 ("response_item", "local_shell_call"):
                state = .working
                session.lastTool = ToolActivity(name: (item["name"] as? String) ?? "tool", summary: nil, running: true)
            case ("response_item", "function_call_output"), ("response_item", "custom_tool_call_output"):
                if state == .working { state = .thinking }
                session.lastTool?.running = false
            case ("response_item", "message"):
                if item["role"] as? String == "user", let text = userText(item) {
                    session.task = text
                }
            default:
                break
            }
        }
        // Codex writes while it works; a log quiet for a few minutes in the
        // middle of a turn is a session that was closed.
        if state.isActive, now.timeIntervalSince(modified) > 5 * 60 { state = .idle }
        session.recordedState = state
        return session
    }

    private static func userText(_ item: [String: Any]) -> String? {
        guard let content = item["content"] as? [[String: Any]] else { return nil }
        for part in content {
            guard let text = part["text"] as? String else { continue }
            for line in text.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty, !trimmed.hasPrefix("<"), !trimmed.hasPrefix("#") {
                    return trimmed.count > 120 ? String(trimmed.prefix(119)) + "…" : trimmed
                }
            }
        }
        return nil
    }

    private static func json(_ line: Substring) -> [String: Any]? {
        guard let data = line.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func parseDate(_ string: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: string)
    }
}

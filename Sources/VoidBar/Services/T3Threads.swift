import Foundation

// What VoidBar understands of T3 Code (github.com/pingdotgg/t3code): its
// threads, the requests they wait on, and how both become agents on the
// stage. Pure values, no network; `T3Client` brings the messages.

/// JSON as it comes from the server. Only ever touched where it was parsed.
typealias T3Object = [String: Any]

enum T3JSON {
    static func text(_ object: T3Object?, _ key: String) -> String? {
        guard let value = object?[key] as? String, !value.isEmpty else { return nil }
        return value
    }

    static func flag(_ object: T3Object?, _ key: String) -> Bool? {
        (object?[key] as? NSNumber)?.boolValue
    }

    static func date(_ object: T3Object?, _ key: String) -> Date? {
        guard let value = object?[key] as? String else { return nil }
        if let date = try? Date(value, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return date }
        return try? Date(value, strategy: .iso8601)
    }

    static func firstLine(_ text: String, limit: Int = 120) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        return line.count > limit ? String(line.prefix(limit - 1)) + "…" : line
    }
}

/// One question a thread asks, with the answers it offers.
struct T3Question: Equatable, Sendable, Identifiable {
    struct Option: Equatable, Sendable, Identifiable {
        var label: String
        var detail: String?
        /// What is sent back; the label unless the provider names a value.
        var value: String
        var id: String { value }
    }

    var id: String
    var text: String
    var options: [Option]
    var multiSelect = false
    var allowsText = true
    var required = false
    var minSelections = 1

    init?(_ object: T3Object) {
        guard let id = T3JSON.text(object, "id"), let text = T3JSON.text(object, "question") else { return nil }
        self.id = id
        self.text = text
        options = (object["options"] as? [T3Object] ?? []).compactMap { option in
            guard let label = T3JSON.text(option, "label") else { return nil }
            return Option(label: label, detail: T3JSON.text(option, "description"),
                          value: (option["value"] as? String) ?? label)
        }
        multiSelect = T3JSON.flag(object, "multiSelect") ?? false
        allowsText = T3JSON.flag(object, "allowCustomAnswer") ?? true
        required = T3JSON.flag(object, "required") ?? false
        minSelections = max(1, (object["minSelections"] as? NSNumber)?.intValue ?? 1)
    }
}

enum T3Answer: Equatable, Sendable {
    case one(String)
    case many([String])

    var json: Any {
        switch self {
        case .one(let value): return value
        case .many(let values): return values
        }
    }
}

/// How a request can be settled from the notch.
struct T3Ask: Equatable, Sendable {
    enum Decision: String, Sendable { case accept, acceptForSession, decline }

    enum Kind: Equatable, Sendable {
        case approval([Decision])
        case questions([T3Question])
        /// Secrets, sign-ins and anything VoidBar cannot show in full: T3
        /// Code itself has to answer.
        case elsewhere
    }

    var threadID: String
    var requestID: String
    var kind: Kind
}

/// What only a thread's own snapshot tells: the provider's session, what it
/// asks for, and its latest steps.
struct T3Detail: Equatable, Sendable {
    var nativeIDs: Set<String> = []
    var lastTool: ToolActivity?
    var journey = AgentJourney()
    /// The open request, spelled out.
    var ask: T3Ask?
    var askTool: String?
    var askText: String?

    init() {}

    /// Reads a thread snapshot (`…/threads/:id/bounded`).
    init(projection: T3Object, pendingRequestID: String?, threadID: String) {
        for thread in projection["providerThreads"] as? [T3Object] ?? [] {
            if let id = T3JSON.text(thread["nativeThreadRef"] as? T3Object, "nativeId") { nativeIDs.insert(id) }
        }
        let items = projection["turnItems"] as? [T3Object] ?? []
        for item in items { record(item) }
        if let pendingRequestID {
            readAsk(items: items, requestID: pendingRequestID, threadID: threadID)
        }
    }

    // MARK: Steps

    /// A tool-like item as "Bash · swift test", nil for messages and the like.
    static func tool(_ item: T3Object) -> (name: String, detail: String?)? {
        switch T3JSON.text(item, "type") {
        case "command_execution":
            return ("Bash", T3JSON.text(item, "description") ?? T3JSON.text(item, "input").map { T3JSON.firstLine($0) })
        case "file_change":
            return ("Edit", T3JSON.text(item, "fileName").map { ($0 as NSString).lastPathComponent })
        case "file_search":
            return ("Search", T3JSON.text(item, "pattern"))
        case "web_search":
            return ("WebSearch", (item["patterns"] as? [String])?.first)
        case "dynamic_tool":
            guard let name = T3JSON.text(item, "toolName") else { return nil }
            return (name, T3JSON.text(item, "title"))
        default:
            return nil
        }
    }

    private mutating func record(_ item: T3Object) {
        let type = T3JSON.text(item, "type")
        let time = T3JSON.date(item, "startedAt") ?? T3JSON.date(item, "updatedAt") ?? .distantPast
        let status = T3JSON.text(item, "status")
        // The workspace step is T3 Code's own, not the agent's.
        if type == "command_execution", T3JSON.text(item, "input") == "Preparing workspace" { return }
        if let tool = Self.tool(item) {
            lastTool = ToolActivity(name: tool.name, summary: tool.detail, running: status == "running" || status == "pending")
            journey.toolCounts[tool.name, default: 0] += 1
            if type == "file_change" {
                if let file = tool.detail, !journey.filesEdited.contains(file) { journey.filesEdited.append(file) }
                journey.add(.edit, tool.name, tool.detail, at: time)
            } else {
                journey.add(.tool, tool.name, tool.detail, at: time)
            }
            if status == "failed" {
                journey.failures += 1
                journey.add(.failed, tool.name, tool.detail, at: T3JSON.date(item, "completedAt") ?? time)
            }
            return
        }
        switch type {
        case "user_message":
            journey.prompts += 1
            journey.add(.prompt, T3JSON.text(item, "text").map { T3JSON.firstLine($0) } ?? localized("New prompt"), at: time)
        case "subagent":
            journey.subagentsLaunched += 1
            journey.add(.subagent, localized("Subagent"), T3JSON.text(item, "title"), at: time)
        case "approval_request":
            journey.permissionAsks += 1
            journey.add(.waiting, localized("Permission"), T3JSON.text(item, "prompt").map { T3JSON.firstLine($0) }, at: time)
        default:
            break
        }
    }

    // MARK: The open request

    private mutating func readAsk(items: [T3Object], requestID: String, threadID: String) {
        var kind = T3Ask.Kind.elsewhere
        defer { ask = T3Ask(threadID: threadID, requestID: requestID, kind: kind) }
        guard let item = items.last(where: { T3JSON.text($0, "requestId") == requestID }) else { return }

        if T3JSON.text(item, "type") == "user_input_request" {
            let raw = item["questions"] as? [T3Object] ?? []
            let questions = raw.compactMap(T3Question.init)
            askText = questions.first?.text
            // Every question must be answerable here, by choice or by text.
            let usable = questions.allSatisfy { !$0.options.isEmpty || $0.allowsText }
            if !questions.isEmpty, questions.count == raw.count, usable { kind = .questions(questions) }
            return
        }
        guard T3JSON.text(item, "type") == "approval_request" else { return }

        // The tool call the request is about holds the whole command; the
        // prompt may be a sentence about it.
        let native = T3JSON.text(item["nativeItemRef"] as? T3Object, "nativeId")
        let call = native == nil ? nil : items.last {
            Self.tool($0) != nil && T3JSON.text($0["nativeItemRef"] as? T3Object, "nativeId") == native
        }
        var parts: [String] = []
        for part in [T3JSON.text(item, "prompt"), T3JSON.text(item, "reason"), call.flatMap(Self.fullText)] {
            guard let part, !parts.contains(where: { $0.contains(part) }) else { continue }
            parts.removeAll { part.contains($0) }
            parts.append(part)
        }
        guard !parts.isEmpty else { return }
        askTool = call.flatMap(Self.tool)?.name ?? Self.toolName(T3JSON.text(item, "requestKind"))
        askText = parts.joined(separator: "\n\n")

        var decisions: [T3Ask.Decision] = [.decline, .accept, .acceptForSession]
        if let options = item["options"] as? [T3Object], !options.isEmpty {
            // A warning belongs next to its button, which only T3 Code shows.
            let offered = options.filter { $0["warning"] == nil && $0["scope"] == nil }.compactMap { T3JSON.text($0, "decision") }
            decisions = decisions.filter { offered.contains($0.rawValue) }
        } else if T3JSON.text(item, "requestKind") == "mcp-elicitation" {
            decisions = [.decline, .accept]
        }
        if decisions.contains(.accept) { kind = .approval(decisions) }
    }

    /// Everything a tool call will do, unabridged.
    private static func fullText(_ item: T3Object) -> String? {
        switch T3JSON.text(item, "type") {
        case "command_execution":
            return T3JSON.text(item, "input")
        case "file_change":
            guard let name = T3JSON.text(item, "fileName") else { return nil }
            if let diff = T3JSON.text(item, "diffStr") { return name + "\n\n" + diff }
            let old = T3JSON.text(item, "oldStr").map { "− " + $0.replacingOccurrences(of: "\n", with: "\n− ") }
            let new = T3JSON.text(item, "newStr").map { "+ " + $0.replacingOccurrences(of: "\n", with: "\n+ ") }
            return ([name] + [old, new].compactMap { $0 }).joined(separator: "\n")
        case "dynamic_tool":
            guard let input = item["input"], JSONSerialization.isValidJSONObject(input),
                  let data = try? JSONSerialization.data(withJSONObject: input, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            else { return nil }
            return String(decoding: data, as: UTF8.self)
        default:
            return nil
        }
    }

    private static func toolName(_ kind: String?) -> String {
        switch kind {
        case "command": return "Bash"
        case "file-read": return "Read"
        case "file-change": return "Edit"
        case "mcp-elicitation": return "MCP"
        default: return localized("a tool")
        }
    }
}

/// Every thread and project of one T3 Code server, kept current by the
/// messages of `orchestration.subscribeShell`.
struct T3Shell {
    private(set) var threads: [String: T3Object] = [:]
    private(set) var projects: [String: T3Object] = [:]

    enum Outcome: Equatable { case changed, unchanged, needsSnapshot }

    mutating func apply(_ item: T3Object) -> Outcome {
        switch T3JSON.text(item, "kind") {
        case "snapshot":
            // One that names repository roots only refreshes their details and
            // leaves the threads out.
            guard let snapshot = item["snapshot"] as? T3Object,
                  item["resolvedRepositoryIdentityRoots"] == nil else { return .unchanged }
            threads = Self.byID(snapshot["threads"])
            projects = Self.byID(snapshot["projects"])
            return .changed
        case "thread.updated":
            guard let thread = item["thread"] as? T3Object, let id = T3JSON.text(thread, "id") else { return .unchanged }
            threads[id] = T3JSON.text(item, "location") == "archive" ? nil : thread
            return .changed
        case "thread.patched":
            guard let id = T3JSON.text(item, "threadId"), let patch = item["patch"] as? T3Object else { return .unchanged }
            if T3JSON.text(item, "location") == "archive" {
                return threads.removeValue(forKey: id) == nil ? .unchanged : .changed
            }
            // A change to a thread never seen: something was missed.
            guard let thread = threads[id] else { return .needsSnapshot }
            threads[id] = thread.merging(patch) { _, new in new }
            return .changed
        case "thread.removed":
            guard let id = T3JSON.text(item, "threadId") else { return .unchanged }
            return threads.removeValue(forKey: id) == nil ? .unchanged : .changed
        case "project.updated":
            guard let project = item["project"] as? T3Object, let id = T3JSON.text(project, "id") else { return .unchanged }
            projects[id] = project
            return .changed
        case "project.removed":
            guard let id = T3JSON.text(item, "projectId") else { return .unchanged }
            return projects.removeValue(forKey: id) == nil ? .unchanged : .changed
        case "snapshot-required":
            return .needsSnapshot
        default:
            return .unchanged
        }
    }

    private static func byID(_ value: Any?) -> [String: T3Object] {
        var result: [String: T3Object] = [:]
        for object in value as? [T3Object] ?? [] {
            if let id = T3JSON.text(object, "id") { result[id] = object }
        }
        return result
    }

    // MARK: Sessions

    private static let busy: Set<String> = ["preparing", "queued", "starting", "running", "waiting"]

    static func isBusy(_ thread: T3Object) -> Bool {
        busy.contains(T3JSON.text(thread, "activityRunStatus") ?? "") || busy.contains(T3JSON.text(thread, "status") ?? "")
    }

    static func pendingRequest(_ thread: T3Object) -> T3Object? {
        guard let request = thread["pendingRuntimeRequest"] as? T3Object, T3JSON.text(request, "id") != nil,
              // The run carries on past a question that does not block it.
              T3JSON.flag(request, "blocking") != false else { return nil }
        return request
    }

    private static func isHelper(_ thread: T3Object) -> Bool {
        let lineage = thread["lineage"] as? T3Object
        return T3JSON.text(lineage, "parentThreadId") != nil && T3JSON.text(lineage, "relationshipToParent") == "subagent"
    }

    /// Put away in T3 Code: archived, settled or snoozed. Work under way, or
    /// a question, brings a settled thread back.
    private static func isPutAway(_ thread: T3Object, now: Date) -> Bool {
        if T3JSON.text(thread, "archivedAt") != nil || T3JSON.text(thread, "deletedAt") != nil { return true }
        if isBusy(thread) || pendingRequest(thread) != nil { return false }
        if T3JSON.text(thread, "settledOverride") == "settled" { return true }
        if T3JSON.text(thread, "settledAt") != nil, T3JSON.text(thread, "settledOverride") != "active" { return true }
        if let until = T3JSON.date(thread, "snoozedUntil"), until > now { return true }
        return false
    }

    /// The threads on the stage, as agents.
    func sessions(details: [String: T3Detail], environmentID: String?, now: Date) -> [AgentSession] {
        var helpers: [String: [T3Object]] = [:]
        for thread in threads.values where Self.isHelper(thread) {
            if let parent = T3JSON.text(thread["lineage"] as? T3Object, "parentThreadId") {
                helpers[parent, default: []].append(thread)
            }
        }
        return threads.compactMap { id, thread -> AgentSession? in
            guard !Self.isHelper(thread), !Self.isPutAway(thread, now: now) else { return nil }
            let session = session(id, thread, helpers: helpers[id] ?? [], detail: details[id], environmentID: environmentID)
            return session.isVisible(at: now) ? session : nil
        }
    }

    private func session(_ id: String, _ thread: T3Object, helpers: [T3Object], detail: T3Detail?,
                         environmentID: String?) -> AgentSession {
        let created = T3JSON.date(thread, "createdAt") ?? .distantPast
        var session = AgentSession(source: .t3, sessionID: id, at: created)
        let project = T3JSON.text(thread, "projectId").flatMap { projects[$0] }
        session.project = T3JSON.text(project, "title")
        session.cwd = T3JSON.text(thread, "worktreePath") ?? T3JSON.text(project, "workspaceRoot")
        session.task = T3JSON.text(thread, "title")
        session.nativeIDs = detail?.nativeIDs ?? []
        session.lastTool = detail?.lastTool
        session.journey = detail?.journey ?? AgentJourney()
        session.t3 = T3Link(provider: T3JSON.text(thread, "providerInstanceId") ?? "",
                            environmentID: environmentID,
                            runID: T3JSON.text(thread, "activeRunId"))
        session.turnStartedAt = T3JSON.date(thread, "activityRunStartedAt") ?? T3JSON.date(thread, "latestRunStartedAt")
        session.turnEndedAt = T3JSON.date(thread, "latestRunCompletedAt")
        session.lastEventAt = session.turnEndedAt ?? T3JSON.date(thread, "latestUserMessageAt") ?? created

        let status = T3JSON.text(thread, "status")
        let isBusy = Self.isBusy(thread)
        if Self.pendingRequest(thread) != nil {
            session.recordedState = .waiting
            session.waitingReason = detail?.askText.map { T3JSON.firstLine($0) }
        } else if isBusy {
            session.recordedState = session.lastTool?.running == true ? .working : .thinking
        } else if status == "failed" {
            session.recordedState = .done
            session.error = T3JSON.text(thread, "lastError").map { T3JSON.firstLine($0) } ?? localized("The turn failed")
        } else if status == "interrupted" || status == "cancelled" {
            session.recordedState = .done
            session.error = localized("Stopped")
        } else {
            session.recordedState = session.turnEndedAt == nil ? .idle : .done
        }
        if !isBusy, let reset = T3JSON.date(thread, "usageLimitResetAt") {
            session.error = localized("Limit until %@", reset.formatted(date: .omitted, time: .shortened))
        } else if !isBusy, session.error == nil, T3JSON.flag(thread, "hasActionableProposedPlan") == true {
            session.error = localized("The plan is ready to review")
        }
        if !session.recordedState.isActive { session.lastTool?.running = false }

        session.subagents = helpers.map { helper in
            let start = T3JSON.date(helper, "activityRunStartedAt") ?? T3JSON.date(helper, "createdAt") ?? created
            let running = isBusy && Self.isBusy(helper)
            return SubagentActivity(
                id: T3JSON.text(helper, "id") ?? "", kind: nil, task: T3JSON.text(helper, "title"), startedAt: start,
                endedAt: running ? nil : (T3JSON.date(helper, "latestRunCompletedAt") ?? T3JSON.date(helper, "updatedAt") ?? start)
            )
        }
        .sorted { $0.startedAt != $1.startedAt ? $0.startedAt < $1.startedAt : $0.id < $1.id }
        return session
    }

    /// The requests that can be shown, oldest first.
    func asks(details: [String: T3Detail]) -> [AgentAsk] {
        threads.compactMap { id, thread -> AgentAsk? in
            guard let request = Self.pendingRequest(thread), let requestID = T3JSON.text(request, "id"),
                  let detail = details[id], var ask = detail.ask, ask.requestID == requestID else { return nil }
            if T3JSON.flag(request, "userOnly") == true { ask.kind = .elsewhere }
            return AgentAsk(
                id: AgentAsk.t3ID(requestID), source: .t3, sessionID: id,
                tool: detail.askTool ?? "", text: detail.askText ?? "",
                receivedAt: T3JSON.date(request, "createdAt") ?? .distantPast, t3: ask
            )
        }
        .sorted { $0.receivedAt != $1.receivedAt ? $0.receivedAt < $1.receivedAt : $0.id < $1.id }
    }
}

/// How a session is tied to its thread in T3 Code.
struct T3Link: Equatable, Sendable {
    /// The provider instance as T3 Code names it: "claudeAgent", "codex", …
    var provider: String
    var environmentID: String?
    /// The run that can be stopped, nil when nothing runs.
    var runID: String?

    /// The provider whose mark the figure wears, nil when VoidBar has none.
    var mark: AgentSource? {
        let name = provider.lowercased()
        if name.hasPrefix("claude") { return .claudeCLI }
        if name.hasPrefix("codex") { return .codex }
        return nil
    }

    /// Opens a thread in the T3 Code app.
    func url(threadID: String) -> URL? {
        guard let environmentID, let environment = T3Runtime.pathComponent(environmentID),
              let thread = T3Runtime.pathComponent(threadID) else { return nil }
        return URL(string: "t3code://threads/\(environment)/\(thread)")
    }
}

extension AgentFeed {
    /// Puts T3 Code's threads among the other sessions. A thread and the
    /// hook's session under it are one agent: the thread stays, and takes
    /// over the finer steps the hook saw.
    static func merge(_ sessions: [AgentSession], threads: [AgentSession], owned: Set<String>) -> [AgentSession] {
        guard !threads.isEmpty || !owned.isEmpty else { return sessions }
        let merged = threads.map { thread -> AgentSession in
            var thread = thread
            guard let hook = sessions.filter({ thread.nativeIDs.contains($0.sessionID) })
                .max(by: { $0.lastEventAt < $1.lastEventAt }) else { return thread }
            if hook.journey.steps.count >= thread.journey.steps.count { thread.journey = hook.journey }
            if thread.recordedState.isActive, let tool = hook.lastTool {
                thread.lastTool = tool
                thread.recordedState = tool.running ? .working : .thinking
            }
            if thread.subagents.isEmpty { thread.subagents = hook.subagents }
            return thread
        }
        return sessions.filter { !owned.contains($0.sessionID) } + merged
    }
}

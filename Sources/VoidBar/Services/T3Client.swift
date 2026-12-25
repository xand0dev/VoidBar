import Foundation

/// The T3 Code server running on this Mac, as it describes itself in its own
/// folder.
struct T3Runtime: Equatable, Sendable {
    var port: Int
    var pid: Int32

    /// T3 Code's folder: `~/.t3`, or wherever `T3CODE_HOME` points.
    static func home(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let path = environment["T3CODE_HOME"], !path.isEmpty { return URL(fileURLWithPath: path, isDirectory: true) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".t3", isDirectory: true)
    }

    /// The running server, nil when T3 Code is closed.
    static func current(home: URL = home()) -> T3Runtime? {
        guard let data = try? Data(contentsOf: home.appendingPathComponent("userdata/server-runtime.json")),
              let runtime = parse(data), kill(runtime.pid, 0) == 0 else { return nil }
        return runtime
    }

    static func parse(_ data: Data) -> T3Runtime? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let port = (object["port"] as? NSNumber)?.intValue, (1...65535).contains(port),
              let pid = (object["pid"] as? NSNumber)?.int32Value, pid > 1 else { return nil }
        return T3Runtime(port: port, pid: pid)
    }

    /// The `t3` command T3 Code installs for itself.
    static func command(home: URL = home()) -> URL? {
        let user = FileManager.default.homeDirectoryForCurrentUser
        return [home.appendingPathComponent("bin/t3"), user.appendingPathComponent(".t3/bin/t3"),
                user.appendingPathComponent(".local/bin/t3")]
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    /// Always this Mac, whatever address the file names: the key goes nowhere
    /// else.
    func url(_ path: String, scheme: String = "http") -> URL? {
        URL(string: "\(scheme)://127.0.0.1:\(port)\(path)")
    }

    static func pathComponent(_ text: String) -> String? {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn:
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"))
    }
}

/// VoidBar's own key to T3 Code, made by the `t3` command and revocable in T3
/// Code's settings.
struct T3Credential: Codable, Equatable, Sendable {
    var token: String
    var sessionID: String
    /// The server the key belongs to; it is shown to no other.
    var environmentID: String
    var expiresAt: Date?
}

enum T3Status: Equatable, Sendable {
    /// Not connected by the user.
    case off
    /// T3 Code is closed; VoidBar looks for it every few seconds.
    case notRunning
    case connecting
    case connected
    /// The key expired or was revoked.
    case expired
    /// The server speaks another version of the protocol.
    case incompatible
}

enum T3Failure: Error, Equatable {
    case unauthorized, incompatible, closed, timedOut
    case refused(String)
}

/// Follows every thread of the local T3 Code server and sends answers back.
/// The list arrives over a WebSocket as it changes; the finer points of a
/// busy thread are read over HTTP, sparingly.
actor T3Client {
    struct Update: Sendable {
        var status: T3Status
        var sessions: [AgentSession] = []
        var asks: [AgentAsk] = []
        /// Provider sessions that belong to T3 Code, shown or not.
        var owned: Set<String> = []
    }

    static let protocolVersion = "2"

    private let credential: T3Credential
    private let home: URL
    private let onUpdate: @Sendable (Update) -> Void
    private let http: URLSession

    private var loop: Task<Void, Never>?
    private var ticker: Task<Void, Never>?
    private var runtime: T3Runtime?
    private var socket: URLSessionWebSocketTask?
    private var status = T3Status.connecting
    private var shell = T3Shell()
    private var details: [String: T3Detail] = [:]
    private var owned: Set<String> = []
    private var reads: [String: Read] = [:]
    private var calls: [String: CheckedContinuation<Void, Error>] = [:]
    private var nextCall = 2

    /// The last look at one thread, to space out the next.
    private struct Read {
        var running = false
        var version: String?
        var requestID: String?
        var notBefore = Date.distantPast
    }

    init(credential: T3Credential, home: URL = T3Runtime.home(), onUpdate: @escaping @Sendable (Update) -> Void) {
        self.credential = credential
        self.home = home
        self.onUpdate = onUpdate
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.connectionProxyDictionary = [:]
        configuration.httpShouldSetCookies = false
        http = URLSession(configuration: configuration, delegate: T3NoRedirects(), delegateQueue: nil)
    }

    func start() {
        guard loop == nil else { return }
        loop = Task { await self.run() }
        // Finished threads leave the stage, and busy ones are read again.
        ticker = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                self.tick()
            }
        }
    }

    func stop() {
        loop?.cancel()
        ticker?.cancel()
        loop = nil
        ticker = nil
        disconnect()
        http.invalidateAndCancel()
    }

    // MARK: Connection

    private func run() async {
        var failures = 0
        while !Task.isCancelled {
            guard let runtime = T3Runtime.current(home: home) else {
                failures = 0
                show(.notRunning)
                try? await Task.sleep(for: .seconds(4))
                continue
            }
            do {
                if status != .connected { show(.connecting) }
                try await follow(runtime) { failures = 0 }
            } catch T3Failure.unauthorized {
                disconnect()
                show(.expired)
                return
            } catch T3Failure.incompatible {
                disconnect()
                show(.incompatible)
                try? await Task.sleep(for: .seconds(120))
                continue
            } catch {}
            disconnect()
            guard !Task.isCancelled else { return }
            failures += 1
            show(T3Runtime.current(home: home) == nil ? .notRunning : .connecting)
            try? await Task.sleep(for: .seconds(min(30, 1 << min(failures, 5))))
        }
    }

    /// One connection, from the first hello until it breaks.
    private func follow(_ runtime: T3Runtime, onReady: () -> Void) async throws {
        // Checked before the key leaves this process.
        let about = try await get("/.well-known/t3/environment", at: runtime, authorized: false)
        guard T3JSON.text(about, "environmentId") == credential.environmentID else { throw T3Failure.unauthorized }
        if let version = (about["orchestrationProtocolVersion"] as? NSNumber)?.stringValue, version != Self.protocolVersion {
            throw T3Failure.incompatible
        }
        guard let ticketURL = runtime.url("/api/auth/websocket-ticket/rpc") else { throw T3Failure.closed }
        var request = URLRequest(url: ticketURL)
        request.httpMethod = "POST"
        let answer = try await send(request)
        guard let ticket = T3JSON.text(answer, "ticket").flatMap(T3Runtime.pathComponent),
              let url = runtime.url("/ws?orchestrationProtocol=\(Self.protocolVersion)&wsTicket=\(ticket)", scheme: "ws")
        else { throw T3Failure.closed }

        self.runtime = runtime
        let socket = http.webSocketTask(with: url)
        socket.maximumMessageSize = 128 * 1024 * 1024
        self.socket = socket
        socket.resume()
        try await write(["_tag": "Request", "id": "1", "tag": "orchestration.subscribeShell",
                         "payload": ["acceptShellDeltas": true], "headers": [String]()])
        while !Task.isCancelled {
            let message = try await socket.receive()
            let data: Data
            switch message {
            case .string(let text): data = Data(text.utf8)
            case .data(let bytes): data = bytes
            @unknown default: continue
            }
            let parsed = try? JSONSerialization.jsonObject(with: data)
            for object in (parsed as? [T3Object]) ?? (parsed as? T3Object).map({ [$0] }) ?? [] {
                try await handle(object, onReady: onReady)
            }
        }
    }

    private func handle(_ message: T3Object, onReady: () -> Void) async throws {
        let id = T3JSON.text(message, "requestId")
        switch T3JSON.text(message, "_tag") {
        case "Chunk" where id == "1":
            var changed = false
            for item in message["values"] as? [T3Object] ?? [] {
                switch shell.apply(item) {
                case .changed: changed = true
                case .unchanged: break
                case .needsSnapshot: throw T3Failure.closed
                }
            }
            try await write(["_tag": "Ack", "requestId": "1"])
            if changed {
                onReady()
                status = .connected
                readThreads()
                publish()
            }
        case "Chunk":
            try await write(["_tag": "Ack", "requestId": id ?? ""])
        case "Exit":
            guard let id, id != "1" else { throw T3Failure.closed }
            let exit = message["exit"] as? T3Object
            if T3JSON.text(exit, "_tag") == "Success" {
                calls.removeValue(forKey: id)?.resume()
            } else {
                let cause = (exit?["cause"] as? [T3Object])?.first?["error"] as? T3Object
                calls.removeValue(forKey: id)?.resume(throwing: T3Failure.refused(T3JSON.text(cause, "_tag") ?? "error"))
            }
        case "Ping":
            try await write(["_tag": "Pong"])
        case "Defect":
            throw T3Failure.closed
        default:
            break
        }
    }

    private func disconnect() {
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        runtime = nil
        shell = T3Shell()
        details = [:]
        reads = [:]
        let waiting = calls
        calls = [:]
        waiting.values.forEach { $0.resume(throwing: T3Failure.closed) }
    }

    private func write(_ object: T3Object) async throws {
        guard let socket else { throw T3Failure.closed }
        let data = try JSONSerialization.data(withJSONObject: object)
        try await socket.send(.string(String(decoding: data, as: UTF8.self)))
    }

    // MARK: HTTP

    private func get(_ path: String, at runtime: T3Runtime, authorized: Bool = true) async throws -> T3Object {
        guard let url = runtime.url(path) else { throw T3Failure.closed }
        return try await send(URLRequest(url: url), authorized: authorized)
    }

    private func send(_ request: URLRequest, authorized: Bool = true) async throws -> T3Object {
        var request = request
        request.setValue(Self.protocolVersion, forHTTPHeaderField: "x-t3-orchestration-protocol")
        if authorized { request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await http.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: break
        case 401, 403: throw T3Failure.unauthorized
        case 426: throw T3Failure.incompatible
        case let code: throw T3Failure.refused("\(code)")
        }
        guard let object = try JSONSerialization.jsonObject(with: data) as? T3Object else { throw T3Failure.closed }
        return object
    }

    // MARK: Threads

    private func tick() {
        guard status == .connected else { return }
        readThreads()
        publish()
    }

    /// Looks closer at the threads on the stage: at once when one starts to
    /// ask, otherwise only as often as the look is cheap.
    private func readThreads() {
        let now = Date()
        for session in shell.sessions(details: details, environmentID: nil, now: now) {
            let id = session.sessionID
            guard let thread = shell.threads[id] else { continue }
            let requestID = T3Shell.pendingRequest(thread).flatMap { T3JSON.text($0, "id") }
            let version = T3JSON.text(thread, "updatedAt")
            let last = reads[id] ?? Read()
            guard !last.running, last.version != version || last.requestID != requestID else { continue }
            if last.requestID == requestID, last.notBefore > now { continue }
            var next = last
            next.running = true
            reads[id] = next
            Task { await self.read(id, version: version, requestID: requestID) }
        }
        details = details.filter { shell.threads[$0.key] != nil }
        reads = reads.filter { shell.threads[$0.key] != nil }
    }

    private func read(_ id: String, version: String?, requestID: String?) async {
        let started = Date()
        var detail: T3Detail?
        if let runtime, let path = T3Runtime.pathComponent(id),
           let answer = try? await get("/api/orchestration/threads/\(path)/bounded", at: runtime),
           let projection = answer["projection"] as? T3Object {
            detail = T3Detail(projection: projection, pendingRequestID: requestID, threadID: id)
        }
        guard shell.threads[id] != nil else { return }
        // A long thread costs more to read, so it is read less often.
        let pause = max(3, Date().timeIntervalSince(started) * 40)
        reads[id] = Read(version: detail == nil ? nil : version, requestID: detail == nil ? nil : requestID,
                         notBefore: Date().addingTimeInterval(pause))
        guard let detail else { return }
        owned.formUnion(detail.nativeIDs)
        details[id] = detail
        readThreads()
        publish()
    }

    private func show(_ status: T3Status) {
        self.status = status
        publish()
    }

    private func publish() {
        guard status == .connected else { return onUpdate(Update(status: status)) }
        onUpdate(Update(
            status: status,
            sessions: shell.sessions(details: details, environmentID: credential.environmentID, now: Date()),
            asks: shell.asks(details: details),
            owned: owned
        ))
    }

    // MARK: Commands

    func decide(_ ask: T3Ask, _ decision: T3Ask.Decision) async throws {
        try await dispatch(["type": "runtime-request.respond", "threadId": ask.threadID,
                            "requestId": ask.requestID, "decision": decision.rawValue])
    }

    func answer(_ ask: T3Ask, _ answers: [String: T3Answer]) async throws {
        try await dispatch(["type": "runtime-request.respond", "threadId": ask.threadID,
                            "requestId": ask.requestID, "answers": answers.mapValues(\.json)])
    }

    func stopRun(threadID: String, runID: String) async throws {
        try await dispatch(["type": "run.interrupt", "threadId": threadID, "runId": runID])
    }

    /// The thread's next message; a busy thread gets it after this turn.
    func say(_ text: String, threadID: String) async throws {
        let isBusy = shell.threads[threadID].map(T3Shell.isBusy) ?? false
        try await dispatch(["type": "message.dispatch", "createdBy": "user", "creationSource": "web",
                            "threadId": threadID, "messageId": "message:\(UUID().uuidString.lowercased())",
                            "text": text, "attachments": [String](),
                            "dispatchMode": ["type": isBusy ? "queue_after_active" : "start_immediately"]])
    }

    private func dispatch(_ command: T3Object) async throws {
        guard status == .connected else { throw T3Failure.closed }
        var payload = command
        payload["commandId"] = "command:\(UUID().uuidString.lowercased())"
        let id = "\(nextCall)"
        nextCall += 1
        let data = try JSONSerialization.data(withJSONObject: [
            "_tag": "Request", "id": id, "tag": "orchestration.dispatchCommand", "payload": payload, "headers": [String](),
        ] as T3Object)
        guard let socket else { throw T3Failure.closed }
        let timeout = Task {
            try await Task.sleep(for: .seconds(20))
            self.expire(id)
        }
        defer { timeout.cancel() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            calls[id] = continuation
            socket.send(.string(String(decoding: data, as: UTF8.self))) { error in
                if error != nil { Task { await self.fail(id) } }
            }
        }
    }

    private func expire(_ id: String) { calls.removeValue(forKey: id)?.resume(throwing: T3Failure.timedOut) }
    private func fail(_ id: String) { calls.removeValue(forKey: id)?.resume(throwing: T3Failure.closed) }
}

/// The key must not follow a redirect to another address.
private final class T3NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

import AppKit
import Combine
import Foundation

/// The connection to T3 Code: off until the user presses Connect, then kept
/// up by itself. Its threads join the other agents through
/// `AgentActivityStore`.
@MainActor
final class T3CodeStore: ObservableObject {
    static let shared = T3CodeStore()

    enum Problem: Equatable { case notInstalled, notRunning, failed, notRevoked }

    @Published private(set) var status = T3Status.off
    @Published private(set) var busy = false
    @Published private(set) var problem: Problem?
    /// What went wrong with the last answer or message, for a few seconds.
    @Published private(set) var actionFailed = false

    @Published private(set) var update = T3Client.Update(status: .off)

    private var client: T3Client?
    private var credential: T3Credential?
    /// Answered here, waiting for the server to say so.
    private var settled: Set<String> = []
    private var generation = 0
    private var started = false

    var isConnected: Bool { credential != nil }
    /// Whether T3 Code has been used on this Mac.
    @Published private(set) var isInstalled = false

    static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoidBar/t3/connection.json")
    }

    /// Picks up the connection made earlier; never makes one.
    func start() {
        refresh()
        guard !started else { return }
        started = true
        guard let data = try? Data(contentsOf: Self.file),
              let saved = try? JSONDecoder().decode(T3Credential.self, from: data) else { return }
        open(saved)
    }

    func refresh() {
        let found = T3Runtime.command() != nil
        if isInstalled != found { isInstalled = found }
    }

    func stop() {
        started = false
        close()
    }

    // MARK: Connect

    /// Asks the `t3` command for a key that can read threads and answer them,
    /// and nothing else.
    func connect() {
        guard !busy else { return }
        guard let command = T3Runtime.command() else { problem = .notInstalled; return }
        guard let runtime = T3Runtime.current() else { problem = .notRunning; return }
        busy = true
        problem = nil
        let old = credential
        Task {
            let made = await Self.issue(command, runtime: runtime)
            busy = false
            guard let made else { problem = .failed; return }
            guard Self.save(made) else {
                problem = .failed
                _ = await Self.revoke(command, made)
                return
            }
            close()
            started = true
            open(made)
            if let old { _ = await Self.revoke(command, old) }
        }
    }

    /// Forgets the key and has T3 Code revoke it.
    func disconnect() {
        guard !busy, let old = credential else { return }
        close()
        credential = nil
        status = .off
        problem = nil
        try? FileManager.default.removeItem(at: Self.file)
        busy = true
        Task {
            var revoked = false
            if let command = T3Runtime.command() { revoked = await Self.revoke(command, old) }
            busy = false
            if !revoked { problem = .notRevoked }
        }
    }

    private func open(_ credential: T3Credential) {
        self.credential = credential
        status = .connecting
        generation += 1
        let current = generation
        let client = T3Client(credential: credential) { [weak self] update in
            Task { @MainActor in self?.receive(update, from: current) }
        }
        self.client = client
        Task { await client.start() }
    }

    private func close() {
        generation += 1
        let old = client
        client = nil
        settled = []
        update = T3Client.Update(status: .off)
        Task { await old?.stop() }
    }

    private func receive(_ update: T3Client.Update, from source: Int) {
        guard source == generation else { return }
        if status != update.status { status = update.status }
        settled.formIntersection(update.asks.compactMap(\.t3?.requestID))
        var shown = update
        shown.asks.removeAll { settled.contains($0.t3?.requestID ?? "") }
        self.update = shown
    }

    // MARK: Actions

    func decide(_ ask: T3Ask, _ decision: T3Ask.Decision) {
        settle(ask) { try await $0.decide(ask, decision) }
    }

    func answer(_ ask: T3Ask, _ answers: [String: T3Answer]) {
        settle(ask) { try await $0.answer(ask, answers) }
    }

    func stopRun(_ session: AgentSession) {
        guard let run = session.t3?.runID else { return }
        act { try await $0.stopRun(threadID: session.sessionID, runID: run) }
    }

    /// Returns whether the message was taken, so the field can keep it if not.
    func say(_ text: String, to session: AgentSession) async -> Bool {
        guard let client else { return false }
        do {
            try await client.say(text, threadID: session.sessionID)
            return true
        } catch {
            report()
            return false
        }
    }

    static func open(_ threadID: String, link: T3Link?) {
        if let url = link?.url(threadID: threadID), NSWorkspace.shared.open(url) { return }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.t3tools.t3code") {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Off the notch at once; back again if the answer did not get through.
    private func settle(_ ask: T3Ask, _ action: @escaping @Sendable (T3Client) async throws -> Void) {
        settled.insert(ask.requestID)
        update.asks.removeAll { $0.t3?.requestID == ask.requestID }
        act(action) { self.settled.remove(ask.requestID) }
    }

    private func act(_ action: @escaping @Sendable (T3Client) async throws -> Void, onFailure: @escaping () -> Void = {}) {
        guard let client else { return onFailure() }
        Task {
            do { try await action(client) } catch {
                onFailure()
                report()
            }
        }
    }

    private func report() {
        actionFailed = true
        Task {
            try? await Task.sleep(for: .seconds(5))
            actionFailed = false
        }
    }

    // MARK: The key

    private static func save(_ credential: T3Credential) -> Bool {
        let folder = file.deletingLastPathComponent()
        guard let data = try? JSONEncoder().encode(credential),
              (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                        attributes: [.posixPermissions: 0o700])) != nil else { return false }
        // Created unreadable to others, never narrowed afterwards.
        try? FileManager.default.removeItem(at: file)
        return FileManager.default.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600])
    }

    private nonisolated static func issue(_ command: URL, runtime: T3Runtime) async -> T3Credential? {
        guard let url = runtime.url("/.well-known/t3/environment"),
              let (about, _) = try? await URLSession.shared.data(from: url),
              let environment = T3JSON.text(try? JSONSerialization.jsonObject(with: about) as? T3Object, "environmentId"),
              let data = await output(command, ["auth", "session", "issue", "--scope", "orchestration:read",
                                                "--scope", "orchestration:operate", "--label", "VoidBar",
                                                "--ttl", "90d", "--json"])
        else { return nil }
        return credential(data, environmentID: environment)
    }

    nonisolated static func credential(_ data: Data, environmentID: String) -> T3Credential? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? T3Object,
              let token = T3JSON.text(object, "token"), let session = T3JSON.text(object, "sessionId") else { return nil }
        return T3Credential(token: token, sessionID: session, environmentID: environmentID,
                            expiresAt: T3JSON.date(object, "expiresAt"))
    }

    private nonisolated static func revoke(_ command: URL, _ credential: T3Credential) async -> Bool {
        await output(command, ["auth", "session", "revoke", credential.sessionID]) != nil
    }

    /// Standard output, or nil when the command failed or took too long.
    private nonisolated static func output(_ command: URL, _ arguments: [String]) async -> Data? {
        await Task.detached(priority: .userInitiated) { () -> Data? in
            let process = Process()
            process.executableURL = command
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let deadline = DispatchWorkItem { process.terminate() }
            DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: deadline)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            deadline.cancel()
            return process.terminationStatus == 0 ? data : nil
        }.value
    }

    #if DEBUG
    /// Capture-only: a made-up connection. See `DemoCapture`.
    func showDemo(_ status: T3Status) {
        started = true
        self.status = status
    }
    #endif
}

import Foundation
import Combine

enum AgentActivityFiles {
    /// The feed `agent-events.py` appends to.
    static var feed: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoidBar/agents/events.jsonl")
    }

    /// Whether the hooks have ever written anything — the tab turns itself on
    /// for people who set them up.
    static var feedExists: Bool {
        FileManager.default.fileExists(atPath: feed.path)
    }
}

/// Reads the feed incrementally: only the bytes appended since the last look,
/// starting over when the hook trims the file (a new inode or a smaller size).
/// Lives on the store's serial queue, never on the main thread — hence
/// the unchecked conformance.
final class AgentFeedTail: @unchecked Sendable {
    let url: URL
    private(set) var feed = AgentFeed()
    private var offset: UInt64 = 0
    private var inode: UInt64?

    init(url: URL) { self.url = url }

    /// Returns true when something new was read.
    @discardableResult
    func poll() -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.uint64Value else { return false }
        let node = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        if node != inode || size < offset {
            inode = node
            offset = 0
            feed = AgentFeed()
        }
        guard size > offset, let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.read(upToCount: Int(size - offset)), !data.isEmpty else { return false }
        // Only whole lines; a line still being written waits for the next look.
        guard let lastNewline = data.lastIndex(of: UInt8(ascii: "\n")) else { return false }
        let complete = data[data.startIndex...lastNewline]
        offset += UInt64(complete.count)
        feed.apply(lines: Substring(String(decoding: complete, as: UTF8.self)))
        return true
    }

    func prune(now: Date) { feed.prune(now: now) }
}

/// What every coding agent is doing right now, for the Agents tab and the
/// island. Reads the hook feed once a second — appends are tiny, and a stat
/// that finds nothing new costs next to nothing — and Codex's own logs every
/// few seconds as a fallback.
@MainActor
final class AgentActivityStore: ObservableObject {
    /// Visible sessions, most urgent first. Published only when it changes,
    /// so the island does not redraw on every tick.
    @Published private(set) var sessions: [AgentSession] = []
    @Published private(set) var summary = AgentSummary()
    @Published private(set) var hooksInstalled = AgentActivityFiles.feedExists
    /// Permissions that can be answered from the notch, oldest first.
    @Published private(set) var asks: [AgentAsk] = []
    /// The T3 Code connection behind some of the sessions.
    let t3 = T3CodeStore.shared
    /// The session whose journey is open in the Agents tab.
    @Published var focusedID: String?

    private let queue = DispatchQueue(label: "voidbar.agents", qos: .utility)
    private let tail: AgentFeedTail
    private var rollouts: [AgentSession] = []
    private var lastRolloutScan = Date.distantPast
    private var timer: Timer?
    private var askServer: AgentAskServer?
    private var hookAsks: [AgentAsk] = []
    private var t3Changes: AnyCancellable?
    #if DEBUG
    private var showsDemo = false
    #endif

    init(feed: URL = AgentActivityFiles.feed) {
        tail = AgentFeedTail(url: feed)
    }

    func start(answersAsks: Bool = true) {
        guard timer == nil else { return }
        if answersAsks {
            let path = tail.url.deletingLastPathComponent().appendingPathComponent("ask.sock").path
            let server = AgentAskServer(path: path) { [weak self] asks in
                DispatchQueue.main.async {
                    self?.hookAsks = asks
                    self?.collectAsks()
                }
            }
            if server.start() { askServer = server }
        }
        t3Changes = t3.$update.dropFirst().sink { [weak self] _ in
            // After the property has its new value.
            DispatchQueue.main.async {
                self?.collectAsks()
                self?.tick()
            }
        }
        t3.start()
        tick()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        askServer?.stop()
        askServer = nil
        t3Changes = nil
        t3.stop()
        hookAsks = []
        asks = []
    }

    /// The hook's requests and T3 Code's. A thread's request also reaches the
    /// hook; that copy is let go, so the same question is asked once.
    private func collectAsks() {
        #if DEBUG
        if showsDemo { return }
        #endif
        let owned = t3.update.owned
        for ask in hookAsks where owned.contains(ask.sessionID) { askServer?.release(ask.id) }
        let all = hookAsks.filter { !owned.contains($0.sessionID) } + t3.update.asks
        if asks != all { asks = all }
    }

    func answer(_ ask: AgentAsk, _ answer: AgentAskServer.Answer) {
        if let request = ask.t3 {
            t3.decide(request, answer == .allow ? .accept : .decline)
            return
        }
        askServer?.answer(ask.id, answer)
        // Gone from the notch at once; the server confirms a moment later.
        hookAsks.removeAll { $0.id == ask.id }
        asks.removeAll { $0.id == ask.id }
    }

    /// Requests whose session has moved on were answered in Claude Code.
    private func releaseSettledAsks() {
        for ask in hookAsks {
            guard let session = sessions.first(where: { $0.id == ask.agentID }),
                  session.recordedState != .waiting,
                  session.lastEventAt > ask.receivedAt.addingTimeInterval(0.5) else { continue }
            askServer?.release(ask.id)
        }
    }

    private var ticking = false

    private func tick() {
        #if DEBUG
        if showsDemo { return }
        #endif
        guard !ticking else { return }
        ticking = true
        let tail = self.tail
        let scanRollouts = Date().timeIntervalSince(lastRolloutScan) > 5
        let previousRollouts = rollouts
        let threads = t3.update.sessions, owned = t3.update.owned
        queue.async {
            let now = Date()
            tail.poll()
            tail.prune(now: now)
            let rollouts = scanRollouts ? CodexRolloutActivity.recent(now: now) : previousRollouts
            let visible = tail.feed.visible(at: now, extra: rollouts, threads: threads, owned: owned)
            let exists = FileManager.default.fileExists(atPath: tail.url.path)
            DispatchQueue.main.async {
                self.ticking = false
                if scanRollouts {
                    self.rollouts = rollouts
                    self.lastRolloutScan = now
                }
                if self.hooksInstalled != exists { self.hooksInstalled = exists }
                if self.sessions != visible { self.sessions = visible }
                self.releaseSettledAsks()
                let summary = AgentSummary(sessions: visible, now: now)
                if self.summary != summary { self.summary = summary }
            }
        }
    }
}

#if DEBUG
extension AgentActivityStore {
    /// Capture-only: invented sessions. See `DemoCapture`.
    func showDemo(_ sessions: [AgentSession], asks: [AgentAsk] = []) {
        showsDemo = true
        self.asks = asks
        self.sessions = sessions
        summary = AgentSummary(sessions: sessions)
    }
}
#endif

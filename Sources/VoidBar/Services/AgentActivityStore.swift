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
    /// The session whose journey is open in the Agents tab.
    @Published var focusedID: String?

    private let queue = DispatchQueue(label: "voidbar.agents", qos: .utility)
    private let tail: AgentFeedTail
    private var rollouts: [AgentSession] = []
    private var lastRolloutScan = Date.distantPast
    private var timer: Timer?
    #if DEBUG
    private var showsDemo = false
    #endif

    init(feed: URL = AgentActivityFiles.feed) {
        tail = AgentFeedTail(url: feed)
    }

    func start() {
        guard timer == nil else { return }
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
        queue.async {
            let now = Date()
            tail.poll()
            tail.prune(now: now)
            let rollouts = scanRollouts ? CodexRolloutActivity.recent(now: now) : previousRollouts
            let visible = tail.feed.visible(at: now, extra: rollouts)
            let exists = FileManager.default.fileExists(atPath: tail.url.path)
            DispatchQueue.main.async {
                self.ticking = false
                if scanRollouts {
                    self.rollouts = rollouts
                    self.lastRolloutScan = now
                }
                if self.hooksInstalled != exists { self.hooksInstalled = exists }
                if self.sessions != visible { self.sessions = visible }
                let summary = AgentSummary(sessions: visible, now: now)
                if self.summary != summary { self.summary = summary }
            }
        }
    }
}

#if DEBUG
extension AgentActivityStore {
    /// Capture-only: invented sessions. See `DemoCapture`.
    func showDemo(_ sessions: [AgentSession]) {
        showsDemo = true
        self.sessions = sessions
        summary = AgentSummary(sessions: sessions)
    }
}
#endif

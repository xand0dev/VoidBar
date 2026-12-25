import Foundation

/// A permission an agent is waiting for: held open by Claude Code's hook, or
/// pending in T3 Code.
struct AgentAsk: Identifiable, Equatable, Sendable {
    let id: Int
    let source: AgentSource
    let sessionID: String
    let tool: String
    /// The whole command or input, unabridged: it is what gets approved.
    let text: String
    let receivedAt: Date
    /// Set for a request of a T3 Code thread, which is answered there.
    var t3: T3Ask?

    var agentID: String { "\(source.rawValue)/\(sessionID)" }

    /// A stable number for a T3 Code request, below the hook's own.
    static func t3ID(_ requestID: String) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in requestID.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return -1 - Int(hash >> 2)
    }
}

/// Where `agent-events.py` brings permission requests: a Unix socket in the
/// owner-only feed folder. The hook keeps its connection open until it gets an
/// answer; when Claude Code is answered directly it ends the hook, the
/// connection closes, and the request leaves the notch.
///
/// All state lives on `queue`.
final class AgentAskServer: @unchecked Sendable {
    enum Answer: String { case allow, deny }

    private struct Link {
        let source: DispatchSourceRead
        var buffer = Data()
        var ask: AgentAsk?
    }

    private let path: String
    private let onChange: @Sendable ([AgentAsk]) -> Void
    private let queue = DispatchQueue(label: "voidbar.agents.asks", qos: .userInitiated)
    private var listener: DispatchSourceRead?
    private var links: [Int32: Link] = [:]
    private var nextID = 0

    private static let maxRequest = 256 * 1024

    init(path: String, onChange: @escaping @Sendable ([AgentAsk]) -> Void) {
        self.path = path
        self.onChange = onChange
    }

    /// Returns false when the socket cannot be opened; the tab then only
    /// shows who waits.
    @discardableResult
    func start() -> Bool {
        queue.sync {
            guard listener == nil else { return true }
            var address = sockaddr_un()
            address.sun_family = sa_family_t(AF_UNIX)
            let bytes = Array(path.utf8)
            guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return false }
            withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }

            try? FileManager.default.createDirectory(
                atPath: (path as NSString).deletingLastPathComponent,
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            unlink(path)
            let fd = socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0 else { return false }
            let bound = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 16) == 0 else {
                close(fd)
                return false
            }
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
            source.setEventHandler { [weak self] in self?.accept(fd) }
            source.setCancelHandler { close(fd) }
            source.resume()
            listener = source
            return true
        }
    }

    /// Lets every request go back to its own prompt.
    func stop() {
        queue.sync {
            guard listener != nil else { return }
            listener?.cancel()
            listener = nil
            unlink(path)
            links.values.forEach { $0.source.cancel() }
            links = [:]
        }
    }

    func answer(_ id: Int, _ answer: Answer) {
        queue.async { self.finish(id, answer) }
    }

    /// Drops a request that was settled elsewhere.
    func release(_ id: Int) {
        queue.async { self.finish(id, nil) }
    }

    private func finish(_ id: Int, _ answer: Answer?) {
        guard let fd = links.first(where: { $0.value.ask?.id == id })?.key else { return }
        if let answer {
            let data = Array((answer.rawValue + "\n").utf8)
            _ = write(fd, data, data.count)
        }
        drop(fd)
    }

    private func accept(_ listening: Int32) {
        while true {
            let fd = Darwin.accept(listening, nil, nil)
            guard fd >= 0 else { return }
            var on: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
            source.setEventHandler { [weak self] in self?.read(fd) }
            source.setCancelHandler { close(fd) }
            links[fd] = Link(source: source)
            source.resume()
        }
    }

    private func read(_ fd: Int32) {
        var chunk = [UInt8](repeating: 0, count: 16 * 1024)
        let count = Darwin.read(fd, &chunk, chunk.count)
        if count < 0, errno == EAGAIN || errno == EINTR { return }
        guard count > 0, var link = links[fd], link.ask == nil else { return drop(fd) }
        link.buffer.append(contentsOf: chunk[0..<count])
        guard link.buffer.count <= Self.maxRequest else { return drop(fd) }
        if link.buffer.last == UInt8(ascii: "\n") {
            guard let ask = Self.parse(link.buffer, id: nextID) else { return drop(fd) }
            nextID += 1
            link.ask = ask
            link.buffer = Data()
            links[fd] = link
            publish()
        } else {
            links[fd] = link
        }
    }

    static func parse(_ data: Data, id: Int, now: Date = Date()) -> AgentAsk? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let source = (object["src"] as? String).flatMap(AgentSource.init(rawValue:)),
              let session = object["sid"] as? String, !session.isEmpty,
              let tool = object["tool"] as? String, !tool.isEmpty,
              let text = object["text"] as? String, !text.isEmpty else { return nil }
        return AgentAsk(id: id, source: source, sessionID: session, tool: tool, text: text, receivedAt: now)
    }

    private func drop(_ fd: Int32) {
        guard let link = links.removeValue(forKey: fd) else { return }
        link.source.cancel()
        if link.ask != nil { publish() }
    }

    private func publish() {
        onChange(links.values.compactMap(\.ask).sorted { $0.id < $1.id })
    }
}

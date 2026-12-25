import Foundation
import Combine

struct TickTickTask: Identifiable, Equatable {
    let id: String
    let title: String
    let isCompleted: Bool
    let dueDate: Date?
    let priority: Int // 0, 1, 3, 5
}

@MainActor
final class TickTickStore: ObservableObject {
    @Published var tasks: [TickTickTask] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    /// The private calendar link from TickTick, set in Preferences.
    @Published private(set) var link: String

    var isConnected: Bool { !link.isEmpty }

    private static let linkKey = "tickTickCalendarURL"
    private let defaults: UserDefaults
    private var timer: Timer?
    /// Outdates a request still in flight when the link changes under it.
    private var generation = 0
    #if DEBUG
    /// Set by `showDemo`: the subscription URL is never fetched.
    fileprivate(set) var showsDemo = false
    #endif

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        link = defaults.string(forKey: Self.linkKey) ?? ""
        if isConnected { Task { await fetchTasks() } }
        schedule()
    }

    deinit {
        timer?.invalidate()
    }

    /// Every 15 minutes, and only while there is something to ask.
    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard isConnected else { return }
        let timer = Timer(timeInterval: 15 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.fetchTasks() }
        }
        timer.tolerance = 60
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Saves the link, or forgets it when empty, and reads the tasks again.
    func connect(to text: String) async {
        let link = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard link != self.link else { return }
        self.link = link
        generation += 1
        tasks = []
        errorMessage = nil
        isLoading = false
        if link.isEmpty { defaults.removeObject(forKey: Self.linkKey) } else { defaults.set(link, forKey: Self.linkKey) }
        schedule()
        if isConnected { await fetchTasks() }
    }

    /// Calendar apps hand the link out as `webcal://`; it is plain HTTPS.
    nonisolated static func address(_ link: String) -> URL? {
        guard var parts = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), ["webcal", "http", "https"].contains(scheme),
              parts.host?.isEmpty == false else { return nil }
        parts.scheme = "https"
        return parts.url
    }

    func fetchTasks() async {
        #if DEBUG
        if showsDemo { return }
        #endif
        guard isConnected, !isLoading else { return }
        guard let url = Self.address(link) else {
            errorMessage = localized("This is not a calendar link. It starts with https:// or webcal://.")
            return
        }

        let request = generation
        isLoading = true
        defer { if request == generation { isLoading = false } }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard request == generation else { return }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                errorMessage = localized("TickTick did not accept the link. Copy it again from TickTick.")
                return
            }
            let text = String(decoding: data, as: UTF8.self)
            guard text.contains("BEGIN:VCALENDAR") else {
                errorMessage = localized("There is no calendar behind this link. Copy it again from TickTick.")
                return
            }
            tasks = ICalTasks.parse(text)
            errorMessage = nil
        } catch {
            guard request == generation else { return }
            // Tasks already on screen stay there through a dropped connection.
            errorMessage = error.localizedDescription
        }
    }
}

#if DEBUG
extension TickTickStore {
    /// Capture-only: invented tasks. See `DemoCapture`.
    func showDemo(_ demo: [TickTickTask]) {
        showsDemo = true
        link = "https://example.com/tasks.ics"
        tasks = demo
        isLoading = false
        errorMessage = nil
    }
}
#endif

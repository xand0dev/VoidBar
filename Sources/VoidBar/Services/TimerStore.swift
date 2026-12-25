import Foundation
import Combine
import UserNotifications

@MainActor
final class TimerStore: ObservableObject {
    enum State {
        case idle
        case running
        case paused
    }

    @Published var state: State = .idle
    @Published var timeRemaining: TimeInterval = 25 * 60
    @Published var selectedDuration: TimeInterval = 25 * 60
    @Published var completedToday: Int = 0
    
    private var timer: Timer?
    /// When the running session ends. The clock is read, not counted: ticks
    /// stop while the Mac sleeps and arrive late when it is busy.
    private var endsAt: Date?
    private let defaults: UserDefaults
    private var lastCompletionDate: Date?

    var formattedTime: String {
        let total = Int(timeRemaining.rounded(.up))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
    
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        completedToday = defaults.integer(forKey: "pomodoroCompletedToday")
        if let lastDate = defaults.object(forKey: "pomodoroLastDate") as? Date {
            lastCompletionDate = lastDate
        }
        checkNewDay()
    }

    func start(now: Date = Date()) {
        guard state != .running else { return }
        checkNewDay()
        requestNotificationAccess()
        if state == .idle {
            timeRemaining = selectedDuration
        }
        state = .running
        endsAt = now.addingTimeInterval(timeRemaining)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.05
        // `.common`, so an open menu does not freeze the countdown.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func pause(now: Date = Date()) {
        guard state == .running else { return }
        if let endsAt { timeRemaining = max(0, endsAt.timeIntervalSince(now)) }
        endsAt = nil
        state = .paused
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        state = .idle
        endsAt = nil
        timer?.invalidate()
        timer = nil
        timeRemaining = selectedDuration
    }
    
    func selectDuration(_ duration: TimeInterval) {
        selectedDuration = duration
        if state == .idle {
            timeRemaining = duration
        }
    }

    func tick(now: Date = Date()) {
        guard state == .running, let endsAt else { return }
        let left = endsAt.timeIntervalSince(now)
        // Less than half a tick away is now: waiting for the next one would
        // announce the end a second late.
        if left > 0.5 {
            timeRemaining = left.rounded()
        } else {
            finish()
        }
    }

    private func finish() {
        checkNewDay()
        completedToday += 1
        lastCompletionDate = Date()
        defaults.set(completedToday, forKey: "pomodoroCompletedToday")
        defaults.set(lastCompletionDate, forKey: "pomodoroLastDate")
        
        reset()
        deliverCompletionNotification()
    }

    /// Notifications need an app bundle; tests run without one, and asking
    /// there is a crash rather than an error.
    private var canNotify: Bool { Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app" }

    private func requestNotificationAccess() {
        guard canNotify else { return }
        Task {
            _ = try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
        }
    }

    private func deliverCompletionNotification() {
        guard canNotify else { return }
        let content = UNMutableNotificationContent()
        content.title = localized("Focus session finished")
        content.body = localized("Time for a break. Finished today: %d", completedToday)
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "voidbar.pomodoro.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        Task {
            try? await UNUserNotificationCenter.current().add(request)
        }
    }
    
    /// Also called when the tab is shown, so yesterday's count does not greet
    /// the morning.
    func checkNewDay() {
        guard let lastDate = lastCompletionDate else { return }
        if !Calendar.current.isDateInToday(lastDate) {
            completedToday = 0
            defaults.set(0, forKey: "pomodoroCompletedToday")
        }
    }
}

#if DEBUG
extension TimerStore {
    /// Capture-only: an invented count, dated now so it is neither reset nor
    /// saved. See `DemoCapture`.
    func showDemo(completedToday count: Int) {
        lastCompletionDate = Date()
        completedToday = count
    }
}
#endif

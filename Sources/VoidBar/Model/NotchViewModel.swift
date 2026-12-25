import AppKit
import Combine

@MainActor
final class NotchViewModel: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable, Codable {
        case home, media, sound, shelf, clipboard, snippets, calendar, timer, translate, notes, teleprompter, monitor, weather, tasks, usage, agents
        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .home: return "square.grid.2x2.fill"
            case .media: return "music.note"
            case .sound: return "slider.vertical.3"
            case .shelf: return "tray.full.fill"
            case .clipboard: return "list.clipboard.fill"
            case .snippets: return "pin.fill"
            case .calendar: return "calendar"
            case .timer: return "timer"
            case .translate: return "translate"
            case .notes: return "note.text"
            case .teleprompter: return "text.line.first.and.arrowtriangle.forward"
            case .monitor: return "cpu"
            case .weather: return "cloud.sun"
            case .tasks: return "checkmark.circle"
            case .usage: return "gauge.with.dots.needle.33percent"
            case .agents: return "point.3.connected.trianglepath.dotted"
            }
        }

        var title: String {
            switch self {
            case .home: return localized("Overview")
            case .media: return localized("Music")
            case .sound: return localized("Sound")
            case .shelf: return localized("Shelf")
            case .clipboard: return localized("Clipboard")
            case .snippets: return localized("Snippets")
            case .calendar: return localized("Calendar")
            case .timer: return localized("Timer")
            case .translate: return localized("Translate")
            case .notes: return localized("Notes")
            case .teleprompter: return localized("Teleprompter")
            case .monitor: return localized("Monitor")
            case .weather: return localized("Weather")
            case .tasks: return localized("Tasks")
            case .usage: return localized("Usage")
            case .agents: return localized("Agents")
            }
        }

        /// Off until chosen in Preferences: the system monitor is for the few
        /// who want it, and the usage tab only means something to people who
        /// run Claude Code or Codex.
        ///
        /// The agents tab is on for whoever has Claude Code or Codex: it sets
        /// its own hook up from there.
        var enabledByDefault: Bool {
            if self == .agents { return AgentActivityFiles.feedExists || AgentHookSetup.toolsFound() }
            return self != .monitor && self != .usage
        }

        /// Where the tab sits in the bar: what is playing, work, small tools,
        /// and the system.
        var group: Int {
            switch self {
            case .home, .media, .sound: return 0
            case .calendar, .tasks, .timer, .agents, .usage: return 1
            case .shelf, .clipboard, .snippets, .notes, .translate, .teleprompter: return 2
            case .monitor, .weather: return 3
            }
        }

        /// Tabs with a field in them. Landing on one hands it the keyboard, so
        /// that arriving and typing is a single move.
        var needsKeyboard: Bool { self == .translate || self == .snippets || self == .notes || self == .teleprompter }

    }

    @Published var tabManager = TabManager()

    @Published var isOpen = false {
        didSet {
            if isOpen != oldValue {
                HapticManager.play(.alignment)
                updateMonitor()
                if isOpen, tab == .timer { timer.checkNewDay() }
            }
        }
    }
    @Published var isDropTargeted = false
    @Published var tab: Tab = .home {
        didSet {
            // Opening the tab only re-checks the status. The permission prompt
            // is the user's own press on the button inside the pane: this is
            // Calendar deserves an explanation before the system dialog, not
            // after, so switching tabs only refreshes the current status.
            if tab == .calendar { calendar.refreshAccess() }
            // Weather reveals an approximate location through the public IP.
            // Do not make that request merely because the app launched; the
            // first visit to the pane is the user's explicit opt-in.
            if tab == .weather { weather.start() }
            if tab == .timer { timer.checkNewDay() }
            updateMonitor()
            // The snippets file is edited from outside the app, so it is read
            // on the way in rather than held from launch.
            if tab == .snippets { snippets.reload() }
            // Leaving the notes sweeps out the blank ones — they cost one
            // hover to recreate, and a trail of empty cards is the clutter a
            // scratchpad exists to avoid.
            if oldValue == .notes, tab != .notes { notes.leave() }
            // Leaving the tab that types gives the keyboard straight back.
            if !tab.needsKeyboard { wantsKeyboard = false }
        }
    }

    /// Whether the panel currently holds the keyboard.
    ///
    /// Tracked apart from `tab` because the two come apart in one direction:
    /// clicking into another app drops the claim without changing which tab is
    /// showing, so the text one was typing survives and the panel is free to
    /// collapse. Landing on a tab that types always raises it again — there is
    /// no such thing as a panel that shows a field but cannot receive a key.
    @Published var wantsKeyboard = false

    /// Changes when the panel moves to another display.
    @Published var geometry: NotchGeometry
    let media: MediaController
    let shelf: ShelfStore
    let clipboard: ClipboardStore
    let calendar: CalendarStore
    let translator: Translator
    let snippets: SnippetStore
    let timer: TimerStore
    let notes: NoteStore
    let teleprompter: TeleprompterStore
    let monitor: SystemMonitorStore
    let weather: WeatherStore
    let tickTick: TickTickStore
    let usage: AgentUsageStore
    /// Observed directly by the island and the pane, not forwarded: it
    /// changes with every tool call an agent makes.
    let agents: AgentActivityStore
    let sound: SoundStore
    let caffeine: CaffeineStore

    private var cancellables = Set<AnyCancellable>()
    private var diskObserver: Any?

    init(geometry: NotchGeometry) {
        self.geometry = geometry
        self.media = MediaController()
        self.shelf = ShelfStore()
        self.clipboard = ClipboardStore()
        self.calendar = CalendarStore()
        self.translator = Translator()
        self.snippets = SnippetStore()
        self.timer = TimerStore()
        self.notes = NoteStore()
        self.teleprompter = TeleprompterStore()
        self.monitor = SystemMonitorStore()
        self.weather = WeatherStore()
        self.tickTick = TickTickStore()
        self.usage = AgentUsageStore()
        self.agents = AgentActivityStore()
        self.sound = SoundStore()
        self.caffeine = CaffeineStore()
        // Open on the first tab of the rail — the overview, unless it was
        // switched off or moved.
        tab = tabManager.activeTabs.first ?? .media

        // The panel header reads through to the stores — counters, the source
        // name, the equalizer. Nested ObservableObjects do not propagate on
        // their own, so those would only refresh when something else happened
        // to redraw the view.
        //
        // Forwarded only while the panel is open. Collapsed, there is nothing
        // these redraws could change — the panel is a black shape — yet the
        // stores keep their own schedule: a track change every few minutes, a
        // copy whenever one happens, and each send re-evaluated the whole
        // view for nobody. Opening repaints from the stores directly, because
        // `isOpen` is itself @Published and its own send does that.
        //
        // The stores with a text field in their pane — the translator, the
        // snippets and the notes — are deliberately absent. They change on every
        // keystroke, and redrawing the whole panel per letter costs more than a
        // stale counter: it rebuilds the field, which drops the focus, so the
        // first letter typed is also the last one that lands. Their panes
        // observe them directly, and the header counter refreshes anyway,
        // because the list is only ever re-read on the way into the tab.
        // Stores that power the Dynamic Island must always forward their
        // changes — the island is visible when the panel is *closed*.
        for child in [
            media.objectWillChange,
            timer.objectWillChange,
            weather.objectWillChange
        ] {
            child
                .sink { [weak self] _ in
                    self?.objectWillChange.send()
                }
                .store(in: &cancellables)
        }

        // The remaining stores only matter when the panel is open.
        for child in [
            shelf.objectWillChange,
            clipboard.objectWillChange,
            calendar.objectWillChange,
            monitor.objectWillChange,
            tickTick.objectWillChange
        ] {
            child
                .sink { [weak self] _ in
                    guard let self, self.isOpen || self.isDropTargeted else { return }
                    self.objectWillChange.send()
                }
                .store(in: &cancellables)
        }
    }

    /// Size of the visible body for the current state.
    var bodySize: CGSize {
        isOpen || isDropTargeted ? geometry.expandedSize : geometry.notchSize
    }

    /// Off switch for people who copy images all day and do not want them kept.
    static let saveClipboardImagesKey = "saveClipboardImages"

    /// Defaults to on: the feature is the reason the folder exists.
    static var saveClipboardImagesEnabled: Bool {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: saveClipboardImagesKey) != nil else { return true }
        return defaults.bool(forKey: saveClipboardImagesKey)
    }

    /// Hover and click both land here. A tab that types takes the keyboard
    /// either way: showing a field one cannot type into is worse than briefly
    /// dimming the caret of the window underneath, and the dwell threshold on
    /// the rail already keeps a passing pointer from arriving here at all.
    func select(_ tab: Tab) {
        self.tab = tab
        if tab.needsKeyboard { wantsKeyboard = true }
    }

    func start() {
        media.start()
        shelf.load()
        snippets.reload()
        // Only picks up where it left off if access was granted earlier; it
        // never prompts on its own.
        calendar.start()
        if tab == .weather { weather.start() }
        sound.start()
        agents.start()

        // Screenshots reach the shelf through here whether they were taken on
        // this Mac or on a phone: a copy made on the phone arrives in the same
        // pasteboard, carried over by Continuity.
        //
        // The switch is asked by the store before it touches image data, not
        // here after the fact: turned off, a copied picture used to be encoded
        // to PNG in full just to be dropped on this doorstep — pure heat on
        // exactly the machines whose owners turned the feature off.
        clipboard.wantsImages = { Self.saveClipboardImagesEnabled }
        clipboard.onImage = { [weak self] png in
            guard let self, let url = ScreenshotVault.save(png) else { return }
            self.shelf.add([url])
            // The next opening shows it. An open panel stays where it is: the
            // copy may well have been made in the middle of typing a note.
            if !self.isOpen, self.tabManager.activeTabs.contains(.shelf) { self.tab = .shelf }
        }
        clipboard.start()
        diskObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didMountNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.shelf.diskMounted() }
        }
    }

    /// The load is measured only while somebody is looking at it.
    private func updateMonitor() {
        monitor.setActive(isOpen && tab == .monitor)
    }

    func stop() {
        if let diskObserver { NSWorkspace.shared.notificationCenter.removeObserver(diskObserver) }
        diskObserver = nil
        media.stop()
        clipboard.stop()
        calendar.stop()
        monitor.setActive(false)
        agents.stop()
        // Taps go with the app anyway; stopping them first is just tidier.
        sound.stop()
        caffeine.turnOff()
        weather.stop()
        // Whatever was typed makes it to disk even when quitting mid-thought.
        notes.flush()
        teleprompter.flush()
    }

    func accept(urls: [URL]) -> Bool {
        shelf.add(urls)
        tab = .shelf
        return true
    }
}

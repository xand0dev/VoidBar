import XCTest
@testable import VoidBar

@MainActor
final class StoresTests: XCTestCase {
    // XCTest calls setUp and tearDown outside the main actor, one test at a time.
    nonisolated(unsafe) private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("voidbar-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    private func defaults() -> UserDefaults {
        // A path keeps the file in the test's own folder instead of leaving
        // one more behind in Preferences.
        UserDefaults(suiteName: folder.appendingPathComponent("prefs-\(UUID().uuidString)").path)!
    }

    // MARK: Snippets

    func testUnnamedSnippetSurvivesRelaunch() {
        let file = folder.appendingPathComponent("snippets.json")
        let store = SnippetStore(file: file)
        store.add(label: "Mail", text: "a@b.c")
        store.add(label: "", text: "no name")

        let next = SnippetStore(file: file)
        next.reload()
        XCTAssertEqual(next.items.map(\.text), ["no name", "a@b.c"])
        next.add(label: "Third", text: "3")
        XCTAssertEqual(next.items.count, 3)
        next.remove(next.items[1])
        XCTAssertEqual(next.items.map(\.text), ["3", "a@b.c"])
    }

    func testUnreadableFilesAreSetAsideBeforeWriting() throws {
        let snippets = folder.appendingPathComponent("snippets.json")
        try Data("[{\"text\": \"mine\",}} oops".utf8).write(to: snippets)
        let store = SnippetStore(file: snippets)
        store.add(label: "", text: "new")
        let notes = folder.appendingPathComponent("notes.json")
        try Data("not json".utf8).write(to: notes)
        NoteStore(file: notes).flush()

        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        let snippetCopy = try XCTUnwrap(names.first { $0.hasPrefix("snippets-unreadable-") })
        XCTAssertTrue(names.contains { $0.hasPrefix("notes-unreadable-") })
        let kept = try String(contentsOf: folder.appendingPathComponent(snippetCopy), encoding: .utf8)
        XCTAssertTrue(kept.contains("mine"))
    }

    // MARK: Timer

    func testTimerFollowsTheClock() {
        let timer = TimerStore(defaults: defaults())
        let start = Date()
        timer.selectDuration(600)
        timer.start(now: start)
        timer.start(now: start.addingTimeInterval(50))
        // One late tick after a nap: the time is right all the same.
        timer.tick(now: start.addingTimeInterval(100))
        XCTAssertEqual(timer.timeRemaining, 500)
        timer.pause(now: start.addingTimeInterval(200))
        XCTAssertEqual(timer.timeRemaining, 400, accuracy: 0.01)
        timer.start(now: start.addingTimeInterval(1000))
        timer.tick(now: start.addingTimeInterval(1399))
        XCTAssertEqual(timer.state, .running)
        timer.tick(now: start.addingTimeInterval(1400))
        XCTAssertEqual(timer.state, .idle)
        XCTAssertEqual(timer.completedToday, 1)
        XCTAssertEqual(timer.timeRemaining, 600)
    }

    // MARK: Tasks

    func testCalendarFeed() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Kyiv")!
        let feed = [
            "BEGIN:VCALENDAR",
            "BEGIN:VTIMEZONE", "DTSTART:19700101T000000", "END:VTIMEZONE",
            "BEGIN:VEVENT", "UID:1", "SUMMARY:Buy milk\\, bread", "DTSTART;VALUE=DATE:20261227",
            "BEGIN:VALARM", "SUMMARY:Alarm", "END:VALARM", "END:VEVENT",
            "BEGIN:VTODO", "UID:2", "SUMMARY;LANGUAGE=en:A long ti", " tle", "PRIORITY:1",
            "DTSTART:20261201T000000Z", "DUE;TZID=\"Europe/Kyiv\":20261226T090000", "END:VTODO",
            "BEGIN:VTODO", "UID:3", "SUMMARY:Done", "STATUS:COMPLETED", "END:VTODO",
            "BEGIN:VEVENT", "UID:4", "SUMMARY:Daily", "DTSTART:20200101T090000Z", "RRULE:FREQ=DAILY", "END:VEVENT",
            "END:VCALENDAR",
        ].joined(separator: "\r\n")
        let now = ISO8601DateFormatter().date(from: "2026-12-25T10:00:00Z")!
        let tasks = ICalTasks.parse(feed, now: now, calendar: calendar)

        XCTAssertEqual(tasks.map(\.title), ["A long title", "Buy milk, bread", "Daily", "Done"])
        XCTAssertEqual(tasks[0].priority, 5)
        XCTAssertEqual(tasks[0].dueDate, ISO8601DateFormatter().date(from: "2026-12-26T07:00:00Z"))
        XCTAssertEqual(tasks[1].dueDate, ISO8601DateFormatter().date(from: "2026-12-26T22:00:00Z"))
        XCTAssertNil(tasks[2].dueDate)
        XCTAssertTrue(tasks[3].isCompleted)
    }

    func testCalendarLink() {
        XCTAssertEqual(TickTickStore.address(" webcal://ticktick.com/a.ics ")?.absoluteString, "https://ticktick.com/a.ics")
        XCTAssertNil(TickTickStore.address("file:///etc/passwd"))
        XCTAssertNil(TickTickStore.address("hello"))
    }

    // MARK: Weather

    func testForecastKeepsTheHoursAhead() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = """
        {"current_weather":{"temperature":3.4,"weathercode":71},
         "hourly":{"time":[1799990000,1799998000,1800001600,1800005200],
                   "temperature_2m":[1,2,null,4],"weathercode":[0,1,2,3]}}
        """
        let weather = try WeatherStore.forecast(from: Data(json.utf8), city: nil, now: now)
        XCTAssertEqual(weather.hourly.map(\.temperature), [2, 4])
        let place = WeatherStore.Place(latitude: 50.4, longitude: 30.5, city: nil)
        XCTAssertTrue(try XCTUnwrap(WeatherStore.forecastURL(for: place, fahrenheit: true)).absoluteString.contains("temperature_unit=fahrenheit"))
    }

    // MARK: Monitor, shelf, clipboard, clock

    func testNetworkCountersWrap() {
        let moved = SystemMonitorStore.moved(
            from: ["en0": .init(received: UInt32.max - 9, sent: 5)],
            to: ["en0": .init(received: 10, sent: 25), "en5": .init(received: 900, sent: 900)]
        )
        XCTAssertEqual(moved.received, 20)
        XCTAssertEqual(moved.sent, 20)
    }

    func testFilesOnUnpluggedDisksAreRemembered() {
        XCTAssertTrue(ShelfStore.isOnMissingDisk("/Volumes/Backup/a.png", exists: { _ in false }))
        XCTAssertFalse(ShelfStore.isOnMissingDisk("/Volumes/Backup/a.png", exists: { $0 == "/Volumes/Backup" }))
        XCTAssertFalse(ShelfStore.isOnMissingDisk("/Users/me/a.png", exists: { _ in false }))
    }

    func testPasswordManagersStayOutOfHistory() {
        XCTAssertTrue(ClipboardStore.privateTypes.contains(.init("org.nspasteboard.TransientType")))
        XCTAssertTrue(ClipboardStore.privateTypes.contains(.init("org.nspasteboard.ConcealedType")))
    }

    func testTwelveHourClock() {
        XCTAssertEqual([0, 9, 12, 15].map { CubeClock.shown($0, twelveHour: true) }, [12, 9, 12, 3])
        XCTAssertEqual(CubeClock.shown(15, twelveHour: false), 15)
    }

    func testTeleprompterDropsItsOldPlaceholder() {
        let defaults = defaults()
        defaults.set("Paste your script here...", forKey: "teleprompterText")
        XCTAssertEqual(TeleprompterStore(defaults: defaults).text, "")
    }
}

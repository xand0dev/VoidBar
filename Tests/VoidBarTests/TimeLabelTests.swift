import XCTest
@testable import VoidBar

final class TimeLabelTests: XCTestCase {
    func testLongTracksShowHours() {
        XCTAssertEqual(formatTime(42), "0:42")
        XCTAssertEqual(formatTime(3599), "59:59")
        XCTAssertEqual(formatTime(3600), "1:00:00")
        XCTAssertEqual(formatTime(4500), "1:15:00")
        XCTAssertEqual(formatTime(.infinity), "--:--")
    }

    @MainActor
    func testDaysAheadCountsMidnights() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Kyiv"))
        func date(_ day: Int, _ hour: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)))
        }
        let now = try date(12, 10)
        XCTAssertEqual(CalendarPane.daysAhead(from: now, to: try date(13, 23), calendar: calendar), 1)
        XCTAssertEqual(CalendarPane.daysAhead(from: now, to: try date(14, 9), calendar: calendar), 2)
        XCTAssertEqual(CalendarPane.daysAhead(from: now, to: try date(15, 10), calendar: calendar), 3)
    }

    @MainActor
    func testSpeedNeverReadsAThousandKilobytes() {
        XCTAssertEqual(MonitorPane.formatSpeed(999.4 * 1024), localized("%.0f KB/s", 999.0))
        XCTAssertEqual(MonitorPane.formatSpeed(999.6 * 1024), localized("%.1f MB/s", 1.0))
    }
}

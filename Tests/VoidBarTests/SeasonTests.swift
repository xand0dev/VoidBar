import XCTest
import SwiftUI
@testable import VoidBar

@MainActor
final class SeasonTests: XCTestCase {
    private let calendar = Season.calendar(TimeZone(identifier: "Europe/Kyiv")!)

    private func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 12, _ mi: Int = 0, _ s: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s))!
    }

    func testIsOnFromMidDecemberToMidJanuary() {
        XCTAssertFalse(Season.isOn(date(2026, 12, 14, 23, 59, 59), calendar: calendar))
        XCTAssertTrue(Season.isOn(date(2026, 12, 15, 0), calendar: calendar))
        XCTAssertTrue(Season.isOn(date(2027, 1, 14, 23, 59, 59), calendar: calendar))
        XCTAssertFalse(Season.isOn(date(2027, 1, 15, 0), calendar: calendar))
        XCTAssertFalse(Season.isOn(date(2027, 7, 1), calendar: calendar))
    }

    func testClockCountsTheLastHourAndGreetsForFiveMinutes() {
        XCTAssertEqual(Season.clock(date(2026, 12, 31, 22, 59, 59), calendar: calendar), .time)
        XCTAssertEqual(Season.clock(date(2026, 12, 31, 23), calendar: calendar), .countdown(seconds: 3600, year: 2027))
        XCTAssertEqual(Season.clock(date(2026, 12, 31, 23, 59, 59), calendar: calendar), .countdown(seconds: 1, year: 2027))
        XCTAssertEqual(Season.clock(date(2027, 1, 1, 0), calendar: calendar), .arrived(year: 2027))
        XCTAssertEqual(Season.clock(date(2027, 1, 1, 0, 5), calendar: calendar), .time)
        XCTAssertEqual(Season.clock(date(2026, 12, 30, 23, 30), calendar: calendar), .time)
    }

    func testClockText() {
        XCTAssertEqual(CubeClock.text(.countdown(seconds: 3600, year: 2027), hour: 23, minute: 0), "60:00")
        XCTAssertEqual(CubeClock.text(.countdown(seconds: 9, year: 2027), hour: 23, minute: 59), "00:09")
        XCTAssertEqual(CubeClock.text(.arrived(year: 2027), hour: 0, minute: 0), "2027")
        XCTAssertEqual(CubeClock.text(.time, hour: 9, minute: 5), "09:05")
    }

    func testDaysLeft() {
        let left = Season.daysLeft(date(2026, 12, 22, 23), calendar: calendar)
        XCTAssertEqual(left?.days, 10)
        XCTAssertEqual(left?.year, 2027)
        XCTAssertNil(Season.daysLeft(date(2026, 12, 31), calendar: calendar), "the last day belongs to the clock")
        XCTAssertNil(Season.daysLeft(date(2027, 1, 2), calendar: calendar))
        XCTAssertNil(Season.daysLeft(date(2026, 12, 1), calendar: calendar))
    }

    func testLightsAreEvenlySpaced() {
        var path = Path()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: 25, y: 0))
        path.addLine(to: CGPoint(x: 25, y: 25))
        XCTAssertEqual(CubeLights<Rectangle>.points(on: path, spacing: 10),
                       [CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 0), CGPoint(x: 25, y: 5), CGPoint(x: 25, y: 15), CGPoint(x: 25, y: 25)])
    }

    func testTheSwitchIsKept() {
        let suite = "dev.xand0.VoidBar.tests.season.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let look = Appearance(defaults: defaults)
        XCTAssertTrue(look.newYear)
        look.newYear = false
        XCTAssertFalse(Appearance(defaults: defaults).newYear)
        XCTAssertFalse(look.isFestive)
        Theme.palette = .standard
    }
}

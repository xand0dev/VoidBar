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
}

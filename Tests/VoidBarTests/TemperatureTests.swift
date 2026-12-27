import XCTest
@testable import VoidBar

final class TemperatureTests: XCTestCase {
    func testLightFrostIsNotMinusZero() {
        XCTAssertEqual(degrees(-0.3), "0°")
        XCTAssertEqual(degrees(-0.5), "0°")
        XCTAssertEqual(degrees(-0.6), "-1°")
        XCTAssertEqual(degrees(21.4), "21°")
    }
}

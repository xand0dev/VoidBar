import XCTest
@testable import VoidBar

@MainActor
final class TabBarTests: XCTestCase {
    func testBarGroupsKeepUserOrderInsideGroupsAndDropEmptyOnes() {
        let suite = "voidbar.tests.tabbar.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let manager = TabManager(defaults: defaults)
        let enabled: [NotchViewModel.Tab] = [.notes, .home, .agents, .clipboard, .calendar, .media]
        manager.configs = enabled.map { .init(id: $0, isEnabled: true) }
            + NotchViewModel.Tab.allCases.filter { !enabled.contains($0) }.map { .init(id: $0, isEnabled: false) }

        XCTAssertEqual(manager.barGroups, [
            [.home, .media],
            [.agents, .calendar],
            [.notes, .clipboard],
        ])
    }
}

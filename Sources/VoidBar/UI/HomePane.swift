import SwiftUI

/// Everything at a glance, built from the tabs you actually use.
///
/// In the idiom of Nothing OS: a black panel of LEDs. A dot-matrix clock,
/// the record as a monochrome disc ringed with dots, the plan limits as rows
/// of lit dots, and the running agents as white pills along the bottom.
///
/// A widget appears only while its tab is switched on, it is switched on in
/// Preferences, and it has something to show — so the Overview of someone who
/// never opens Weather simply has no weather in it. The player takes a large
/// card while something plays; everything else fills a grid in the order set
/// in Preferences. Nothing here makes a request of its own.
struct HomePane: View {
    @ObservedObject var vm: NotchViewModel
    // Observed directly: the view model does not forward these stores, and a
    // widget must be able to appear the moment they change.
    @ObservedObject var tabs: TabManager
    @ObservedObject var usage: AgentUsageStore
    @ObservedObject var notes: NoteStore
    @ObservedObject var snippets: SnippetStore
    @ObservedObject private var appearance = Appearance.shared

    private var plan: OverviewLayout.Plan {
        OverviewLayout.plan(order: tabs.widgets, activeTabs: tabs.activeTabs, hasContent: hasContent)
    }

    var body: some View {
        let plan = plan
        let shown = Set([plan.hero].compactMap { $0 } + plan.tiles)
        // Nothing OS: a panel of LEDs. The record, the dot-matrix clock and
        // the limits as rows of dots; the agents as white pills below.
        let playing = shown.contains(.nowPlaying) && vm.media.track != nil
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 16) {
                if playing {
                    CubeRecord(media: vm.media, open: { vm.select(.media) })
                        .reveal(delay: 0.04)
                }
                CubeClock(large: !playing, festive: appearance.isFestive)
                    .frame(maxWidth: .infinity)
                    .reveal(delay: 0.08)
                if shown.contains(.limits) {
                    CubeLimits(usage: usage, open: { vm.select(.usage) })
                        .reveal(delay: 0.12)
                }
            }
            .frame(maxHeight: .infinity)

            CubeActivities(
                agents: vm.agents,
                chips: Array(([newYearChip].compactMap { $0 }
                    + plan.tiles.filter { $0 != .limits && $0 != .nowPlaying }.compactMap(chip)).prefix(3)),
                openAgents: { vm.select(.agents) }
            )
            .reveal(delay: 0.16)
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: plan)
        // Limits come from files the agents write (and, quietly, from the
        // account); a slow re-read keeps the gauges current.
        .task {
            while !Task.isCancelled {
                await usage.refresh()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    /// The days left until the new year, while the New Year look is on.
    private var newYearChip: DeckChip.Model? {
        guard appearance.isFestive, let left = Season.daysLeft(Season.now()) else { return nil }
        return DeckChip.Model(id: "newYear", symbol: "snowflake", text: localized("%1$@ in %2$d d", String(left.year), left.days)) {
            if tabs.activeTabs.contains(.calendar) { vm.select(.calendar) }
        }
    }

    /// One line for a widget on the horizon, or nil when it has nothing.
    private func chip(_ widget: OverviewWidget) -> DeckChip.Model? {
        let open = { vm.select(widget.tab) }
        func make(_ text: String?) -> DeckChip.Model? {
            guard let text, !text.isEmpty else { return nil }
            return DeckChip.Model(id: widget.id, symbol: widget.symbol, text: text, open: open)
        }
        switch widget {
        case .clipboard: return make(vm.clipboard.items.first?.preview.replacingOccurrences(of: "\n", with: " "))
        case .focus: return vm.timer.state == .idle ? nil : make(vm.timer.formattedTime)
        case .notes:
            let latest = notes.notes
                .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .max { $0.edited < $1.edited }
            return make(latest?.text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .newlines).first)
        case .tasks: return make(vm.tickTick.tasks.first { !$0.isCompleted }?.title)
        case .calendar: return make(vm.calendar.next?.title)
        case .weather: return make(vm.weather.weather.map { String(format: "%.0f°", $0.temperature) })
        case .shelf: return vm.shelf.items.isEmpty ? nil : make("\(vm.shelf.items.count)")
        case .snippets, .monitor, .limits, .nowPlaying: return nil
        }
    }

    // MARK: - Content rules

    private func hasContent(_ widget: OverviewWidget) -> Bool {
        switch widget {
        case .nowPlaying: return vm.media.track != nil
        case .limits: return usage.claude != nil || usage.codex != nil
        case .clipboard: return !vm.clipboard.items.isEmpty
        case .focus: return true
        case .notes: return notes.notes.contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        case .snippets: return !snippets.items.isEmpty
        case .shelf: return !vm.shelf.items.isEmpty
        case .tasks: return vm.tickTick.tasks.contains { !$0.isCompleted }
        case .calendar: return vm.calendar.access == .granted
        case .weather: return vm.weather.weather != nil
        case .monitor: return true
        }
    }

}


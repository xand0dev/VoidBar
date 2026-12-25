import SwiftUI

/// Plan limits of Claude Code and Codex, side by side: how much of the
/// five-hour and weekly windows is gone, and when each starts over.
struct UsagePane: View {
    @ObservedObject var usage: AgentUsageStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The power bay: every subscription is a robot standing by its own
        // battery. The battery is what is left of the five-hour window; the
        // robot's mood says the same at a glance.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animates)) { context in
            let t = animates ? context.date.timeIntervalSinceReferenceDate : 0
            HStack(spacing: 0) {
                ForEach(Array(bays.enumerated()), id: \.element.id) { index, bay in
                    if index > 0 {
                        Rectangle().fill(Theme.hairline).frame(width: 1).padding(.vertical, 14)
                    }
                    PowerBay(bay: bay, loaded: usage.loaded, now: usage.checkedAt,
                             refreshing: bay.source == .codex ? false : usage.claudeRefreshing,
                             t: t, seed: Double(index) * 1.3)
                }
            }
        }
        .padding(.top, 2)
        // Re-read while the tab is on screen. The files only change when one of
        // the tools answers, so a relaxed pace is enough, and nothing runs once
        // the pane is gone.
        .task {
            while !Task.isCancelled {
                await usage.refresh()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    private var animates: Bool { Theme.palette.animations && !reduceMotion }

    private var bays: [PowerBay.Model] {
        var list: [PowerBay.Model] = []
        let claudeRefresh: () -> Void = { Task { await usage.refreshClaudeFromAccount() } }
        if usage.claudeAccounts.isEmpty {
            list.append(.init(id: "claude", name: "Claude", source: .claudeCLI, usage: usage.claude,
                              empty: .claudeSetup, error: usage.claudeError, note: nil,
                              refreshHelp: localized("Refresh from your Claude account"), refresh: claudeRefresh))
        } else {
            for (index, state) in ClaudeAccountState.distinct(usage.claudeAccounts).enumerated() {
                list.append(.init(
                    id: state.id, name: state.name,
                    // Same order and colours as the rings on the Overview.
                    source: index == 0 ? .claudeCLI : .claudeApp,
                    usage: state.usage, empty: .claudeSetup, error: state.error, note: nil,
                    refreshHelp: localized("Refresh from your Claude account"), refresh: claudeRefresh
                ))
            }
        }
        list.append(.init(id: "codex", name: "Codex", source: .codex, usage: usage.codex,
                          empty: .codexMissing, error: nil, note: nil,
                          refreshHelp: localized("Read Codex's logs again"),
                          refresh: { Task { await usage.refresh() } }))
        return list
    }
}

/// One subscription: its robot, its battery, and the numbers beside them.
private struct PowerBay: View {
    enum Empty { case claudeSetup, codexMissing }

    struct Model: Identifiable {
        let id: String
        let name: String
        let source: AgentSource
        let usage: AgentUsage?
        let empty: Empty
        let error: String?
        /// A remark that outranks the numbers, e.g. a duplicate sign-in.
        let note: String?
        let refreshHelp: String
        let refresh: () -> Void
    }

    let bay: Model
    let loaded: Bool
    let now: Date
    let refreshing: Bool
    let t: Double
    let seed: Double

    @State private var copied = false
    @State private var hovered = false
    @State private var pokedAt: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            Spacer(minLength: 0)
            if let usage = bay.usage, let session = usage.session?.current(at: now) {
                let left = max(0, 100 - session.usedPercent)
                HStack(alignment: .bottom, spacing: 10) {
                    AgentFigure(source: bay.source, state: Self.mood(left: left), t: t, scale: 0.82,
                                seed: seed, hovered: hovered, pokedAt: pokedAt)
                        .onHover { hovered = $0 }
                        .onTapGesture { if t > 0 { pokedAt = t } }
                    Battery(fraction: left / 100, tint: Self.tint(left: left), t: t)
                        .frame(width: 24, height: 86)
                        .padding(.bottom, 4)
                    readout(left: left, usage: usage)
                }
            } else if loaded {
                emptyState
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Parts

    private var header: some View {
        HStack(spacing: 6) {
            AgentEmblem(source: bay.source)
                .frame(width: 14, height: 14)
            Text(verbatim: bay.name)
                .font(Theme.display(13, weight: .bold))
                .foregroundStyle(Theme.primary)
                .lineLimit(1)
                .fixedSize()
            if let plan = bay.usage?.plan {
                Text(plan.capitalized)
                    .font(Theme.caption)
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
                    .fixedSize()
            }
            Spacer(minLength: 4)
            Button(action: bay.refresh) {
                Image(systemName: "arrow.clockwise")
                    .rotationEffect(.degrees(refreshing ? 360 : 0))
                    .animation(
                        refreshing ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default,
                        value: refreshing
                    )
            }
            .buttonStyle(NotchButtonStyle(size: 20))
            .disabled(refreshing)
            .help(bay.refreshHelp)
        }
    }

    private func readout(left: Double, usage: AgentUsage) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(localized("5 hours, left"))
                .font(Theme.footnote)
                .foregroundStyle(Theme.tertiary)
            Text("\(Int(left.rounded()))%")
                .font(Theme.numeral(26, weight: .semibold))
                .foregroundStyle(Self.tint(left: left))
                .contentTransition(.numericText())
                .lineLimit(1)
                .fixedSize()
            Text(usage.session.map { UsageFormat.resetShort($0, now: now) } ?? "")
                .font(Theme.footnote)
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .help(usage.session.map { UsageFormat.reset($0, now: now) } ?? "")
            if let weekly = usage.weekly?.current(at: now) {
                // What is left, like the number above it.
                let weekLeft = max(0, 100 - weekly.usedPercent)
                HStack(spacing: 5) {
                    Text(localized("Week"))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                        .fixedSize()
                    Capsule().fill(Color.white.opacity(0.08))
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in
                                Capsule().fill(Theme.secondary)
                                    .frame(width: geo.size.width * min(1, weekLeft / 100))
                            }
                        }
                        .frame(height: 3)
                    Text("\(Int(weekLeft.rounded()))%")
                        .font(Theme.numeral(10, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize()
                }
                .font(Theme.footnote)
                .padding(.top, 5)
                .help(UsageFormat.reset(weekly, now: now))
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        if let note = bay.note {
            Label(note, systemImage: "person.2")
                .font(Theme.footnote)
                .foregroundStyle(Theme.warning)
                .lineLimit(1)
        } else if let error = bay.error {
            Label(error, systemImage: "exclamationmark.triangle")
                .font(Theme.footnote)
                .foregroundStyle(Theme.warning)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        } else if let usage = bay.usage {
            Text(UsageFormat.updated(usage.recordedAt, now: now))
                .font(Theme.footnote)
                .foregroundStyle(Theme.tertiary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        switch bay.empty {
        case .claudeSetup:
            VStack(alignment: .leading, spacing: 7) {
                Text(localized("Press ↻ to read Pro and Max limits from your Claude account, or add VoidBar as the Claude Code status line."))
                    .font(Theme.caption)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    AgentUsageStore.copyClaudeSetup()
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copied = false }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? localized("Copied") : localized("Copy setup"))
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(copied ? Theme.surfaceHover : Color.white.opacity(0.9)))
                    .foregroundStyle(copied ? Theme.positive : Color.black)
                }
                .buttonStyle(.plain)
            }
            .animation(Theme.contentAnimation, value: copied)
        case .codexMissing:
            Text(localized("No Codex session yet. Limits appear after the first response."))
                .font(Theme.caption)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Rules

    /// Plenty left: content. Getting low: thinking it over. Nearly out:
    /// alarmed. Empty: asleep until the window starts over.
    static func mood(left: Double) -> AgentState {
        switch left {
        case ..<1: return .idle
        case ..<15: return .waiting
        case ..<40: return .thinking
        default: return .done
        }
    }

    static func tint(left: Double) -> Color {
        switch left {
        case ..<15: return Theme.critical
        case ..<40: return Theme.warning
        default: return Theme.positive
        }
    }
}

/// A battery standing on end: eight cells lit from the bottom. The top lit
/// cell breathes while there is charge, like a charging indicator.
private struct Battery: View {
    let fraction: Double
    let tint: Color
    let t: Double

    private let cells = 8

    var body: some View {
        let lit = Int((fraction * Double(cells)).rounded(.up))
        VStack(spacing: 3) {
            Capsule().fill(Color.white.opacity(0.25)).frame(width: 10, height: 3)
            VStack(spacing: 2.5) {
                ForEach((0..<cells).reversed(), id: \.self) { cell in
                    let on = cell < lit
                    let top = cell == lit - 1
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(on ? tint : Color.white.opacity(0.05))
                        .opacity(on && top && t > 0 ? 0.55 + 0.45 * (0.5 + 0.5 * sin(t * 3)) : 1)
                        .shadow(color: on ? tint.opacity(0.7) : .clear, radius: on ? 3 : 0)
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            )
        }
        .accessibilityElement()
        .accessibilityLabel(localized("%d%% left", Int((fraction * 100).rounded())))
    }
}

/// Wording and colour for the usage pane, kept out of the views so it can be
/// tested and so both cards say things the same way.
enum UsageFormat {
    /// White until the window gets tight; the bar is the one thing in the
    /// panel that should draw the eye when a limit is close.
    static func tint(for percent: Double) -> Color {
        Theme.load(percent / 100)
    }

    static func reset(_ window: UsageWindow, now: Date) -> String {
        if window.hasReset(at: now) { return localized("Window has reset") }
        guard let resetsAt = window.resetsAt else { return "" }
        let remaining = resetsAt.timeIntervalSince(now)
        if remaining < 24 * 3600 {
            return localized("Resets in %@", duration(remaining))
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        formatter.setLocalizedDateFormatFromTemplate("EEE HH:mm")
        return localized("Resets %@", formatter.string(from: resetsAt))
    }

    /// "Resets in 2h 14m", for the narrow column beside the battery.
    static func resetShort(_ window: UsageWindow, now: Date) -> String {
        guard !window.hasReset(at: now), let resetsAt = window.resetsAt,
              resetsAt.timeIntervalSince(now) < 24 * 3600 else { return reset(window, now: now) }
        return localized("Resets in %@", duration(resetsAt.timeIntervalSince(now), style: .abbreviated))
    }

    static func updated(_ date: Date, now: Date = Date()) -> String {
        let elapsed = now.timeIntervalSince(date)
        if elapsed < 60 { return localized("just now") }
        return localized("%@ ago", duration(elapsed))
    }

    /// "2 h 5 min", "12 min", "3 d 4 h" — two units at most.
    static func duration(
        _ seconds: TimeInterval, style: DateComponentsFormatter.UnitsStyle = .short
    ) -> String {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: appLanguage)
        formatter.calendar = calendar
        formatter.unitsStyle = style
        formatter.maximumUnitCount = 2
        formatter.allowedUnits = seconds >= 24 * 3600 ? [.day, .hour] : [.hour, .minute]
        return formatter.string(from: max(60, seconds)) ?? ""
    }
}

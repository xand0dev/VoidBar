import SwiftUI

/// Every running coding agent as a figure on a stage: one pixel hacker per
/// session, in its tool's colours, acting out what it does, with its
/// subagents as small helpers at its feet. Names, task and timer sit under
/// each figure; clicking one opens its journey.
struct AgentsPane: View {
    @ObservedObject var agents: AgentActivityStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pointer: CGPoint?

    var body: some View {
        // One clock for the whole stage: figures and timers both read it.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animates)) { context in
            let now = context.date
            let t = animates ? now.timeIntervalSinceReferenceDate : 0
            Group {
                if let focused = agents.sessions.first(where: { $0.id == agents.focusedID }) {
                    AgentJourneyView(session: focused, now: now, t: t) {
                        withAnimation(.snappy) { agents.focusedID = nil }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else if agents.sessions.isEmpty {
                    empty(t: t)
                } else {
                    stage(now: now, t: t)
                        .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var animates: Bool { Theme.palette.animations && !reduceMotion }

    /// Sessions in subscription order — Claude in the terminal, Claude in the
    /// app, Codex — and by urgency inside each.
    private var ordered: [AgentSession] {
        AgentSource.allCases.flatMap { source in agents.sessions.filter { $0.source == source } }
    }

    private func stage(now: Date, t: Double) -> some View {
        let sessions = ordered
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 6) {
                ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                    if index > 0, sessions[index - 1].source != session.source {
                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(width: 1, height: 120)
                            .padding(.horizontal, 4)
                            .padding(.top, 20)
                    }
                    AgentStation(session: session, now: now, t: t, seed: Double(index) * 1.37, pointer: pointer) {
                        withAnimation(.snappy) { agents.focusedID = session.id }
                    }
                }
            }
            .padding(.horizontal, 4)
            .frame(minWidth: 640, alignment: sessions.count < 4 ? .center : .leading)
        }
        .coordinateSpace(.named(AgentStation.space))
        // Where the pointer is on the stage, so every figure can look at it.
        .onContinuousHover(coordinateSpace: .named(AgentStation.space)) { phase in
            switch phase {
            case .active(let point): pointer = point
            case .ended: pointer = nil
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func empty(t: Double) -> some View {
        HStack(spacing: 18) {
            AgentFigure(source: .claudeCLI, state: .idle, t: t)
            VStack(alignment: .leading, spacing: 5) {
                Text(agents.hooksInstalled
                     ? localized("No agents running")
                     : localized("Agent hooks are not set up"))
                    .font(Theme.display(13))
                    .foregroundStyle(Theme.primary)
                Text(agents.hooksInstalled
                     ? localized("Claude Code and Codex sessions show up here as soon as they start working.")
                     : localized("Register ~/.claude/hooks/agent-events.py in Claude Code and Codex to see their sessions live."))
                    .font(Theme.caption)
                    .foregroundStyle(Theme.tertiary)
                    .frame(maxWidth: 300, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// One session: its figure, its helpers, and three lines about it.
private struct AgentStation: View {
    static let space = "agents.stage"

    let session: AgentSession
    let now: Date
    let t: Double
    let seed: Double
    /// The pointer on the stage, nil when it is elsewhere.
    let pointer: CGPoint?
    /// Opens this session's journey.
    let open: () -> Void

    /// Where this figure's head is on the stage.
    @State private var head: CGPoint = .zero
    @State private var hovered = false
    @State private var pokedAt: Double?

    /// The pointer's direction from the head, each axis -1…1.
    private var gaze: CGPoint? {
        guard let pointer else { return nil }
        let dx = (pointer.x - head.x) / 120
        let dy = (pointer.y - head.y) / 60
        return CGPoint(x: max(-1, min(1, dx)), y: max(-1, min(1, dy)))
    }

    var body: some View {
        let state = session.state(at: now)
        let helpers = session.visibleSubagents
        VStack(spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                AgentFigure(source: session.source, state: state, t: t, seed: seed,
                            gaze: gaze, hovered: hovered, pokedAt: pokedAt)
                    .frame(maxWidth: .infinity)
                    .background(
                        GeometryReader { geo in
                            let frame = geo.frame(in: .named(Self.space))
                            Color.clear
                                .onAppear { head = CGPoint(x: frame.midX, y: frame.minY + 30) }
                                .onChange(of: frame) { _, f in head = CGPoint(x: f.midX, y: f.minY + 30) }
                        }
                    )
                    .onHover { hovered = $0 }
                    // A click makes it hop and spin, then opens its journey.
                    .onTapGesture {
                        if t > 0 {
                            pokedAt = t
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: open)
                        } else {
                            open()
                        }
                    }
                    .help(localized("Click to see its journey"))
                if !helpers.isEmpty {
                    HStack(spacing: -8) {
                        ForEach(Array(helpers.prefix(3).enumerated()), id: \.element.id) { index, agent in
                            AgentFigure(
                                source: session.source,
                                state: agent.isRunning ? .working : .done,
                                t: t, scale: 0.48, seed: seed + Double(index) * 0.9
                            )
                            .help(agent.kind.map { "\($0): \(agent.task ?? "")" } ?? (agent.task ?? ""))
                        }
                        if helpers.count > 3 {
                            Text("+\(helpers.count - 3)")
                                .font(Theme.numeral(10))
                                .foregroundStyle(Theme.secondary)
                                .padding(.leading, 10)
                        }
                    }
                    .offset(x: 6, y: 2)
                }
            }
            .frame(height: 88)

            VStack(spacing: 2) {
                Text(session.project ?? localized("Unknown project"))
                    .font(Theme.display(12))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(AgentFormat.label(state))
                        .foregroundStyle(AgentFormat.tint(state))
                    Text(AgentFormat.elapsed(session, state: state, now: now))
                        .foregroundStyle(Theme.tertiary)
                        .monospacedDigit()
                }
                .font(Theme.captionEmphasis)
                .lineLimit(1)
                Text(detail(state))
                    .font(Theme.footnote)
                    .foregroundStyle(state == .waiting ? Theme.warning : Theme.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(height: 26, alignment: .top)
            }
            .frame(width: 140)
        }
        .frame(width: 150)
        .help(session.lastTool?.label ?? session.task ?? "")
    }

    /// The waiting reason when it needs you, else what it was asked to do.
    private func detail(_ state: AgentState) -> String {
        if state == .waiting { return session.waitingReason ?? localized("Needs your input") }
        if let error = session.error { return error }
        if state == .working, let tool = session.lastTool, tool.running { return tool.label }
        return session.task ?? session.source.title
    }
}

/// Wording and colour for agent states, shared by the pane and the island.
enum AgentFormat {
    static func label(_ state: AgentState) -> String {
        switch state {
        case .working: return localized("Working")
        case .thinking: return localized("Thinking")
        case .waiting: return localized("Needs you")
        case .done: return localized("Done")
        case .idle: return localized("Idle")
        }
    }

    static func tint(_ state: AgentState) -> Color {
        switch state {
        case .working: return Theme.active
        case .thinking: return Theme.pending
        case .waiting: return Theme.warning
        case .done: return Theme.positive
        case .idle: return Theme.tertiary
        }
    }

    /// How long the current turn has run, or how long ago it finished.
    static func elapsed(_ session: AgentSession, state: AgentState, now: Date) -> String {
        switch state {
        case .working, .thinking, .waiting:
            let start = session.turnStartedAt ?? session.startedAt
            return clock(now.timeIntervalSince(start))
        case .done, .idle:
            return UsageFormat.updated(session.turnEndedAt ?? session.lastEventAt, now: now)
        }
    }

    /// "0:42", "12:05", "1:02:10".
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }
}

/// Header counter for the tab: how many work, and how many wait.
struct AgentsCounter: View {
    @ObservedObject var agents: AgentActivityStore

    var body: some View {
        HStack(spacing: 8) {
            if agents.summary.waiting > 0 {
                Label("\(agents.summary.waiting)", systemImage: "hand.raised.fill")
                    .foregroundStyle(Theme.warning)
            }
            if agents.summary.active > 0 {
                Label("\(agents.summary.active)", systemImage: "bolt.fill")
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .font(.system(size: 10, weight: .medium).monospacedDigit())
        .labelStyle(CompactLabelStyle())
    }
}

private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 9, weight: .bold))
            configuration.title
        }
    }
}

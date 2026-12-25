import SwiftUI

/// Every running coding agent as a figure on a stage: one pixel hacker per
/// session, in its tool's colours, acting out what it does, with its
/// subagents as small helpers at its feet. Names, task and timer sit under
/// each figure; clicking one opens its journey.
struct AgentsPane: View {
    @ObservedObject var agents: AgentActivityStore
    /// Whether the panel holds the keyboard, for the message field.
    @Binding var wantsKeyboard: Bool
    @ObservedObject private var setup = AgentHookSetup.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pointer: CGPoint?

    var body: some View {
        Group {
            if let focused = agents.sessions.first(where: { $0.id == agents.focusedID }) {
                VStack(spacing: 6) {
                    clocked { now, t in
                        AgentJourneyView(session: focused, now: now, t: t) {
                            wantsKeyboard = false
                            withAnimation(.snappy) { agents.focusedID = nil }
                        }
                    }
                    // Outside the clock: a field is not to be rebuilt with
                    // every frame.
                    if focused.t3 != nil {
                        T3ThreadBar(session: focused, t3: agents.t3, wantsKeyboard: $wantsKeyboard)
                            .id(focused.id)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else if let ask = agents.asks.first {
                request(ask)
                    .transition(.opacity)
            } else {
                clocked { now, t in
                    if agents.sessions.isEmpty {
                        empty(t: t)
                    } else {
                        stage(now: now, t: t)
                            .transition(.opacity)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            setup.run(.status)
            agents.t3.refresh()
        }
    }

    /// One clock for figures and timers: both read it.
    private func clocked<Content: View>(@ViewBuilder _ content: @escaping (Date, Double) -> Content) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animates)) { context in
            content(context.date, animates ? context.date.timeIntervalSinceReferenceDate : 0)
        }
    }

    private var animates: Bool { Theme.palette.animations && !reduceMotion }

    /// Sessions in subscription order — Claude in the terminal, Claude in the
    /// app, Codex, T3 Code — and by urgency inside each.
    private var ordered: [AgentSession] {
        AgentSource.allCases.flatMap { source in agents.sessions.filter { $0.source == source } }
    }

    /// One agent and what it asks for; the others wait until it is settled.
    private func request(_ ask: AgentAsk) -> some View {
        let session = agents.sessions.first { $0.id == ask.agentID }
        let project = session?.project ?? ask.source.title
        return HStack(spacing: 16) {
            if let session {
                clocked { now, t in
                    AgentStation(session: session, now: now, t: t, seed: 0, pointer: nil) {
                        withAnimation(.snappy) { agents.focusedID = session.id }
                    }
                }
                .frame(width: 150)
            }
            Group {
                if let request = ask.t3, case .questions(let questions) = request.kind {
                    T3QuestionCard(ask: ask, request: request, questions: questions, project: project,
                                   others: agents.asks.count - 1, link: session?.t3, t3: agents.t3,
                                   wantsKeyboard: $wantsKeyboard)
                } else {
                    AgentAskCard(ask: ask, project: project, others: agents.asks.count - 1, link: session?.t3) { answer in
                        withAnimation(.snappy) { agents.answer(ask, answer) }
                    }
                }
            }
            .id(ask.id)
            .frame(maxWidth: 430)
        }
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
        // The badges stand a little above the figures' heads.
        .scrollClipDisabled()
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
            AgentSetupPrompt(setup: setup, t3: agents.t3, feedExists: agents.hooksInstalled)
        }
    }
}

/// What the tab says with no sessions on stage: that none are running, or a
/// button that sets the hooks up.
private struct AgentSetupPrompt: View {
    @ObservedObject var setup: AgentHookSetup
    @ObservedObject var t3: T3CodeStore
    let feedExists: Bool

    /// Before the first check, the feed is the best evidence there is.
    private var ready: Bool { setup.targets.isEmpty ? feedExists : setup.registered }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(ready ? localized("No agents running") : localized("See your agents here"))
                .font(Theme.display(13))
                .foregroundStyle(Theme.primary)
            Text(message)
                .font(Theme.caption)
                .foregroundStyle(setup.failed ? Theme.warning : Theme.tertiary)
                .frame(maxWidth: 320, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if !ready, let button {
                Button(action: button.action) {
                    Text(button.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.92)))
                }
                .buttonStyle(.plain)
                .disabled(setup.busy)
                .opacity(setup.busy ? 0.5 : 1)
                .padding(.top, 5)
            }
            if t3.isInstalled, !t3.isConnected {
                Button { t3.connect() } label: {
                    Text(localized("Connect T3 Code"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .disabled(t3.busy)
                .opacity(t3.busy ? 0.5 : 1)
                .help(localized("Shows its threads here and lets you answer them"))
                .padding(.top, 5)
                if let problem = t3.problem {
                    Text(T3Format.problem(problem)).font(Theme.footnote).foregroundStyle(Theme.warning)
                }
            }
        }
    }

    private var message: String {
        if ready {
            return setup.hasCodexHook
                ? localized("Start a new session and it shows up here.") + "\n" + localized("In Codex, type /hooks once and trust VoidBar's hook.")
                : localized("Claude Code and Codex sessions show up here as soon as they start working.")
        }
        if setup.needsTools { return AgentHookSetup.toolsMessage }
        if setup.failed { return AgentHookSetup.failedMessage }
        if setup.targets.contains(where: \.isBroken) {
            return localized("A settings file could not be changed. Preferences shows which one.")
        }
        if !AgentHookSetup.toolsFound() {
            return localized("Install Claude Code or Codex first, then come back to this tab.")
        }
        return localized("VoidBar adds a small hook to the settings of Claude Code and Codex. Your other hooks stay, and a backup is kept.")
    }

    private var button: (title: String, action: () -> Void)? {
        if setup.needsTools { return (localized("Install Apple's tools"), { setup.installTools() }) }
        guard AgentHookSetup.toolsFound() else { return nil }
        return (localized("Set up"), { setup.run(.install) })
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
                AgentFigure(source: session.source, mark: session.t3?.mark, state: state, t: t, seed: seed,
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
                                source: session.source, mark: session.t3?.mark,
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

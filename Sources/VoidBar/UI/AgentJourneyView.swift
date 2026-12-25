import SwiftUI

/// What one session has been through, opened by clicking its figure: the
/// figure itself, what it has done in numbers, and the path it walked — one
/// square per step, then the latest steps in words.
struct AgentJourneyView: View {
    let session: AgentSession
    let now: Date
    let t: Double
    let close: () -> Void

    @State private var hovered: AgentJourney.Step.ID?

    private var journey: AgentJourney { session.journey }

    var body: some View {
        let state = session.state(at: now)
        HStack(alignment: .top, spacing: 16) {
            hero(state)
                .frame(width: 124)
            stats
                .frame(width: 214)
            Rectangle().fill(Theme.hairline).frame(width: 1)
            path
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Hero

    private func hero(_ state: AgentState) -> some View {
        VStack(spacing: 4) {
            AgentFigure(source: session.source, mark: session.t3?.mark, state: state, t: t, scale: 1.12)
                .padding(.leading, 22)
            Text(session.project ?? localized("Unknown project"))
                .font(Theme.display(12))
                .foregroundStyle(Theme.primary)
                .lineLimit(1)
            HStack(spacing: 4) {
                Text(AgentFormat.label(state)).foregroundStyle(AgentFormat.tint(state))
                Text(AgentFormat.elapsed(session, state: state, now: now))
                    .foregroundStyle(Theme.tertiary)
                    .monospacedDigit()
            }
            .font(Theme.micro)
            .lineLimit(1)
        }
        .overlay(alignment: .topLeading) {
            Button(action: close) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Theme.surface))
            }
            .buttonStyle(.plain)
            .help(localized("Back to all agents"))
            .accessibilityLabel(localized("Back to all agents"))
        }
    }

    // MARK: Numbers

    private var stats: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    stat("\(journey.prompts)", localized("Prompts"))
                    stat("\(journey.turnsDone)", localized("Turns done"))
                }
                GridRow {
                    stat("\(journey.toolCalls)", localized("Tool calls"))
                    stat("\(journey.filesEdited.count)", localized("Files edited"))
                }
                GridRow {
                    stat("\(journey.subagentsLaunched)", localized("Subagents"))
                    stat(Self.duration(activeSeconds), localized("Time at work"))
                }
            }
            tools
        }
    }

    /// Finished turns plus the one running now.
    private var activeSeconds: TimeInterval {
        var seconds = journey.activeSeconds
        if session.state(at: now) != .done, session.state(at: now) != .idle, let start = session.turnStartedAt {
            seconds += now.timeIntervalSince(start)
        }
        return seconds
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(Theme.numeral(17))
                .foregroundStyle(Theme.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(Theme.footnote)
                .foregroundStyle(Theme.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(width: 100, alignment: .leading)
    }

    /// The three tools it reached for most, as thin bars.
    private var tools: some View {
        let top = Array(journey.topTools.prefix(3))
        let most = max(1, top.first?.count ?? 1)
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(top, id: \.name) { tool in
                HStack(spacing: 6) {
                    Text(Self.toolName(tool.name))
                        .font(Theme.footnote)
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 58, alignment: .leading)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    GeometryReader { geo in
                        Capsule().fill(Theme.surface)
                            .overlay(alignment: .leading) {
                                Capsule().fill(AgentFigure.suit(session.source))
                                    .frame(width: max(3, geo.size.width * CGFloat(tool.count) / CGFloat(most)))
                            }
                    }
                    .frame(height: 4)
                    Text("\(tool.count)")
                        .font(Theme.footnote.monospacedDigit())
                        .foregroundStyle(Theme.tertiary)
                        .frame(width: 24, alignment: .trailing)
                }
            }
        }
    }

    // MARK: Path

    private var path: some View {
        VStack(alignment: .leading, spacing: 8) {
            trail
            if journey.steps.isEmpty {
                Text(localized("Nothing yet — steps show up as the agent works."))
                    .font(Theme.caption)
                    .foregroundStyle(Theme.tertiary)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(journey.steps.reversed().prefix(30)) { step in
                            row(step)
                        }
                    }
                }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    /// The latest steps as squares, oldest on the left: the road so far.
    /// Drawn to the width it is given, so a long session never pushes the
    /// card wider than the panel.
    private var trail: some View {
        let steps = journey.steps
        return Canvas { context, size in
            let pitch: CGFloat = 6
            let fits = max(0, Int((size.width + 2) / pitch))
            for (index, step) in steps.suffix(fits).enumerated() {
                let tall = step.kind == .prompt || step.kind == .done
                let height: CGFloat = tall ? size.height : 7
                let rect = CGRect(x: CGFloat(index) * pitch, y: size.height - height, width: 4, height: height)
                context.opacity = step.nested ? 0.5 : 1
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(Self.color(step.kind)))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 12)
        .help(localized("Each square is one step: prompts and finished turns stand taller"))
    }

    private func row(_ step: AgentJourney.Step) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: Self.symbol(step.kind))
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Self.color(step.kind))
                .frame(width: 12)
            Text(Self.toolName(step.title))
                .font(Theme.captionEmphasis)
                .foregroundStyle(step.kind == .prompt ? Theme.primary : Theme.secondary)
                .lineLimit(1)
                .layoutPriority(1)
            if let detail = step.detail {
                Text(detail)
                    .font(Theme.footnote)
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            Text(UsageFormat.updated(step.time, now: now))
                .font(Theme.footnote.monospacedDigit())
                .foregroundStyle(Theme.tertiary)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.leading, step.nested ? 12 : 0)
        .padding(.vertical, 1)
        .background(hovered == step.id ? Theme.surface : .clear, in: RoundedRectangle(cornerRadius: 4))
        .onHover { hovered = $0 ? step.id : nil }
    }

    // MARK: Format

    static func color(_ kind: AgentJourney.Step.Kind) -> Color {
        switch kind {
        case .prompt: return Theme.bone
        case .tool: return Theme.active
        case .edit: return Theme.pending
        case .subagent: return Color(red: 0.98, green: 0.55, blue: 0.8)
        case .waiting: return Theme.warning
        case .done: return Theme.positive
        case .failed: return Theme.critical
        }
    }

    static func symbol(_ kind: AgentJourney.Step.Kind) -> String {
        switch kind {
        case .prompt: return "text.bubble.fill"
        case .tool: return "terminal.fill"
        case .edit: return "pencil"
        case .subagent: return "person.2.fill"
        case .waiting: return "hand.raised.fill"
        case .done: return "checkmark"
        case .failed: return "xmark"
        }
    }

    /// "computer" for "mcp__claude-in-chrome__computer": MCP tools by their
    /// own name.
    static func toolName(_ name: String) -> String {
        guard name.hasPrefix("mcp__") else { return name }
        return name.components(separatedBy: "__").last.flatMap { $0.isEmpty ? nil : $0 } ?? name
    }

    /// "42m", "1h 05m", "12s".
    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        if total < 60 { return localized("%ds", total) }
        let hours = total / 3600, minutes = (total % 3600) / 60
        return hours > 0 ? localized("%dh %02dm", hours, minutes) : localized("%dm", minutes)
    }
}

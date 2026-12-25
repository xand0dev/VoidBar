import SwiftUI

// The Overview built from one material: cubes. The clock stands in red; the
// limits, the record and the agents stand in graphite and turn red only when
// they need you — a limit nearly spent, an agent waiting for an answer.

/// One line of the day on the Overview: a symbol and its text, opening its tab.
struct OverviewChip: Identifiable {
    let id: String
    let symbol: String
    let text: String
    let open: () -> Void
}

// MARK: - Limits

/// What is left of each plan's five hours as a row of cubes, the figure
/// beside it: the same number the Usage tab shows.
struct CubeLimits: View {
    @ObservedObject var usage: AgentUsageStore
    let open: () -> Void

    private var meters: [(name: String, percent: Double?)] {
        let now = usage.checkedAt
        var list: [(String, Double?)] = []
        let accounts = usage.claudeAccounts
        if accounts.isEmpty {
            list.append(("Claude", usage.claude?.session?.current(at: now).usedPercent))
        } else {
            for state in ClaudeAccountState.distinct(accounts).prefix(3) {
                list.append((state.name, state.usage?.session?.current(at: now).usedPercent))
            }
        }
        list.append(("Codex", usage.codex?.session?.current(at: now).usedPercent))
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(localized("5 hours, left"))
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
            }
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.35))
            ForEach(Array(meters.enumerated()), id: \.offset) { _, meter in
                row(meter.name, meter.percent)
            }
        }
        .frame(width: 186)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .help(localized("5 hours, left"))
    }

    private func row(_ name: String, _ percent: Double?) -> some View {
        let left = Int(max(0, 100 - (percent ?? 0)).rounded())
        let hot = percent != nil && left <= 20
        return HStack(spacing: 8) {
            Text(verbatim: name)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(hot ? 0.85 : 0.55))
                .lineLimit(1)
                .frame(width: 44, alignment: .leading)
            CubeBar(fraction: percent == nil ? 0 : Double(left) / 100, cells: 10, cell: 7, tone: hot ? .red : .graphite, alarm: hot)
            Spacer(minLength: 0)
            Text(percent == nil ? "—" : "\(left)%")
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(hot ? Cubes.top : .white.opacity(0.7))
                .contentTransition(.numericText())
                .fixedSize()
        }
    }
}

// MARK: - Record

/// What plays: the artwork on the face of a cube, the track counted out in
/// cubes, and three keys.
struct CubeRecord: View {
    @ObservedObject var media: MediaController
    let open: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            artwork
                .frame(width: 82, height: 82)
                .cubeBlock(.dim, depth: 9)
                .contentShape(Rectangle())
                .onTapGesture(perform: open)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(media.track?.title ?? "")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(media.track?.artist ?? "")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.4))
                }
                .lineLimit(1)
                .frame(width: 118, alignment: .leading)
                CubeBar(fraction: media.duration > 0 ? media.position / media.duration : 0, cells: 14, cell: 7.5)
                HStack(spacing: 7) {
                    key("backward.fill", media.previous)
                    key(media.isPlaying ? "pause.fill" : "play.fill", media.togglePlayPause)
                    key("forward.fill", media.next)
                }
            }
            .padding(.top, 2)
        }
    }

    private var artwork: some View {
        Group {
            if let image = media.artwork {
                Image(nsImage: image).resizable().scaledToFill()
                    .saturation(0)
                    .contrast(1.2)
                    .brightness(-0.08)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white.opacity(0.25))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .clipped()
    }

    private func key(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 30, height: 22)
                .contentTransition(.symbolEffect(.replace))
                .cubeBlock(.graphite, depth: 4)
        }
        .buttonStyle(CubeKeyStyle())
    }
}

/// A key that sinks a little when pressed.
private struct CubeKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(x: configuration.isPressed ? 1.5 : 0, y: configuration.isPressed ? 1.5 : 0)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Agents and the rest of the day

/// The running agents as graphite keys — red, and hopping, when one waits
/// for you, dim once it is done — then the day's other lines.
struct CubeActivities: View {
    @ObservedObject var agents: AgentActivityStore
    let chips: [OverviewChip]
    let openAgents: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 10) {
                let shown = Array(agents.sessions.prefix(chips.isEmpty ? 4 : 3))
                ForEach(shown) { session in
                    agent(session, now: context.date)
                }
                if agents.sessions.count > shown.count {
                    Text("+\(agents.sessions.count - shown.count)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .cubeBlock(.dim, depth: 4)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: openAgents)
                        .help(localized("Agents"))
                }
                if shown.isEmpty {
                    Text(localized("No agents running"))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.3))
                }
                Spacer(minLength: 8)
                ForEach(chips.prefix(agents.sessions.count > 2 ? 0 : (agents.sessions.count > 1 ? 1 : 2))) { chip in
                    HStack(spacing: 6) {
                        Image(systemName: chip.symbol).font(.system(size: 10, weight: .bold))
                        Text(chip.text.count > 22 ? String(chip.text.prefix(21)) + "…" : chip.text)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .cubeBlock(.dim, depth: 4)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: chip.open)
                }
            }
        }
    }

    private func agent(_ session: AgentSession, now: Date) -> some View {
        let state = session.state(at: now)
        let waiting = state == .waiting
        let quiet = state == .done || state == .idle
        let tone: CubeTone = waiting ? .red : (quiet ? .dim : .graphite)
        return HStack(spacing: 6) {
            BrandMark(source: session.source)
                .saturation(waiting ? 1 : 0)
                .opacity(quiet ? 0.4 : 0.8)
                .frame(width: 14, height: 14)
            Text(Self.short(session.project ?? session.source.title))
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(quiet ? 0.45 : 0.9))
                .lineLimit(1)
            Text(AgentFormat.elapsed(session, state: state, now: now))
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(waiting ? 0.85 : 0.45))
                .lineLimit(1)
        }
        .fixedSize()
        .padding(.horizontal, 10)
        .frame(height: 26)
        .cubeBlock(tone, depth: 5)
        .modifier(Hop(active: waiting))
        .contentShape(Rectangle())
        .onTapGesture(perform: openAgents)
        .help("\(session.project ?? "") — \(AgentFormat.label(state))")
    }

    private static func short(_ name: String) -> String {
        name.count > 14 ? String(name.prefix(13)) + "…" : name
    }
}

/// A small hop every second or so, to catch the eye from the side.
private struct Hop: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if active && !reduceMotion {
            content.phaseAnimator([0.0, -5.0, 0.0, 0.0]) { view, lift in
                view.offset(y: lift)
            } animation: { lift in
                lift < 0 ? .easeOut(duration: 0.16) : .spring(response: 0.3, dampingFraction: 0.45)
            }
        } else {
            content
        }
    }
}

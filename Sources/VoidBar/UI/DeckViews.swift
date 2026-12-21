import SwiftUI

// The pieces of the Overview "Deck". Nothing here sits on a card: each is
// drawn straight onto the black, the way an always-on display lights only
// the pixels it needs.

// MARK: - Record

/// What plays, as a record turning under a tonearm of light: the artwork cut
/// into a disc with grooves, the play position as an arc around it.
struct DeckRecord: View {
    @ObservedObject var media: MediaController
    let open: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let side: CGFloat = 104

    var body: some View {
        HStack(spacing: 14) {
            disc
                .onTapGesture { media.togglePlayPause() }
                .help(media.isPlaying ? localized("Pause") : localized("Play"))
            VStack(alignment: .leading, spacing: 4) {
                Text(media.track?.title ?? "")
                    .font(Theme.display(14, weight: .bold))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(2)
                Text(media.track?.artist ?? "")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Button { media.previous() } label: { Image(systemName: "backward.fill") }
                        .buttonStyle(NotchButtonStyle(size: 24))
                    Button { media.next() } label: { Image(systemName: "forward.fill") }
                        .buttonStyle(NotchButtonStyle(size: 24))
                    Text(formatTime(media.position))
                        .font(Theme.numeral(10, weight: .medium))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.leading, 4)
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: 140, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
        }
    }

    private var glow: Color { media.artworkPalette?.first ?? Theme.accent }

    private var disc: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !media.isPlaying || reduceMotion)) { context in
            // 33⅓ rpm would blur; a slow turn reads as "playing".
            let angle = media.isPlaying && !reduceMotion
                ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 12) / 12 * 360
                : 0
            ZStack {
                // Glow of the record's own colour, bleeding into the black.
                Circle()
                    .fill(RadialGradient(colors: [glow.opacity(0.55), .clear], center: .center, startRadius: 20, endRadius: side * 0.75))
                    .frame(width: side * 1.5, height: side * 1.5)
                    .opacity(media.isPlaying ? 1 : 0.4)
                // Progress arc.
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 2)
                    .frame(width: side, height: side)
                Circle()
                    .trim(from: 0, to: media.duration > 0 ? min(1, media.position / media.duration) : 0)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: side, height: side)
                    .shadow(color: Theme.accent, radius: 4)
                // The disc.
                ZStack {
                    Circle().fill(Color(white: 0.04))
                    if let image = media.artwork {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                            .clipShape(Circle())
                    }
                    // Grooves.
                    ForEach(0..<5, id: \.self) { ring in
                        Circle()
                            .stroke(Color.black.opacity(0.35), lineWidth: 0.6)
                            .padding(CGFloat(6 + ring * 7))
                    }
                    // A sheen that stays put while the disc turns under it.
                    Circle()
                        .fill(AngularGradient(colors: [.clear, .white.opacity(0.18), .clear, .clear, .white.opacity(0.1), .clear], center: .center))
                        .rotationEffect(.degrees(-angle))
                    // Label hole.
                    Circle().fill(Color.black).frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.75))
                }
                .frame(width: side - 12, height: side - 12)
                .clipShape(Circle())
                .rotationEffect(.degrees(angle))
                // Play state, shown only when paused so the record itself
                // says "playing".
                if !media.isPlaying {
                    Image(systemName: "play.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black, radius: 6)
                }
            }
            .frame(width: side, height: side)
        }
        .contentShape(Circle())
    }
}

// MARK: - Clock

/// The time, large and thin, the way an always-on display shows it. The
/// colon breathes in the accent.
struct DeckClock: View {
    var large: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let date = context.date
            let parts = Self.parts(date)
            VStack(spacing: 2) {
                HStack(spacing: 0) {
                    Text(parts.hours)
                    Text(":")
                        .foregroundStyle(Theme.accent)
                        .opacity(reduceMotion || Int(date.timeIntervalSince1970) % 2 == 0 ? 1 : 0.35)
                        .animation(.easeInOut(duration: 0.4), value: Int(date.timeIntervalSince1970))
                        .padding(.horizontal, 1)
                    Text(parts.minutes)
                }
                .font(Theme.numeral(large ? 76 : 58, weight: .thin))
                .foregroundStyle(Theme.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                Text(Self.day.string(from: date))
                    .font(Theme.display(11, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private static let hour: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("jj")
        return f
    }()

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEE d MMMM")
        return f
    }()

    static func parts(_ date: Date) -> (hours: String, minutes: String) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let h = c.hour ?? 0
        // Respect 12/24-hour preference: the formatter's hour pattern says.
        let twelve = hour.dateFormat.contains("h")
        let shown = twelve ? (h % 12 == 0 ? 12 : h % 12) : h
        return (String(format: twelve ? "%d" : "%02d", shown), String(format: "%02d", c.minute ?? 0))
    }
}

// MARK: - Gauges

/// The plan limits as two concentric rings: Claude outside, Codex inside,
/// each in its tool's colour — the same colours the agents wear.
struct DeckGauges: View {
    @ObservedObject var usage: AgentUsageStore
    let open: () -> Void

    /// Each Claude subscription, then Codex: name, five-hour use, colour.
    private var meters: [(name: String, percent: Double?, color: Color)] {
        let now = usage.checkedAt
        var list: [(String, Double?, Color)] = []
        let accounts = usage.claudeAccounts
        if accounts.isEmpty {
            list.append(("Claude", usage.claude?.session?.current(at: now).usedPercent, Self.claudeColors[0]))
        } else {
            for (index, state) in ClaudeAccountState.distinct(accounts).prefix(3).enumerated() {
                list.append((state.name, state.usage?.session?.current(at: now).usedPercent,
                             Self.claudeColors[index % Self.claudeColors.count]))
            }
        }
        list.append(("Codex", usage.codex?.session?.current(at: now).usedPercent, AgentFigure.suit(.codex)))
        return list
    }

    /// Claude accounts in warm tones, told apart from each other.
    static let claudeColors: [Color] = [
        AgentFigure.suit(.claudeCLI),
        AgentFigure.suit(.claudeApp),
        Color(red: 0.93, green: 0.5, blue: 0.62),
    ]

    var body: some View {
        let meters = meters
        let outer: CGFloat = 92
        let step: CGFloat = meters.count > 2 ? 17 : 26
        HStack(spacing: 12) {
            ZStack {
                ForEach(Array(meters.enumerated()), id: \.offset) { index, meter in
                    ring(meter.percent, color: meter.color, side: outer - CGFloat(index) * step,
                         width: meters.count > 2 ? 5.5 : 7)
                }
                Text("5h")
                    .font(Theme.display(10, weight: .bold))
                    .foregroundStyle(Theme.secondary)
            }
            VStack(alignment: .leading, spacing: meters.count > 2 ? 3 : 8) {
                ForEach(Array(meters.enumerated()), id: \.offset) { _, meter in
                    legend(meter.name, meter.percent, meter.color, compact: meters.count > 2)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .help(localized("5-hour limits"))
    }

    private func ring(_ percent: Double?, color: Color, side: CGFloat, width: CGFloat) -> some View {
        let fraction = (percent ?? 0) / 100
        return ZStack {
            Circle()
                .stroke(Color.white.opacity(0.07), style: StrokeStyle(lineWidth: width))
            Circle()
                .trim(from: 0, to: max(0.004, fraction))
                .stroke(
                    AngularGradient(colors: [color.opacity(0.5), color], center: .center, startAngle: .zero, endAngle: .degrees(360 * fraction)),
                    style: StrokeStyle(lineWidth: width, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.7), radius: 5)
                .animation(.spring(response: 0.8, dampingFraction: 0.8), value: fraction)
        }
        .frame(width: side, height: side)
        .opacity(percent == nil ? 0.35 : 1)
    }

    private func legend(_ name: String, _ percent: Double?, _ color: Color, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? -1 : 0) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(verbatim: name)
                    .font(Theme.caption)
                    .foregroundStyle(Theme.secondary)
            }
            Text(percent.map { "\(Int($0.rounded()))%" } ?? "—")
                .font(Theme.numeral(compact ? 15 : 20, weight: .semibold))
                .foregroundStyle(Theme.primary)
                .contentTransition(.numericText())
        }
    }
}

// MARK: - Horizon

/// A line of light along the bottom of the Overview. The running agents
/// stand on it — the busy ones pace — and the rest of the day sits at its
/// right end as single lines.
struct DeckHorizon: View {
    @ObservedObject var agents: AgentActivityStore
    let chips: [DeckChip.Model]
    let openAgents: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let animates = Theme.palette.animations && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animates || agents.sessions.isEmpty)) { context in
            let t = animates ? context.date.timeIntervalSinceReferenceDate : 0
            ZStack(alignment: .bottom) {
                // The line itself: brightest under the agents.
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: Theme.accent.opacity(0.9), location: 0.25),
                        .init(color: Theme.accent.opacity(0.35), location: 0.6),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading, endPoint: .trailing
                )
                .frame(height: 1)
                .shadow(color: Theme.accent, radius: 3)
                .padding(.bottom, 6)

                HStack(alignment: .bottom, spacing: 0) {
                    crew(t: t)
                    Spacer(minLength: 12)
                    HStack(spacing: 14) {
                        ForEach(chips) { DeckChip(model: $0) }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }

    @ViewBuilder
    private func crew(t: Double) -> some View {
        let sessions = Array(agents.sessions.prefix(6))
        if sessions.isEmpty {
            Text(localized("No agents running"))
                .font(Theme.caption)
                .foregroundStyle(Theme.tertiary)
                .padding(.leading, 4)
                .padding(.bottom, 12)
        } else {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                    let state = session.state(at: Date())
                    let pace = state == .working ? CGFloat(sin(t * 0.6 + Double(index))) * 6 : 0
                    AgentFigure(source: session.source, state: state, t: t, scale: 0.46, seed: Double(index) * 1.37)
                        .scaleEffect(x: cos(t * 0.6 + Double(index)) >= 0 || state != .working ? 1 : -1, y: 1)
                        .offset(x: pace, y: 4)
                        .help("\(session.project ?? "") · \(AgentFormat.label(state))")
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: openAgents)
        }
    }
}

/// One line of the day on the horizon: a symbol and its text, opening its tab.
struct DeckChip: View {
    struct Model: Identifiable {
        let id: String
        let symbol: String
        let text: String
        let open: () -> Void
    }

    let model: Model
    @State private var hovered = false

    var body: some View {
        Button(action: model.open) {
            HStack(spacing: 5) {
                Image(systemName: model.symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                // Cut by hand: a width cap would make every chip as wide as
                // the cap and spread them unevenly along the line.
                Text(model.text.count > 22 ? String(model.text.prefix(21)) + "…" : model.text)
                    .font(Theme.caption)
                    .foregroundStyle(hovered ? Theme.primary : Theme.secondary)
                    .lineLimit(1)
            }
            .fixedSize()
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

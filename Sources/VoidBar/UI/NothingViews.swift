import SwiftUI

// The Overview in the idiom of Nothing OS: a black panel of LEDs. Time in a
// 5×7 dot-matrix face, limits as rows of lit dots, the record as a
// monochrome disc ringed with dots, and the agents as white pills. Black and
// white throughout; red is kept for the one thing that needs you.

enum Dots {
    static let red = Color(red: 0.94, green: 0.13, blue: 0.16)
    static let off = Color.white.opacity(0.065)
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

// MARK: - Dot-matrix type

/// Text set in a 5×7 dot-matrix face: digits, colon, percent, dash, space.
struct DotText: View {
    let text: String
    /// Distance between dot centres.
    var pitch: CGFloat = 4
    var color: Color = .white
    /// Draw unlit dots too, like a real LED panel.
    var showsOff = true
    /// Characters (by index) drawn in red.
    var redIndices: Set<Int> = []
    /// Characters drawn unlit, for a blink that keeps its place.
    var dimIndices: Set<Int> = []

    var body: some View {
        let glyphs = text.map { Self.glyph($0) }
        let columns = glyphs.reduce(0) { $0 + $1.first!.count } + max(0, glyphs.count - 1)
        Canvas { context, _ in
            var x = 0
            for (index, glyph) in glyphs.enumerated() {
                let lit = dimIndices.contains(index) ? Dots.off : (redIndices.contains(index) ? Dots.red : color)
                for (row, line) in glyph.enumerated() {
                    for (column, on) in line.enumerated() where on || showsOff {
                        let center = CGPoint(x: (CGFloat(x + column) + 0.5) * pitch, y: (CGFloat(row) + 0.5) * pitch)
                        let r = pitch * 0.36
                        context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
                                     with: .color(on ? lit : Dots.off))
                    }
                }
                x += glyph.first!.count + 1
            }
        }
        .frame(width: CGFloat(columns) * pitch, height: 7 * pitch)
        .accessibilityLabel(text)
    }

    static func glyph(_ character: Character) -> [[Bool]] {
        let rows: [String]
        switch character {
        case "0": rows = ["01110", "10001", "10011", "10101", "11001", "10001", "01110"]
        case "1": rows = ["00100", "01100", "00100", "00100", "00100", "00100", "01110"]
        case "2": rows = ["01110", "10001", "00001", "00010", "00100", "01000", "11111"]
        case "3": rows = ["11111", "00010", "00100", "00010", "00001", "10001", "01110"]
        case "4": rows = ["00010", "00110", "01010", "10010", "11111", "00010", "00010"]
        case "5": rows = ["11111", "10000", "11110", "00001", "00001", "10001", "01110"]
        case "6": rows = ["00110", "01000", "10000", "11110", "10001", "10001", "01110"]
        case "7": rows = ["11111", "00001", "00010", "00100", "01000", "01000", "01000"]
        case "8": rows = ["01110", "10001", "10001", "01110", "10001", "10001", "01110"]
        case "9": rows = ["01110", "10001", "10001", "01111", "00001", "00010", "01100"]
        case ":": rows = ["0", "0", "1", "0", "1", "0", "0"]
        case "%": rows = ["11001", "11010", "00010", "00100", "01000", "01011", "10011"]
        case "-": rows = ["000", "000", "000", "111", "000", "000", "000"]
        default: rows = ["000", "000", "000", "000", "000", "000", "000"]
        }
        return rows.map { $0.map { $0 == "1" } }
    }
}

// MARK: - Clock

/// The time in big dots with a red blinking colon, the day in mono above,
/// and the minute counted out below in thirty dots.
struct DotClock: View {
    var large: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let date = context.date
            let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
            let colonOn = Int(date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text(Self.day.string(from: date).lowercased())
                    Spacer()
                    Text(String(format: "%02d", parts.second ?? 0)).foregroundStyle(Dots.red)
                }
                .font(Dots.mono(11))
                .foregroundStyle(.white.opacity(0.55))
                DotText(text: time, pitch: large ? 11 : 7.5, redIndices: [2], dimIndices: colonOn ? [] : [2])
                seconds(parts.second ?? 0)
            }
            .fixedSize()
        }
    }

    /// Thirty dots, one for every two seconds; the newest is red.
    private func seconds(_ second: Int) -> some View {
        let lit = second / 2
        return HStack(spacing: 0) {
            ForEach(0..<30, id: \.self) { index in
                Circle()
                    .fill(index == lit ? Dots.red : (index < lit ? Color.white.opacity(0.8) : Dots.off))
                    .frame(width: 3.5, height: 3.5)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return f
    }()
}

// MARK: - Limits

/// Each plan's five-hour use as a row of lit dots — red once it is nearly
/// spent — with the figure in dot-matrix digits.
struct DotLimits: View {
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
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(localized("5-hour limits").lowercased())
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
            }
            .font(Dots.mono(11))
            .foregroundStyle(.white.opacity(0.55))
            ForEach(Array(meters.enumerated()), id: \.offset) { _, meter in
                row(meter.name, meter.percent)
            }
        }
        .frame(width: 204)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .help(localized("5-hour limits"))
    }

    private func row(_ name: String, _ percent: Double?) -> some View {
        let used = Int((percent ?? 0).rounded())
        let hot = used >= 80
        return HStack(spacing: 8) {
            Text(verbatim: name)
                .font(Dots.mono(11, .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .frame(width: 44, alignment: .leading)
            CubeBar(fraction: Double(used) / 100, cells: 12, cell: 8)
            Spacer(minLength: 0)
            Text(percent == nil ? "—" : "\(used)%")
                .font(Dots.mono(15, .bold))
                .foregroundStyle(hot ? Dots.red : .white.opacity(0.8))
                .frame(width: 44, alignment: .trailing)
                .contentTransition(.numericText())
        }
    }
}

// MARK: - Record

/// What plays: the artwork in black and white inside a ring of dots that
/// fill with the track, and round controls beside it.
struct DotRecord: View {
    @ObservedObject var media: MediaController
    let open: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            disc
                .frame(width: 100, height: 100)
                .contentShape(Circle())
                .onTapGesture(perform: open)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(media.track?.title ?? "")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(media.track?.artist ?? "")
                        .font(Dots.mono(10))
                        .foregroundStyle(.white.opacity(0.4))
                }
                .lineLimit(1)
                .frame(width: 96, alignment: .leading)
                HStack(spacing: 6) {
                    round("backward.fill", filled: false, media.previous)
                    round(media.isPlaying ? "pause.fill" : "play.fill", filled: true, media.togglePlayPause)
                    round("forward.fill", filled: false, media.next)
                }
            }
        }
    }

    private var disc: some View {
        let fraction = media.duration > 0 ? min(1, media.position / media.duration) : 0
        let count = 44
        let lit = Int(Double(count) * fraction)
        return ZStack {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == lit ? Dots.red : (index < lit ? Color.white.opacity(0.5) : Dots.off))
                    .frame(width: 3.5, height: 3.5)
                    .offset(y: -47)
                    .rotationEffect(.degrees(Double(index) / Double(count) * 360))
            }
            Group {
                if let image = media.artwork {
                    Image(nsImage: image).resizable().scaledToFill()
                        .grayscale(1)
                        .contrast(1.3)
                        .brightness(-0.12)
                        .opacity(0.75)
                } else {
                    Color(white: 0.12)
                }
            }
            .frame(width: 78, height: 78)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.15), lineWidth: 0.5))
            Circle().fill(.black).frame(width: 9, height: 9)
                .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 0.5))
        }
    }

    private func round(_ symbol: String, filled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: filled ? 13 : 10, weight: .bold))
                .foregroundStyle(filled ? Dots.red : Color.white.opacity(0.55))
                .frame(width: filled ? 38 : 28, height: filled ? 38 : 28)
                .background(Circle().fill(Color.white.opacity(filled ? 0.07 : 0.04)))
                .overlay(Circle().strokeBorder(filled ? Dots.red.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Agents and the rest of the day

/// White pills, black type: each running agent with its mark and timer, a
/// red dot when it needs you; then the day's other lines in outline pills.
struct DotActivities: View {
    @ObservedObject var agents: AgentActivityStore
    let chips: [DeckChip.Model]
    let openAgents: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let blink = Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            HStack(spacing: 6) {
                ForEach(Array(agents.sessions.prefix(chips.isEmpty ? 4 : 3))) { session in
                    agent(session, now: context.date, blink: blink)
                }
                Spacer(minLength: 8)
                ForEach(chips.prefix(agents.sessions.count > 2 ? 0 : (agents.sessions.count > 1 ? 1 : 2))) { chip in
                    HStack(spacing: 6) {
                        Image(systemName: chip.symbol).font(.system(size: 10, weight: .bold))
                        Text(chip.text.count > 22 ? String(chip.text.prefix(21)) + "…" : chip.text)
                            .font(Dots.mono(11))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.horizontal, 11)
                    .frame(height: 28)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 1))
                    .contentShape(Capsule())
                    .onTapGesture(perform: chip.open)
                }
            }
        }
    }

    private static func short(_ name: String) -> String {
        name.count > 14 ? String(name.prefix(13)) + "…" : name
    }

    private func agent(_ session: AgentSession, now: Date, blink: Bool) -> some View {
        let state = session.state(at: now)
        return HStack(spacing: 6) {
            BrandMark(source: session.source)
                .grayscale(1)
                .opacity(0.7)
                .frame(width: 14, height: 14)
                .padding(.leading, 4)
            Text(Self.short(session.project ?? session.source.title))
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
            Text(AgentFormat.elapsed(session, state: state, now: now))
                .font(Dots.mono(11, .semibold))
                .opacity(0.55)
                .lineLimit(1)
                .fixedSize()
            Circle()
                .fill(state == .waiting ? Dots.red : Color.white.opacity(0.5))
                .frame(width: 5, height: 5)
                .opacity(state == .waiting || state.isActive ? (blink ? 1 : 0.25) : 0.15)
        }
        .fixedSize()
        .foregroundStyle(Color.white.opacity(0.8))
        .padding(.leading, 6)
        .padding(.trailing, 11)
        .frame(height: 28)
        .overlay(Capsule().strokeBorder(state == .waiting ? Dots.red.opacity(0.5) : Color.white.opacity(0.1), lineWidth: 1))
        .contentShape(Capsule())
        .onTapGesture(perform: openAgents)
        .help("\(session.project ?? "") — \(AgentFormat.label(state))")
    }
}

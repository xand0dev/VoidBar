import SwiftUI

/// One coding agent as a small figure whose head is its tool's own mark: the
/// ray burst for Claude, spinning faster the harder it works, and a hexagon
/// with a prompt for a face for Codex. A thread of T3 Code wears the mark of
/// the provider that runs it, on a suit of its own colour. Below the head a small body acts out
/// the state — typing at a laptop, hand up while thinking, waving when it
/// needs you, arms out when it is done, head down when idle.
///
/// Everything is drawn from shapes and moves from one shared clock `t`
/// (seconds), so a stage of several figures costs one timeline.
struct AgentFigure: View {
    let source: AgentSource
    /// The provider under a T3 Code thread, whose mark is the head.
    var mark: AgentSource? = nil
    let state: AgentState
    /// Seconds from the stage's clock; 0 holds every figure still.
    let t: Double
    /// 1 for a session, smaller for its subagents.
    var scale: CGFloat = 1
    /// Offsets each figure's rhythm so a row of them never moves in lockstep.
    var seed: Double = 0
    /// Where the pointer is relative to the figure, each axis -1…1, or nil
    /// when it is not near: the eyes follow it.
    var gaze: CGPoint? = nil
    /// Under the pointer: it lowers its shades and waves.
    var hovered: Bool = false
    /// The clock time `t` of the last click on it: it hops and spins.
    var pokedAt: Double? = nil

    static let size = CGSize(width: 64, height: 88)

    var body: some View {
        let phase = t + seed
        ZStack {
            platform
                .offset(y: 38)
            sprite(phase: phase)
                .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                .offset(y: hop)
            bubble(phase: phase)
                .offset(x: 22, y: -38 + hop)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .scaleEffect(scale)
        .frame(width: Self.size.width * scale, height: Self.size.height * scale)
        .opacity(state == .idle ? 0.6 : 1)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: state)
    }

    // MARK: Reactions

    /// 0…1 through the poke animation, nil outside it.
    private var poke: Double? {
        guard let pokedAt, t > 0 else { return nil }
        let elapsed = (t - pokedAt) / 0.75
        return (0...1).contains(elapsed) ? elapsed : nil
    }

    private var hop: CGFloat {
        guard let poke else { return 0 }
        return -CGFloat(sin(poke * .pi)) * 16
    }

    private var spin: Double {
        guard let poke else { return 0 }
        // Ease in-out over one full turn.
        return 360 * (poke < 0.5 ? 2 * poke * poke : 1 - pow(-2 * poke + 2, 2) / 2)
    }

    // MARK: Figure

    private func sprite(phase: Double) -> some View {
        ZStack {
            // Legs.
            ForEach([-1.0, 1.0], id: \.self) { side in
                Capsule().fill(limb)
                    .frame(width: 6, height: 11)
                    .offset(x: 5 * side, y: 33 + (state == .working ? 0 : stepLift(phase, side)))
            }
            arm(left: true, phase: phase)
            if state != .working { arm(left: false, phase: phase) }
            torso
                .offset(y: 20)
            if state == .working {
                laptop(phase: phase).offset(y: 24)
                arm(left: false, phase: phase)
            }
            head(phase: phase)
                .rotationEffect(.degrees(headTilt(phase)))
                .offset(x: gaze.map { $0.x * 2 } ?? 0, y: -12)
        }
        .shadow(color: Self.suit(source).opacity(state.isActive ? 0.45 : 0.2), radius: 8)
    }

    private var limb: Color {
        source == .codex ? Color(white: 0.2) : Self.suit(source).mix(.black, 0.55)
    }

    /// A small step in place while waving at you.
    private func stepLift(_ phase: Double, _ side: Double) -> CGFloat {
        guard state == .waiting else { return 0 }
        return CGFloat(min(0, sin(phase * 6 + (side > 0 ? .pi : 0)))) * 2
    }

    private func headTilt(_ phase: Double) -> Double {
        switch state {
        case .thinking: return 8 + sin(phase * 1.3) * 3
        case .done: return sin(phase * 2.2) * 4
        case .idle: return -10
        case .waiting: return sin(phase * 5) * 5
        case .working: return 0
        }
    }

    private var torso: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Group {
            if source == .codex {
                shape.fill(Color(white: 0.1))
                    .overlay(shape.strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
            } else {
                shape.fill(LinearGradient(colors: [Self.suit(source), Self.suit(source).mix(.black, 0.45)],
                                          startPoint: .top, endPoint: .bottom))
                    .overlay(shape.strokeBorder(Color.white.opacity(0.2), lineWidth: 0.75))
            }
        }
        .frame(width: 24, height: 22)
        .overlay(
            // Status light on the chest.
            Circle().fill(AgentFormat.tint(state))
                .frame(width: 4, height: 4)
                .shadow(color: AgentFormat.tint(state), radius: 3)
                .offset(y: 3)
        )
    }

    // MARK: Head: the tool's own mark

    @ViewBuilder
    private func head(phase: Double) -> some View {
        switch mark ?? source {
        case .codex, .t3: codexHead(phase: phase)
        case .claudeCLI, .claudeApp: claudeHead(phase: phase)
        }
    }

    /// Turns per second of the rays: fast at work, still asleep.
    private var raySpeed: Double {
        switch state {
        case .working: return 0.55
        case .thinking: return 0.2
        case .waiting: return 0.35
        case .done: return 0.06
        case .idle: return 0
        }
    }

    /// Claude's spark, turning faster the harder it works and swelling
    /// when it needs you.
    private func claudeHead(phase: Double) -> some View {
        let spin = poke != nil ? 0 : phase * raySpeed * 360
        let breathe = state == .waiting ? 1 + 0.08 * sin(phase * 8) : (state == .working ? 1 + 0.03 * sin(phase * 12) : 1)
        return BrandMark(source: mark ?? source)
            .frame(width: 44, height: 44)
            .rotationEffect(.degrees(spin))
            .scaleEffect(breathe)
            .frame(width: 50, height: 50)
    }

    /// Codex's mark, its prompt already a face: it bounces while working and
    /// rocks when it needs you.
    private func codexHead(phase: Double) -> some View {
        let bounce: CGFloat
        let rock: Double
        switch state {
        case .working: bounce = CGFloat(abs(sin(phase * 7))) * -2; rock = 0
        case .thinking: bounce = 0; rock = sin(phase * 1.4) * 6
        case .waiting: bounce = 0; rock = sin(phase * 7) * 8
        default: bounce = 0; rock = 0
        }
        return BrandMark(source: mark ?? source)
            .frame(width: 44, height: 44)
            .rotationEffect(.degrees(rock))
            .offset(y: bounce)
            .frame(width: 50, height: 50)
    }

    // MARK: Arms and props

    private func arm(left: Bool, phase: Double) -> some View {
        let wave = (state == .waiting || (hovered && state != .working)) && !left
        let typing = state == .working
        let cheer = state == .done && poke == nil && !hovered
        let angle: Double
        if wave {
            angle = -150 + 25 * sin(phase * 9)
        } else if typing {
            angle = (left ? 1 : -1) * (40 + 10 * sin(phase * 16 + (left ? 0 : 1.6)))
        } else if cheer {
            angle = left ? 25 : -25
        } else if state == .thinking && !left {
            angle = -125
        } else {
            angle = left ? 12 : -12
        }
        return Capsule()
            .fill(source == .codex ? Color(white: 0.22) : Self.suit(source).mix(.black, 0.25))
            .frame(width: 5.5, height: 15)
            .overlay(alignment: .bottom) {
                Circle().fill(limb.mix(.white, 0.25)).frame(width: 6, height: 6).offset(y: 2)
            }
            .offset(y: 7)
            .rotationEffect(.degrees(angle), anchor: .top)
            .offset(x: left ? -13 : 13, y: 4)
    }

    private func laptop(phase: Double) -> some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(Color(white: 0.14))
                .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(Color.white.opacity(0.2), lineWidth: 0.6))
                .frame(width: 30, height: 15)
                .overlay(
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(0..<3, id: \.self) { line in
                            Capsule()
                                .fill(AgentFormat.tint(.working).opacity(0.9))
                                .frame(width: 5 + 14 * (0.5 + 0.5 * sin(phase * 3.5 + Double(line) * 2.1)), height: 1.6)
                        }
                    }
                    .frame(width: 24, alignment: .leading)
                )
            Capsule().fill(Color(white: 0.3)).frame(width: 36, height: 3).offset(y: 15)
        }
    }

    private var platform: some View {
        Ellipse()
            .fill(RadialGradient(colors: [AgentFormat.tint(state).opacity(state.isActive || state == .waiting ? 0.55 : 0.25), .clear],
                                 center: .center, startRadius: 0, endRadius: 30))
            .frame(width: 60, height: 12)
            .overlay(Ellipse().strokeBorder(AgentFormat.tint(state).opacity(0.35), lineWidth: 0.75).frame(width: 44, height: 8))
    }

    // MARK: Bubbles

    @ViewBuilder
    private func bubble(phase: Double) -> some View {
        switch state {
        case .thinking:
            HStack(spacing: 2.5) {
                ForEach(0..<3, id: \.self) { dot in
                    Circle()
                        .fill(Theme.primary)
                        .frame(width: 3.5, height: 3.5)
                        .opacity(0.35 + 0.65 * max(0, sin(phase * 5 - Double(dot) * 0.9)))
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 5)
            .background(Capsule().fill(Color(white: 0.16)).overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)))
        case .waiting:
            Text("!")
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(Color.black)
                .frame(width: 18, height: 18)
                .background(Circle().fill(Theme.warning))
                .shadow(color: Theme.warning.opacity(0.8), radius: 6)
                .scaleEffect(1 + 0.08 * sin(phase * 6))
        case .done:
            Image(systemName: "checkmark")
                .font(.system(size: 8, weight: .heavy))
                .foregroundStyle(Color.black)
                .frame(width: 16, height: 16)
                .background(Circle().fill(Theme.positive))
        case .idle:
            Text("z")
                .font(Theme.display(10, weight: .bold))
                .foregroundStyle(Theme.tertiary)
                .offset(y: -6 * (phase.truncatingRemainder(dividingBy: 2.4) / 2.4))
                .opacity(1 - phase.truncatingRemainder(dividingBy: 2.4) / 2.4)
        case .working:
            EmptyView()
        }
    }

    // MARK: Helpers

    /// Open most of the time; a quick blink every few seconds.
    private static func blink(_ phase: Double) -> CGFloat {
        let cycle = phase.truncatingRemainder(dividingBy: 3.7)
        return cycle < 0.12 ? 0.15 : 1
    }

    /// Each tool's suit colour.
    static func suit(_ source: AgentSource) -> Color {
        switch source {
        case .claudeCLI: return Color(red: 0.85, green: 0.47, blue: 0.34)
        case .claudeApp: return Color(red: 0.93, green: 0.72, blue: 0.4)
        case .codex: return Color(red: 0.55, green: 0.6, blue: 0.7)
        case .t3: return Color(red: 0.6, green: 0.48, blue: 0.95)
        }
    }
}

/// The badge on a figure's head: a ray burst for Claude, a prompt for Codex.
/// Drawn in the spirit of each tool's mark, not a copy of it.
struct AgentEmblem: View {
    let source: AgentSource

    var body: some View { BrandMark(source: source) }
}

/// A burst of rounded rays from a centre.
struct RayBurst: Shape {
    var rays: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        for index in 0..<rays {
            let angle = Double(index) / Double(rays) * 2 * .pi
            let length = outer * (index.isMultiple(of: 2) ? 1 : 0.78)
            let end = CGPoint(x: center.x + CGFloat(cos(angle)) * length, y: center.y + CGFloat(sin(angle)) * length)
            path.move(to: center)
            path.addLine(to: end)
        }
        return path.strokedPath(.init(lineWidth: outer * 0.26, lineCap: .round))
    }
}



/// "^": a closed, smiling eye.
struct Hexagon: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        for corner in 0..<6 {
            let angle = CGFloat(corner) * .pi / 3 - .pi / 2
            let point = CGPoint(x: center.x + rect.width / 2 * CoreGraphics.cos(angle),
                                y: center.y + rect.height / 2 * CoreGraphics.sin(angle))
            corner == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}

struct HappyEye: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height))
        return path
    }
}

extension Color {
    /// This colour blended towards another by `amount` (0…1).
    func mix(_ other: Color, _ amount: Double) -> Color {
        let a = NSColor(self).usingColorSpace(.sRGB) ?? .white
        let b = NSColor(other).usingColorSpace(.sRGB) ?? .black
        return Color(
            red: a.redComponent + (b.redComponent - a.redComponent) * amount,
            green: a.greenComponent + (b.greenComponent - a.greenComponent) * amount,
            blue: a.blueComponent + (b.blueComponent - a.blueComponent) * amount
        )
    }
}

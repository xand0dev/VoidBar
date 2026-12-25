import SwiftUI

// The clock as a field of cubes, in the cube language of the xand0dev profile
// and BASE: a dark floor of tiles, and the time raised out of it in red
// cubes, one per dot of a 5×7 face. When a minute turns, the field rebuilds
// itself — cubes no longer needed sink into the floor, new ones drop in from
// above — in a wave from left to right. The colon pulses with the seconds.

/// The three materials a cube comes in: red asks for you, graphite is the
/// ordinary state, and dim is a place where nothing stands.
struct CubeTone {
    var top: Color
    var front: Color
    var side: Color
    var edge: Color

    static let red = CubeTone(top: Cubes.top, front: Cubes.front, side: Cubes.side, edge: Cubes.edge)
    static let graphite = CubeTone(top: Color(red: 0.25, green: 0.26, blue: 0.29),
                                   front: Color(red: 0.13, green: 0.135, blue: 0.15),
                                   side: Color(red: 0.07, green: 0.075, blue: 0.085),
                                   edge: Color(red: 0.46, green: 0.48, blue: 0.52))
    static let dim = CubeTone(top: Color(red: 0.13, green: 0.135, blue: 0.15),
                              front: Color(red: 0.07, green: 0.075, blue: 0.085),
                              side: Color(red: 0.04, green: 0.043, blue: 0.05),
                              edge: Color(red: 0.22, green: 0.23, blue: 0.25))
}

enum Cubes {
    static let top = Color(red: 1, green: 0.165, blue: 0.165)        // #FF2A2A
    static let front = Color(red: 0.557, green: 0.039, blue: 0.063)  // #8E0A10
    static let side = Color(red: 0.353, green: 0.024, blue: 0.035)   // #5A0609
    static let edge = Color(red: 1, green: 0.416, blue: 0.416)       // #FF6A6A
    static let tile = Color(red: 0.078, green: 0.082, blue: 0.094)   // #141518
    static let tileLine = Color(red: 0.2, green: 0.21, blue: 0.23)
    static let tileFront = Color(red: 0.043, green: 0.047, blue: 0.055)
}

/// A wall of cubes seen from the front: columns run right, rows run down,
/// and each cube shows its top and right side receding up and to the right.
struct CubeGeometry {
    let cell: CGFloat
    /// The receding edge of a cube.
    let depth: CGVector

    init(cell: CGFloat) {
        self.cell = cell
        depth = CGVector(dx: cell * 0.42, dy: -cell * 0.34)
    }

    func point(_ column: Double, _ row: Double, origin: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + cell * column, y: origin.y + cell * row)
    }

    func size(columns: Int, rows: Int) -> CGSize {
        CGSize(width: cell * CGFloat(columns) + depth.dx + 2,
               height: cell * CGFloat(rows) - depth.dy + 2)
    }

    /// Draws one cell at `p` (its front face's top-left): an empty slot, or a
    /// cube grown to `rise` (0…1) and still `lift` points above its place.
    func draw(_ context: inout GraphicsContext, at p: CGPoint, rise: CGFloat, lift: CGFloat, glow: Double,
              tone: CubeTone = .red, slots: Bool = true) {
        let gap = cell * 0.07
        guard rise > 0.01 else {
            guard slots else { return }
            let slot = CGRect(x: p.x + gap, y: p.y + gap, width: cell - 2 * gap, height: cell - 2 * gap)
            context.stroke(Path(roundedRect: slot.insetBy(dx: cell * 0.18, dy: cell * 0.18), cornerRadius: 1),
                           with: .color(Cubes.tileLine.opacity(0.4)), lineWidth: 0.5)
            return
        }
        let side = (cell - 2 * gap) * rise
        let center = CGPoint(x: p.x + cell / 2, y: p.y + cell / 2 - lift)
        let f = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
        let d = CGVector(dx: depth.dx * rise, dy: depth.dy * rise)

        var top = Path()
        top.move(to: CGPoint(x: f.minX, y: f.minY))
        top.addLine(to: CGPoint(x: f.minX + d.dx, y: f.minY + d.dy))
        top.addLine(to: CGPoint(x: f.maxX + d.dx, y: f.minY + d.dy))
        top.addLine(to: CGPoint(x: f.maxX, y: f.minY))
        top.closeSubpath()
        var right = Path()
        right.move(to: CGPoint(x: f.maxX, y: f.minY))
        right.addLine(to: CGPoint(x: f.maxX + d.dx, y: f.minY + d.dy))
        right.addLine(to: CGPoint(x: f.maxX + d.dx, y: f.maxY + d.dy))
        right.addLine(to: CGPoint(x: f.maxX, y: f.maxY))
        right.closeSubpath()

        context.fill(top, with: .color(tone.top))
        if glow > 0.01 { context.fill(top, with: .color(.white.opacity(glow * 0.35))) }
        context.fill(right, with: .color(tone.side))
        context.fill(Path(f), with: .linearGradient(Gradient(colors: [tone.front.mix(tone.top, 0.25), tone.front]),
                                                     startPoint: CGPoint(x: f.minX, y: f.minY),
                                                     endPoint: CGPoint(x: f.minX, y: f.maxY)))
        var rim = Path()
        rim.move(to: CGPoint(x: f.minX, y: f.maxY))
        rim.addLine(to: CGPoint(x: f.minX, y: f.minY))
        rim.addLine(to: CGPoint(x: f.maxX, y: f.minY))
        context.stroke(rim, with: .color(tone.edge.opacity(0.7)), lineWidth: 0.6)
    }
}

/// The time in cubes, with the day above and the seconds beside. With the New
/// Year look it counts down the last hour of the year and then shows the new one.
struct CubeClock: View {
    var large: Bool
    var festive = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let date = festive ? Season.now(context.date) : context.date
            let face = festive ? Season.clock(date) : .time
            let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    switch face {
                    case .time:
                        Text(Self.day.string(from: date).lowercased())
                        Spacer()
                        Text(String(format: "%02d", parts.second ?? 0)).monospacedDigit()
                    case .countdown(_, let year):
                        Text(localized("until %@", String(year)))
                        Spacer()
                    case .arrived:
                        Text(localized("happy new year"))
                        Spacer()
                    }
                }
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.35))
                .padding(.horizontal, 6)
                CubeField(text: Self.text(face, hour: Self.shown(parts.hour ?? 0), minute: parts.minute ?? 0),
                          cell: large ? 15 : 9, slots: large,
                          colonLit: (parts.second ?? 0) % 2 == 0,
                          everySecond: { if case .countdown = face { return true } else { return false } }())
            }
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    /// 15 as 3 on a Mac set to a 12-hour clock.
    static func shown(_ hour: Int, twelveHour: Bool = usesTwelveHours) -> Int {
        guard twelveHour else { return hour }
        return hour % 12 == 0 ? 12 : hour % 12
    }

    private static let usesTwelveHours =
        DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") ?? false

    static func text(_ face: Season.Clock, hour: Int, minute: Int) -> String {
        switch face {
        case .time: return String(format: "%02d:%02d", hour, minute)
        case .countdown(let seconds, _): return String(format: "%02d:%02d", seconds / 60, seconds % 60)
        case .arrived(let year): return String(year)
        }
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: appLanguage)
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return f
    }()
}

/// The cube field for one string of dot-matrix glyphs, rebuilding itself
/// whenever the string changes.
struct CubeField: View {
    let text: String
    let cell: CGFloat
    var slots = true
    /// The colon ticks with the seconds: up on even ones, sunk on odd.
    var colonLit = true
    /// The text changes every second: cubes then switch at once, because the
    /// wave takes longer than the second it would show.
    var everySecond = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// When each cell last switched, and which way.
    @State private var changes: [Int: (on: Bool, at: Date)] = [:]

    private static let rows = 7

    var body: some View {
        let layout = Self.layout(text)
        let geometry = CubeGeometry(cell: cell)
        let size = geometry.size(columns: layout.columns, rows: Self.rows)
        // Frames run only while cubes are moving; the rest of the time the
        // field is still and costs nothing.
        let moving = !reduceMotion && changes.values.contains { Date().timeIntervalSince($0.at) < 1.2 }
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !moving)) { timeline in
            let now = timeline.date
            Canvas { context, _ in
                // A red light pooled under the field.
                let glowRect = CGRect(x: -size.width * 0.05, y: size.height * 0.2, width: size.width * 1.1, height: size.height * 1.0)
                context.fill(Path(ellipseIn: glowRect), with: .radialGradient(
                    Gradient(colors: [Cubes.top.opacity(0.2), .clear]),
                    center: CGPoint(x: glowRect.midX, y: glowRect.midY), startRadius: 0, endRadius: glowRect.width / 2))

                let origin = CGPoint(x: 1, y: -geometry.depth.dy + 1)
                for row in (0..<Self.rows).reversed() {
                    for column in 0..<layout.columns {
                        let index = row * 100 + column
                        let p = geometry.point(Double(column), Double(row), origin: origin)
                        var (rise, lift) = state(index, lit: layout.lit.contains(index), now: now)
                        if layout.colon.contains(column), rise > 0.5, !colonLit { rise *= 0.4 }
                        geometry.draw(&context, at: p, rise: rise, lift: lift, glow: 0, slots: slots)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .onAppear { rebuild(from: [], to: Self.layout(text).lit, initial: true) }
        .onChange(of: text) { old, new in rebuild(from: Self.layout(old).lit, to: Self.layout(new).lit, initial: false) }
    }

    /// How raised a cell is now, and how far above its place it still is.
    private func state(_ index: Int, lit isLit: Bool, now: Date) -> (CGFloat, CGFloat) {
        guard let change = changes[index], change.on == isLit else { return (isLit ? 1 : 0, 0) }
        let t = now.timeIntervalSince(change.at)
        if t < 0 { return (change.on ? 0 : 1, 0) }
        if change.on {
            // Drops in from above and settles with a small bounce.
            let k = min(1, t / 0.5)
            let fall = 1 - Self.easeOutBounce(k)
            return (1, CGFloat(fall) * cell * 4)
        } else {
            // Sinks into the floor.
            let k = min(1, t / 0.35)
            return (CGFloat(1 - k * k), 0)
        }
    }

    private func rebuild(from previous: Set<Int>, to next: Set<Int>, initial: Bool) {
        guard !reduceMotion, initial || !everySecond else { changes = [:]; return }
        let now = Date()
        let added = next.subtracting(previous)
        let removed = previous.subtracting(next)
        for index in removed {
            changes[index] = (false, now.addingTimeInterval(Double(index % 100) * 0.018))
        }
        for index in added {
            // A wave from left to right, the new cubes a beat after the old
            // ones have gone.
            let column = Double(index % 100), row = Double(index / 100)
            let delay = (initial ? 0.15 : 0.3) + column * 0.03 + row * 0.02
            changes[index] = (true, now.addingTimeInterval(delay))
        }
    }

    private static func easeOutBounce(_ x: Double) -> Double {
        let n = 7.5625, d = 2.75
        if x < 1 / d { return n * x * x }
        if x < 2 / d { let y = x - 1.5 / d; return n * y * y + 0.75 }
        if x < 2.5 / d { let y = x - 2.25 / d; return n * y * y + 0.9375 }
        let y = x - 2.625 / d
        return n * y * y + 0.984375
    }

    /// Cells lit by the string, keyed row × 100 + column, and the columns the
    /// colon occupies.
    static func layout(_ text: String) -> (lit: Set<Int>, columns: Int, colon: Set<Int>) {
        var lit = Set<Int>()
        var colon = Set<Int>()
        var x = 0
        for character in text {
            let glyph = DotMatrix.glyph(character)
            let width = glyph.first?.count ?? 0
            for (row, line) in glyph.enumerated() {
                for (column, on) in line.enumerated() where on { lit.insert(row * 100 + x + column) }
            }
            if character == ":" { for c in x..<(x + width) { colon.insert(c) } }
            x += width + 1
        }
        return (lit, max(0, x - 1), colon)
    }
}

/// A meter as one row of cubes: as many raised as the fraction fills, the
/// rest left as empty slots. Graphite while all is well; red, and slowly
/// throbbing, once it needs you. A change rebuilds it cube by cube.
struct CubeBar: View {
    let fraction: Double
    var cells = 12
    var cell: CGFloat = 8
    var tone: CubeTone = .graphite
    /// Throb to draw the eye: for a meter that is nearly spent.
    var alarm = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var changedAt: Date?
    @State private var previous = 0

    private var lit: Int { min(cells, Int((max(0, fraction) * Double(cells)).rounded(.up))) }

    var body: some View {
        let geometry = CubeGeometry(cell: cell)
        let size = geometry.size(columns: cells, rows: 1)
        let growing = changedAt.map { Date().timeIntervalSince($0) < 1.2 } ?? false
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !(growing || alarm))) { timeline in
            let throb = alarm && !reduceMotion ? (sin(timeline.date.timeIntervalSinceReferenceDate * 3) * 0.5 + 0.5) * 0.35 : 0
            Canvas { context, _ in
                let origin = CGPoint(x: 1, y: -geometry.depth.dy + 1)
                for index in 0..<cells {
                    let p = geometry.point(Double(index), 0, origin: origin)
                    geometry.draw(&context, at: p, rise: rise(index, now: timeline.date), lift: 0, glow: throb, tone: tone)
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .onAppear { previous = 0; changedAt = reduceMotion ? nil : Date() }
        .onChange(of: lit) { old, _ in previous = old; changedAt = reduceMotion ? nil : Date() }
        .accessibilityLabel("\(Int((fraction * 100).rounded()))%")
    }

    /// Cubes grow in one after another from the old level, or shrink away
    /// from the end back to the new one.
    private func rise(_ index: Int, now: Date) -> CGFloat {
        let target: CGFloat = index < lit ? 1 : 0
        guard let changedAt else { return target }
        let was: CGFloat = index < previous ? 1 : 0
        guard was != target else { return target }
        let order = target > 0 ? Double(index - previous) : Double(previous - 1 - index)
        let t = now.timeIntervalSince(changedAt) - order * 0.05
        let k = CGFloat(min(1, max(0, t / 0.22)))
        return was + (target - was) * k
    }
}

/// A block drawn as a cube seen from the front — the face holds the content,
/// the top and right side recede behind it. Keys, agents and the record all
/// stand on the same floor as the clock.
struct CubeBlock: ViewModifier {
    var tone: CubeTone = .graphite
    var depth: CGFloat = 5

    func body(content: Content) -> some View {
        content
            .padding(.top, depth * 0.8)
            .padding(.trailing, depth)
            .background {
                Canvas { context, size in
                    let dx = depth, dy = depth * 0.8
                    let f = CGRect(x: 0, y: dy, width: size.width - dx, height: size.height - dy)
                    var top = Path()
                    top.move(to: CGPoint(x: f.minX, y: f.minY))
                    top.addLine(to: CGPoint(x: f.minX + dx, y: 0))
                    top.addLine(to: CGPoint(x: f.maxX + dx, y: 0))
                    top.addLine(to: CGPoint(x: f.maxX, y: f.minY))
                    top.closeSubpath()
                    var side = Path()
                    side.move(to: CGPoint(x: f.maxX, y: f.minY))
                    side.addLine(to: CGPoint(x: f.maxX + dx, y: 0))
                    side.addLine(to: CGPoint(x: f.maxX + dx, y: f.maxY - dy))
                    side.addLine(to: CGPoint(x: f.maxX, y: f.maxY))
                    side.closeSubpath()
                    context.fill(top, with: .color(tone.top))
                    context.fill(side, with: .color(tone.side))
                    context.fill(Path(f), with: .linearGradient(Gradient(colors: [tone.front.mix(tone.top, 0.15), tone.front]),
                                                                 startPoint: CGPoint(x: 0, y: f.minY), endPoint: CGPoint(x: 0, y: f.maxY)))
                    var rim = Path()
                    rim.move(to: CGPoint(x: f.minX, y: f.maxY))
                    rim.addLine(to: CGPoint(x: f.minX, y: f.minY))
                    rim.addLine(to: CGPoint(x: f.maxX, y: f.minY))
                    context.stroke(rim, with: .color(tone.edge.opacity(0.55)), lineWidth: 0.6)
                }
            }
    }
}

extension View {
    func cubeBlock(_ tone: CubeTone = .graphite, depth: CGFloat = 5) -> some View {
        modifier(CubeBlock(tone: tone, depth: depth))
    }
}

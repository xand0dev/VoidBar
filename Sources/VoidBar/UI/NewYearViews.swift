import SwiftUI

// The New Year look, made of the same cubes as the clock: snow that falls
// behind the panel's content, a string of lights along its edge, and, for the
// first minutes of the year, fireworks. All of it is drawn from the time
// alone, runs only while the panel is open, and stands still when animations
// are off.

/// A repeatable value in 0..<1 for a numbered particle.
private func scatter(_ index: Int, _ salt: Int) -> Double {
    let phase: Double = Double(index) * 127.1 + Double(salt) * 311.7
    let x: Double = sin(phase) * 43758.5453
    return x - x.rounded(.down)
}

/// Square flakes drifting down behind the content, thinnest at the top where
/// the panel is part of the notch.
struct CubeSnow: View {
    var animated: Bool
    private let count = 70

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            Canvas(rendersAsynchronously: true) { gc, size in
                for index in 0..<count { flake(index, at: t, in: size, context: gc) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // The arithmetic here and below is spelled out in typed steps: the
    // compiler CI uses gives up on it as single expressions.
    private func flake(_ index: Int, at t: Double, in size: CGSize, context: GraphicsContext) {
        let near: Double = scatter(index, 1)
        let speed: Double = 0.035 + near * 0.05
        let fall: Double = (scatter(index, 2) + t * speed).truncatingRemainder(dividingBy: 1)
        let sway: Double = sin(t * (0.4 + near * 0.5) + Double(index)) * 7
        let side: Double = 1.4 + near * 2.4
        let x: Double = scatter(index, 3) * Double(size.width) + sway
        let y: Double = fall * (Double(size.height) + 8) - 4
        let fade: Double = min(1, max(0, fall - 0.12) / 0.25)
        let alpha: Double = (0.10 + near * 0.28) * fade
        context.fill(Path(CGRect(x: x, y: y, width: side, height: side)), with: .color(.white.opacity(alpha)))
    }
}

/// A string of cube lights along the open panel's sides and bottom.
struct CubeLights<S: Shape>: View {
    let shape: S
    var animated: Bool

    private static var tones: [Color] {
        [Cubes.top, Color(red: 1, green: 0.76, blue: 0.36), Color(white: 0.92), Cubes.top, Color(red: 0.30, green: 0.78, blue: 0.46)]
    }

    var body: some View {
        // Lights change four times a second at most: a slow blink, not a flicker.
        TimelineView(.animation(minimumInterval: 1.0 / 8, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            Canvas { gc, size in
                let path = shape.path(in: CGRect(origin: .zero, size: size))
                for (index, point) in Self.points(on: path, spacing: 17).enumerated() where point.y > 26 {
                    light(index, near: point, at: t, in: size, context: gc)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func light(_ index: Int, near point: CGPoint, at t: Double, in size: CGSize, context: GraphicsContext) {
        let glow: Double = 0.5 + 0.5 * sin(t * 2.1 + Double(index) * 1.9)
        let color: Color = Self.tones[index % Self.tones.count]
        let x: CGFloat = point.x + (size.width / 2 - point.x) * 0.008
        let y: CGFloat = point.y > size.height - 6 ? point.y - 3 : point.y
        let halo = CGRect(x: x - 6, y: y - 6, width: 12, height: 12)
        context.fill(Path(ellipseIn: halo), with: .radialGradient(
            Gradient(colors: [color.opacity(0.42 * glow), .clear]),
            center: CGPoint(x: x, y: y), startRadius: 0, endRadius: 6))
        let cube = CGRect(x: x - 1.8, y: y - 1.8, width: 3.6, height: 3.6)
        context.fill(Path(cube), with: .color(color.opacity(0.35 + 0.65 * glow)))
    }

    /// Points at even distances along a path.
    static func points(on path: Path, spacing: CGFloat) -> [CGPoint] {
        var points: [CGPoint] = []
        var last: CGPoint?
        var carried: CGFloat = 0
        func walk(to end: CGPoint) {
            guard let start = last else { last = end; return }
            let length = hypot(end.x - start.x, end.y - start.y)
            var at = spacing - carried
            while at <= length, length > 0 {
                let part: CGFloat = at / length
                points.append(CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part))
                at += spacing
            }
            carried = (carried + length).truncatingRemainder(dividingBy: spacing)
            last = end
        }
        func blend(_ parts: [(CGFloat, CGPoint)]) -> CGPoint {
            var sum = CGPoint.zero
            for (weight, point) in parts {
                sum.x += weight * point.x
                sum.y += weight * point.y
            }
            return sum
        }
        func curve(_ at: (CGFloat) -> CGPoint) { for step in 1...10 { walk(to: at(CGFloat(step) / 10)) } }
        path.forEach { element in
            switch element {
            case .move(let to):
                last = to
            case .line(let to):
                walk(to: to)
            case .quadCurve(let to, let c):
                guard let from = last else { return }
                curve { t in
                    let u: CGFloat = 1 - t
                    return blend([(u * u, from), (2 * u * t, c), (t * t, to)])
                }
            case .curve(let to, let c1, let c2):
                guard let from = last else { return }
                curve { t in
                    let u: CGFloat = 1 - t
                    let uu: CGFloat = u * u, tt: CGFloat = t * t
                    return blend([(uu * u, from), (3 * uu * t, c1), (3 * u * tt, c2), (tt * t, to)])
                }
            case .closeSubpath:
                break
            }
        }
        return points
    }
}

/// Bursts of cubes behind the content, for the first five minutes of the year.
struct CubeFireworks: View {
    var body: some View {
        // Asked once a second; frames are drawn only for those five minutes.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if case .arrived = Season.clock(Season.now(context.date)) { bursts }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var bursts: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let now = Season.now(context.date)
            Canvas(rendersAsynchronously: true) { gc, size in
                let t = now.timeIntervalSinceReferenceDate
                // A new burst every 0.7 s, each alive for 1.8 s.
                let latest = Int(t / 0.7)
                for burst in (latest - 2)...latest {
                    draw(burst, age: t - Double(burst) * 0.7, in: size, context: gc)
                }
            }
        }
    }

    private func draw(_ burst: Int, age: Double, in size: CGSize, context: GraphicsContext) {
        guard age < 1.8 else { return }
        let seed: Int = burst % 9973
        let centerX: Double = Double(size.width) * (0.1 + 0.8 * scatter(seed, 5))
        let centerY: Double = Double(size.height) * (0.2 + 0.4 * scatter(seed, 6))
        let spread: Double = 1 - exp(-3.2 * age)
        let reach: Double = (70 + 50 * scatter(seed, 7)) * spread
        let tones: [Color] = [Cubes.top, Color(red: 1, green: 0.76, blue: 0.36), Color(white: 0.95)]
        let left: Double = 1 - age / 1.8
        let color: Color = tones[abs(burst) % tones.count].opacity(0.75 * pow(left, 1.3))
        let side: Double = 4.2 * left + 0.6
        let drop: Double = 26 * age * age
        for spark in 0..<44 {
            let angle: Double = Double(spark) / 44 * 2 * Double.pi
            let far: Double = reach * (0.45 + 0.55 * scatter(spark, burst % 97))
            let x: Double = centerX + cos(angle) * far - side / 2
            let y: Double = centerY + sin(angle) * far + drop - side / 2
            context.fill(Path(CGRect(x: x, y: y, width: side, height: side)), with: .color(color))
        }
    }
}

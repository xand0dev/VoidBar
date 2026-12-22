import SwiftUI

// The New Year look, made of the same cubes as the clock: snow that falls
// behind the panel's content, a string of lights along its edge, and, for the
// first minutes of the year, fireworks. All of it is drawn from the time
// alone, runs only while the panel is open, and stands still when animations
// are off.

/// A repeatable value in 0..<1 for a numbered particle.
private func scatter(_ index: Int, _ salt: Int) -> Double {
    let x = sin(Double(index) * 127.1 + Double(salt) * 311.7) * 43758.5453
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
                for index in 0..<count {
                    let near = scatter(index, 1)
                    let fall = (scatter(index, 2) + t * (0.035 + near * 0.05)).truncatingRemainder(dividingBy: 1)
                    let sway = sin(t * (0.4 + near * 0.5) + Double(index)) * 7
                    let side = 1.4 + near * 2.4
                    let x = scatter(index, 3) * size.width + sway
                    let y = fall * (size.height + 8) - 4
                    let alpha = (0.10 + near * 0.28) * min(1, max(0, fall - 0.12) / 0.25)
                    gc.fill(Path(CGRect(x: x, y: y, width: side, height: side)), with: .color(.white.opacity(alpha)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
                    let glow = 0.5 + 0.5 * sin(t * 2.1 + Double(index) * 1.9)
                    let color = Self.tones[index % Self.tones.count]
                    let inward = CGPoint(x: point.x + (size.width / 2 - point.x) * 0.008, y: point.y - (point.y > size.height - 6 ? 3 : 0))
                    let halo = CGRect(x: inward.x - 6, y: inward.y - 6, width: 12, height: 12)
                    gc.fill(Path(ellipseIn: halo), with: .radialGradient(
                        Gradient(colors: [color.opacity(0.42 * glow), .clear]),
                        center: inward, startRadius: 0, endRadius: 6))
                    gc.fill(Path(CGRect(x: inward.x - 1.8, y: inward.y - 1.8, width: 3.6, height: 3.6)),
                            with: .color(color.opacity(0.35 + 0.65 * glow)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
                points.append(CGPoint(x: start.x + (end.x - start.x) * at / length, y: start.y + (end.y - start.y) * at / length))
                at += spacing
            }
            carried = (carried + length).truncatingRemainder(dividingBy: spacing)
            last = end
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
                    let u = 1 - t
                    return CGPoint(x: u * u * from.x + 2 * u * t * c.x + t * t * to.x,
                                   y: u * u * from.y + 2 * u * t * c.y + t * t * to.y)
                }
            case .curve(let to, let c1, let c2):
                guard let from = last else { return }
                curve { t in
                    let u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    return CGPoint(x: a * from.x + b * c1.x + c * c2.x + d * to.x,
                                   y: a * from.y + b * c1.y + c * c2.y + d * to.y)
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
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let now = Season.now(context.date)
            Canvas(rendersAsynchronously: true) { gc, size in
                guard case .arrived = Season.clock(now) else { return }
                let t = now.timeIntervalSinceReferenceDate
                // A new burst every 0.7 s, each alive for 1.8 s.
                let latest = Int(t / 0.7)
                for burst in (latest - 2)...latest {
                    let age = t - Double(burst) * 0.7
                    guard age < 1.8 else { continue }
                    let center = CGPoint(x: size.width * (0.1 + 0.8 * scatter(burst % 9973, 5)),
                                         y: size.height * (0.2 + 0.4 * scatter(burst % 9973, 6)))
                    let reach = (70 + 50 * scatter(burst % 9973, 7)) * (1 - exp(-3.2 * age))
                    let color = [Cubes.top, Color(red: 1, green: 0.76, blue: 0.36), Color(white: 0.95)][abs(burst) % 3]
                    for spark in 0..<44 {
                        let angle = Double(spark) / 44 * 2 * .pi
                        let far = reach * (0.45 + 0.55 * scatter(spark, burst % 97))
                        let side = 4.2 * (1 - age / 1.8) + 0.6
                        let rect = CGRect(x: center.x + cos(angle) * far - side / 2,
                                          y: center.y + sin(angle) * far + 26 * age * age - side / 2, width: side, height: side)
                        gc.fill(Path(rect), with: .color(color.opacity(0.75 * pow(1 - age / 1.8, 1.3))))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

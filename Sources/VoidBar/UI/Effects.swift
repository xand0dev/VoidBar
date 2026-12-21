import SwiftUI
import CoreImage

// MARK: - Aurora

/// Slowly drifting light at the bottom of the open panel, in the colours of
/// whatever the panel is showing. It fades to pure black towards the top, so
/// the panel still reads as part of the notch where it meets the display.
struct Aurora: View {
    let colors: [Color]
    var intensity: Double = 0.5

    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                blob(colors[safe: 0] ?? Theme.accent, diameter: w * 0.62)
                    .offset(x: drift ? -w * 0.22 : -w * 0.34, y: drift ? h * 0.30 : h * 0.42)
                blob(colors[safe: 1] ?? Theme.accentDeep, diameter: w * 0.55)
                    .offset(x: drift ? w * 0.30 : w * 0.16, y: drift ? h * 0.46 : h * 0.34)
                blob(colors[safe: 2] ?? Theme.accent, diameter: w * 0.45)
                    .offset(x: drift ? w * 0.02 : w * 0.10, y: drift ? h * 0.52 : h * 0.60)
            }
            .frame(width: w, height: h)
        }
        .opacity(intensity)
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .clear, location: 0.18),
                    .init(color: .black, location: 0.7),
                    .init(color: .black, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .animation(.easeInOut(duration: 1.2), value: colors)
        .onAppear {
            guard Theme.palette.animations else { return }
            withAnimation(.easeInOut(duration: 7).repeatForever(autoreverses: true)) { drift = true }
        }
        .allowsHitTesting(false)
    }

    private func blob(_ color: Color, diameter: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [color.opacity(0.9), color.opacity(0.35), .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: diameter / 2
                )
            )
            .frame(width: diameter, height: diameter)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

// MARK: - Edge light

/// A band of light that runs once along the panel's edge as it opens.
struct EdgeSweep<S: Shape>: View {
    let shape: S
    @State private var progress: CGFloat = -0.3

    var body: some View {
        shape
            .stroke(Color.white.opacity(0.85), lineWidth: 1.5)
            .mask(
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, .white, .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: geo.size.width * 0.35)
                    .offset(x: geo.size.width * progress)
                }
            )
            .onAppear {
                withAnimation(.easeOut(duration: 1.1).delay(0.08)) { progress = 1.05 }
            }
            .allowsHitTesting(false)
    }
}

// MARK: - Reveal

/// Arrives with a short spring: fades in, rises, and settles to full size.
/// Staggering the delay across siblings turns an opening into a cascade.
struct Reveal: ViewModifier {
    let delay: Double
    var dx: CGFloat = 0
    var dy: CGFloat = 10

    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.94)
            .offset(x: shown ? 0 : dx, y: shown ? 0 : dy)
            .onAppear {
                guard Theme.palette.animations else { shown = true; return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.78).delay(delay)) { shown = true }
            }
    }
}

extension View {
    func reveal(delay: Double, dx: CGFloat = 0, dy: CGFloat = 10) -> some View {
        modifier(Reveal(delay: delay, dx: dx, dy: dy))
    }
}

// MARK: - Artwork colour

/// Average colour of a cover, brightened a little so dark artwork still gives
/// off some light.
enum ArtworkTint {
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    static func average(_ image: NSImage) -> Color? {
        hsb(image).map { Color(hue: $0.h, saturation: $0.s, brightness: $0.b) }
    }

    /// The cover's colour and two neighbours on the colour wheel, for the aurora.
    static func palette(_ image: NSImage) -> [Color]? {
        guard let base = hsb(image) else { return nil }
        func shifted(_ amount: Double, brightness: Double) -> Color {
            var hue = base.h + amount
            if hue < 0 { hue += 1 }
            if hue > 1 { hue -= 1 }
            return Color(hue: hue, saturation: max(0.45, base.s), brightness: brightness)
        }
        return [
            Color(hue: base.h, saturation: max(0.45, base.s), brightness: base.b),
            shifted(0.09, brightness: min(1, base.b + 0.1)),
            shifted(-0.08, brightness: base.b * 0.85),
        ]
    }

    private static func hsb(_ image: NSImage) -> (h: Double, s: Double, b: Double)? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let input = CIImage(cgImage: cgImage)
        guard let filter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: input,
            kCIInputExtentKey: CIVector(cgRect: input.extent),
        ]), let output = filter.outputImage else { return nil }

        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(
            output,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )
        let color = NSColor(
            red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255, alpha: 1
        )
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        color.usingColorSpace(.deviceRGB)?.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return (Double(hue), min(1, Double(saturation) * 1.2), max(0.55, Double(brightness)))
    }
}

// MARK: - Dot field

/// The open panel's backdrop: a matrix of tiny lights, like the LED field of
/// an instrument cluster, with a slow wave of brightness travelling through
/// it in the colours of what the panel shows. Nothing is blurred — every dot
/// is a crisp point — and it fades to pure black at the top, where the panel
/// meets the notch.
struct DotField: View {
    let colors: [Color]
    var intensity: Double = 1
    /// Off with Reduce Motion or the app's own animation switch: the field
    /// then stands still at its calm middle state.
    var animated: Bool = true

    private let pitch: CGFloat = 7

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animated)) { context in
            let t = animated ? context.date.timeIntervalSinceReferenceDate : 0
            Canvas(rendersAsynchronously: true) { gc, size in
                let cols = Int(size.width / pitch) + 1
                let rows = Int(size.height / pitch) + 1
                let resolved = colors.isEmpty ? [Theme.accent] : colors
                for row in 0..<rows {
                    let y = CGFloat(row) * pitch + pitch / 2
                    let fy = Double(y / size.height)
                    // Dark at the top, where the panel is part of the notch.
                    let rise = max(0, (fy - 0.12) / 0.88)
                    guard rise > 0 else { continue }
                    for col in 0..<cols {
                        let x = CGFloat(col) * pitch + pitch / 2
                        let fx = Double(x / size.width)
                        // Two slow waves crossing; their sum lights the dots.
                        let wave = 0.5 + 0.5 * sin(fx * 7.0 - t * 0.55 + sin(fy * 3.0 + t * 0.3) * 1.6)
                        let swell = 0.5 + 0.5 * sin(fx * 2.3 + fy * 4.1 + t * 0.21)
                        let level = pow(wave * 0.65 + swell * 0.35, 2.2) * rise * rise
                        guard level > 0.02 else { continue }
                        let index = min(resolved.count - 1, Int(fx * Double(resolved.count)))
                        let radius = 0.55 + level * 0.75
                        gc.fill(
                            Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                            with: .color(resolved[index].opacity(min(1, level * 0.9 * intensity)))
                        )
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 1.2), value: colors)
    }
}

// MARK: - Rim light

/// The open panel's edge, lit like machined metal: a thin highlight that
/// brightens where the pointer is, so the slab seems to catch the light.
struct RimLight<S: Shape>: View {
    let shape: S
    /// The pointer's horizontal position over the panel, 0…1.
    var focus: CGFloat

    var body: some View {
        shape
            .stroke(
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.05), location: 0),
                        .init(color: .white.opacity(0.05), location: max(0, focus - 0.3)),
                        .init(color: .white.opacity(0.34), location: focus),
                        .init(color: .white.opacity(0.05), location: min(1, focus + 0.3)),
                        .init(color: .white.opacity(0.05), location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                lineWidth: 1
            )
            .animation(.easeOut(duration: 0.35), value: focus)
            .allowsHitTesting(false)
    }
}

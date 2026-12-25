import AppKit
import SwiftUI

// Motion that never stops, for the folded notch. SwiftUI redraws the whole view
// tree in this process for every frame of an endless animation, which kept the
// app at a tenth of a core around the clock. A Core Animation layer is handed to
// the window server once and moves there on its own.

/// A symbol that turns slowly, or breathes to ask for attention.
struct MovingSymbol: NSViewRepresentable {
    enum Motion { case turning, breathing }

    let name: String
    let color: Color
    let size: CGFloat
    let motion: Motion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> SymbolLayerView { SymbolLayerView() }

    func updateNSView(_ view: SymbolLayerView, context: Context) {
        view.show(name, color: NSColor(color), size: size, motion: reduceMotion ? nil : motion)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SymbolLayerView, context: Context) -> CGSize? {
        CGSize(width: size + 6, height: size + 6)
    }
}

/// Three bars that breathe while something is playing — a glanceable "live"
/// marker next to the source name.
struct EqualizerBars: NSViewRepresentable {
    var isAnimating: Bool
    var tint: Color = Theme.tertiary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> BarsLayerView { BarsLayerView() }

    func updateNSView(_ view: BarsLayerView, context: Context) {
        view.show(color: NSColor(tint), moving: isAnimating && !reduceMotion)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: BarsLayerView, context: Context) -> CGSize? {
        BarsLayerView.size
    }
}

/// A view whose layers loop. Core Animation drops running animations when the
/// view leaves its window, so they are added again on the way back in.
class LoopingLayerView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { animate() }
    }

    func animate() {}

    static func loop(_ animation: CAAnimation, over duration: CFTimeInterval, returning: Bool) -> CAAnimation {
        animation.duration = duration
        animation.autoreverses = returning
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        // Small and slow: more frames would cost battery and show nothing.
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 24)
        return animation
    }

    /// Changes without the quarter-second fade layers add on their own.
    func immediately(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

final class SymbolLayerView: LoopingLayerView {
    private let glyph = CALayer()
    private var shown: (name: String, color: NSColor, size: CGFloat)?
    private var motion: MovingSymbol.Motion?

    override init(frame: NSRect) {
        super.init(frame: frame)
        glyph.contentsGravity = .center
        layer?.addSublayer(glyph)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ name: String, color: NSColor, size: CGFloat, motion: MovingSymbol.Motion?) {
        if shown?.name != name || shown?.color != color || shown?.size != size {
            shown = (name, color, size)
            draw()
        }
        guard motion != self.motion else { return }
        self.motion = motion
        animate()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        draw()
    }

    private func draw() {
        guard let shown else { return }
        let configuration = NSImage.SymbolConfiguration(pointSize: shown.size, weight: .semibold)
            .applying(.init(paletteColors: [shown.color]))
        let image = NSImage(systemSymbolName: shown.name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        let scale = window?.backingScaleFactor ?? 2
        immediately {
            glyph.contentsScale = scale
            glyph.contents = image?.layerContents(forContentsScale: scale)
        }
    }

    override func layout() {
        super.layout()
        immediately {
            glyph.bounds = bounds
            glyph.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }

    override func animate() {
        glyph.removeAllAnimations()
        switch motion {
        case .turning:
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0
            turn.toValue = -2 * Double.pi
            glyph.add(Self.loop(turn, over: 6, returning: false), forKey: "turn")
        case .breathing:
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.9
            grow.toValue = 1.12
            grow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            glyph.add(Self.loop(grow, over: 0.8, returning: true), forKey: "grow")
            let glow = CABasicAnimation(keyPath: "opacity")
            glow.fromValue = 0.7
            glow.toValue = 1
            glow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            glyph.add(Self.loop(glow, over: 0.8, returning: true), forKey: "glow")
        case nil:
            break
        }
    }
}

final class BarsLayerView: LoopingLayerView {
    static let size = CGSize(width: 10, height: 10)
    private static let low: [CGFloat] = [4, 7, 5]
    private static let high: [CGFloat] = [10, 3, 8]

    private let bars = (0..<3).map { _ in CALayer() }
    private var moving = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        for (index, bar) in bars.enumerated() {
            bar.cornerRadius = 1
            bar.anchorPoint = CGPoint(x: 0, y: 0)
            bar.bounds = CGRect(x: 0, y: 0, width: 2, height: Self.low[index])
            bar.position = CGPoint(x: CGFloat(index) * 4, y: 0)
            layer?.addSublayer(bar)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(color: NSColor, moving: Bool) {
        immediately { bars.forEach { $0.backgroundColor = color.cgColor } }
        guard moving != self.moving else { return }
        self.moving = moving
        animate()
    }

    override func animate() {
        for (index, bar) in bars.enumerated() {
            bar.removeAllAnimations()
            guard moving else { continue }
            let height = CABasicAnimation(keyPath: "bounds.size.height")
            height.fromValue = Self.low[index]
            height.toValue = Self.high[index]
            height.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            // Negative offset: every bar is already somewhere in its stride.
            height.timeOffset = Double(index) * 0.12
            bar.add(Self.loop(height, over: 0.44, returning: true), forKey: "height")
        }
    }
}

#!/usr/bin/env swift
// Renders Resources/AppIcon.icns from code — no design tool in the loop.
// Usage: swift Scripts/make-icon.swift <output.icns> [icon.png] [icon-small.png]
// The PNGs are for the website and the README; the small one is the simplified drawing.
import AppKit

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("VoidBar.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func draw(size s: CGFloat, simple: Bool = false) -> NSBitmapImageRep {
    let px = Int(s)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let k = s / 1024  // everything below is authored on a 1024 canvas

    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: k, y: -k)  // y runs down from here on

    func rgb(_ hex: Int) -> CGColor {
        CGColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    func fill(_ points: [(CGFloat, CGFloat)], _ color: Int) {
        ctx.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        ctx.closePath()
        ctx.setFillColor(rgb(color))
        ctx.fillPath()
    }
    // An isometric cube: top, left and right face around its middle.
    func cube(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ top: Int, _ left: Int, _ right: Int) {
        let h = a / 2, w = a * 0.866
        fill([(x, y - a), (x + w, y - h), (x + w, y + h), (x, y + a), (x - w, y + h), (x - w, y - h)], left)
        fill([(x, y), (x + w, y - h), (x + w, y + h), (x, y + a)], right)
        fill([(x, y - a), (x + w, y - h), (x, y), (x - w, y - h)], top)
    }

    // Rounded-square body, macOS proportions.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    ctx.addPath(CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil))
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [rgb(0xFF4034), rgb(0xC40D18)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])

    // The notch itself, hanging from the top edge with its flared shoulders.
    let half: CGFloat = 150, bottom: CGFloat = 196, r: CGFloat = 42, flare: CGFloat = 32
    let notch = CGMutablePath()
    notch.move(to: CGPoint(x: 512 - half - flare, y: 100))
    notch.addQuadCurve(to: CGPoint(x: 512 - half, y: 100 + flare), control: CGPoint(x: 512 - half, y: 100))
    notch.addLine(to: CGPoint(x: 512 - half, y: bottom - r))
    notch.addQuadCurve(to: CGPoint(x: 512 - half + r, y: bottom), control: CGPoint(x: 512 - half, y: bottom))
    notch.addLine(to: CGPoint(x: 512 + half - r, y: bottom))
    notch.addQuadCurve(to: CGPoint(x: 512 + half, y: bottom - r), control: CGPoint(x: 512 + half, y: bottom))
    notch.addLine(to: CGPoint(x: 512 + half, y: 100 + flare))
    notch.addQuadCurve(to: CGPoint(x: 512 + half + flare, y: 100), control: CGPoint(x: 512 + half, y: 100))
    notch.closeSubpath()
    ctx.addPath(notch)
    ctx.setFillColor(rgb(0x000000))
    ctx.fillPath()

    let cy: CGFloat = 552
    if simple || s <= 32 {
        // Sixteen cubes turn to dust down here: one stepped lens and a white cube.
        fill([(130, cy), (330, cy - 232), (694, cy - 232), (894, cy), (694, cy + 232), (330, cy + 232)], 0x140305)
        cube(512, cy, 172, 0xFFFFFF, 0xECE5D9, 0xAAA092)
    } else {
        // The eye: a ring of black cubes around a white one.
        let a: CGFloat = 57, w = a * 1.732
        let rows: [(CGFloat, [CGFloat])] = [
            (-2, [-1, 0, 1]), (-1, [-2.5, -1.5, 1.5, 2.5]), (0, [-3, 3]), (1, [-2.5, -1.5, 1.5, 2.5]), (2, [-1, 0, 1])
        ]
        for (row, xs) in rows {
            for x in xs {
                cube(512 + x * w, cy + row * 1.5 * a, a * 0.97, 0x3A080D, 0x1C0406, 0x0A0203)
            }
            if row == 0 { cube(512, cy, a * 1.75, 0xFFFFFF, 0xECE5D9, 0xAAA092) }
        }
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.retagging(with: .sRGB) ?? rep
}

for (size, name) in [
    (16, "icon_16x16"), (32, "icon_16x16@2x"), (32, "icon_32x32"), (64, "icon_32x32@2x"),
    (128, "icon_128x128"), (256, "icon_128x128@2x"), (256, "icon_256x256"), (512, "icon_256x256@2x"),
    (512, "icon_512x512"), (1024, "icon_512x512@2x")
] {
    let data = draw(size: CGFloat(size)).representation(using: .png, properties: [:])!
    try data.write(to: iconset.appendingPathComponent("\(name).png"))
}

for (index, size, simple) in [(2, 512, false), (3, 96, true)] where CommandLine.arguments.count > index {
    let data = draw(size: CGFloat(size), simple: simple).representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: CommandLine.arguments[index]))
}

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", outPath]
try task.run()
task.waitUntilExit()
print(task.terminationStatus == 0 ? "wrote \(outPath)" : "iconutil failed")

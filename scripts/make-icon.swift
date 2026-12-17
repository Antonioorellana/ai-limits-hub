// Draws the AI Limits Hub app icon: a quota gauge whose arc is split into the
// accent colors of the tracked AI services, with a needle and an AI sparkle.
//
// Usage: xcrun swift scripts/make-icon.swift <output.png>   (1024 x 1024)
import AppKit
import CoreGraphics

let size: CGFloat = 1024
let outPath = CommandLine.arguments.dropFirst().first ?? "AppIcon.png"

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(
    data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fatalError("no context") }

// MARK: Body (macOS icon grid: 824 pt square, 100 pt margin)
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0, 0, 0, 0.45))
ctx.addPath(bodyPath)
ctx.setFillColor(rgb(0.07, 0.08, 0.13))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()
let bg = CGGradient(colorsSpace: space, colors: [
    rgb(0.16, 0.18, 0.30), rgb(0.07, 0.08, 0.14), rgb(0.03, 0.03, 0.06)
] as CFArray, locations: [0, 0.55, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
// Soft glow behind the gauge
let glow = CGGradient(colorsSpace: space, colors: [
    rgb(0.38, 0.45, 0.98, 0.35), rgb(0.38, 0.45, 0.98, 0)
] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 470), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 470), endRadius: 400, options: [])
ctx.restoreGState()

// Thin highlight on the body edge
ctx.addPath(bodyPath)
ctx.setStrokeColor(rgb(1, 1, 1, 0.10))
ctx.setLineWidth(4)
ctx.strokePath()

// MARK: Gauge
let center = CGPoint(x: 512, y: 440)
let radius: CGFloat = 270
let lineWidth: CGFloat = 64
let startDeg: CGFloat = 210   // left end (angles counter-clockwise from +x)
let endDeg: CGFloat = -30     // right end
let sweep = startDeg - endDeg // 240 degrees, drawn clockwise

func rad(_ d: CGFloat) -> CGFloat { d * .pi / 180 }

// Track
ctx.setLineCap(.round)
ctx.setLineWidth(lineWidth)
ctx.setStrokeColor(rgb(1, 1, 1, 0.09))
ctx.addArc(center: center, radius: radius, startAngle: rad(startDeg), endAngle: rad(endDeg), clockwise: true)
ctx.strokePath()

// Segments in the services' accent colors (Antigravity, Claude, Codex, Gemini)
let segments: [CGColor] = [
    rgb(0.38, 0.45, 0.98),
    rgb(0.88, 0.48, 0.34),
    rgb(0.10, 0.72, 0.54),
    rgb(0.24, 0.56, 0.98),
]
let filled: CGFloat = 0.72    // portion of the arc that is "used"
let gap: CGFloat = 7          // degrees between segments
let segSweep = sweep * filled / CGFloat(segments.count)
ctx.setLineCap(.butt)
for (i, color) in segments.enumerated() {
    let a0 = startDeg - CGFloat(i) * segSweep - (i == 0 ? 0 : gap / 2)
    let a1 = startDeg - CGFloat(i + 1) * segSweep + (i == segments.count - 1 ? 0 : gap / 2)
    ctx.setStrokeColor(color)
    ctx.addArc(center: center, radius: radius, startAngle: rad(a0), endAngle: rad(a1), clockwise: true)
    ctx.strokePath()
}
// Rounded cap at the start of the filled arc
ctx.setFillColor(segments[0])
let capStart = CGPoint(x: center.x + radius * cos(rad(startDeg)), y: center.y + radius * sin(rad(startDeg)))
ctx.fillEllipse(in: CGRect(x: capStart.x - lineWidth / 2, y: capStart.y - lineWidth / 2, width: lineWidth, height: lineWidth))

// Tick marks inside the arc
ctx.setLineCap(.round)
for i in 0...8 {
    let a = rad(startDeg - sweep * CGFloat(i) / 8)
    let r0 = radius - lineWidth / 2 - 34
    let r1 = r0 - (i % 2 == 0 ? 34 : 20)
    ctx.setStrokeColor(rgb(1, 1, 1, i % 2 == 0 ? 0.55 : 0.30))
    ctx.setLineWidth(i % 2 == 0 ? 10 : 7)
    ctx.move(to: CGPoint(x: center.x + r0 * cos(a), y: center.y + r0 * sin(a)))
    ctx.addLine(to: CGPoint(x: center.x + r1 * cos(a), y: center.y + r1 * sin(a)))
    ctx.strokePath()
}

// Needle pointing at the filled level
let needleAngle = rad(startDeg - sweep * filled)
let needleLen = radius - lineWidth / 2 - 20
let tip = CGPoint(x: center.x + needleLen * cos(needleAngle), y: center.y + needleLen * sin(needleAngle))
let perp = needleAngle + .pi / 2
let baseHalf: CGFloat = 20
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: rgb(0, 0, 0, 0.5))
ctx.move(to: tip)
ctx.addLine(to: CGPoint(x: center.x + baseHalf * cos(perp), y: center.y + baseHalf * sin(perp)))
ctx.addLine(to: CGPoint(x: center.x - baseHalf * cos(perp), y: center.y - baseHalf * sin(perp)))
ctx.closePath()
ctx.setFillColor(rgb(0.97, 0.97, 1.0))
ctx.fillPath()
ctx.restoreGState()

// Hub
let hubR: CGFloat = 58
ctx.setFillColor(rgb(0.97, 0.97, 1.0))
ctx.fillEllipse(in: CGRect(x: center.x - hubR, y: center.y - hubR, width: hubR * 2, height: hubR * 2))
ctx.setFillColor(rgb(0.09, 0.10, 0.17))
let innerR: CGFloat = 44
ctx.fillEllipse(in: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2))

// AI sparkle (four-pointed star) inside the hub
func sparkle(at c: CGPoint, radius r: CGFloat, waist w: CGFloat) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: c.x, y: c.y + r))
    p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + w, y: c.y + w))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x + w, y: c.y - w))
    p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - w, y: c.y - w))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x - w, y: c.y + w))
    p.closeSubpath()
    return p
}
ctx.saveGState()
ctx.addPath(sparkle(at: center, radius: 34, waist: 7))
ctx.clip()
let spark = CGGradient(colorsSpace: space, colors: [
    rgb(0.96, 0.65, 0.22), rgb(0.88, 0.48, 0.34)
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(spark, start: CGPoint(x: center.x, y: center.y + 34), end: CGPoint(x: center.x, y: center.y - 34), options: [])
ctx.restoreGState()

// Small companion sparkle, upper right
ctx.addPath(sparkle(at: CGPoint(x: 742, y: 760), radius: 46, waist: 9))
ctx.setFillColor(rgb(1, 1, 1, 0.92))
ctx.fillPath()
ctx.addPath(sparkle(at: CGPoint(x: 816, y: 690), radius: 22, waist: 5))
ctx.setFillColor(rgb(1, 1, 1, 0.55))
ctx.fillPath()

// Reset-countdown pill under the gauge
let pill = CGRect(x: 512 - 150, y: 210, width: 300, height: 64)
ctx.addPath(CGPath(roundedRect: pill, cornerWidth: 32, cornerHeight: 32, transform: nil))
ctx.setFillColor(rgb(1, 1, 1, 0.10))
ctx.fillPath()
for (i, color) in segments.enumerated() {
    let dot: CGFloat = 26
    let x = pill.minX + 48 + CGFloat(i) * 68
    ctx.setFillColor(color)
    ctx.fillEllipse(in: CGRect(x: x - dot / 2, y: pill.midY - dot / 2, width: dot, height: dot))
}

guard let image = ctx.makeImage() else { fatalError("no image") }
let rep = NSBitmapImageRep(cgImage: image)
guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("no png") }
try! png.write(to: URL(fileURLWithPath: outPath))
print("Icon written to \(outPath)")

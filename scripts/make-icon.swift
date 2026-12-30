// Draws the app icon (2026-12-30, hand-drawn at the user's call): a screen
// on a near-black rounded square, traced in one cream marker line, the island
// hanging from its top edge filled flat grey, a disc and a bar in its ears. Run `make icon` to regenerate Resources/Ledge.icns;
// nothing there is hand-edited.
import AppKit

let size: CGFloat = 1024
let cream = CGColor(red: 0.98, green: 0.976, blue: 0.96, alpha: 1)

/// One smooth stroke through every point, as `Doodle.curve` has it.
func curve(_ points: [CGPoint], closed: Bool = false) -> CGPath {
    let n = points.count
    func at(_ i: Int) -> CGPoint { closed ? points[(i + n) % n] : points[min(max(i, 0), n - 1)] }
    let path = CGMutablePath()
    path.move(to: points[0])
    for i in 0..<(closed ? n : n - 1) {
        let p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2)
        path.addCurve(to: p2,
                      control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                      control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
    }
    if closed { path.closeSubpath() }
    return path
}

func points(_ flat: CGFloat...) -> [CGPoint] {
    stride(from: 0, to: flat.count, by: 2).map { CGPoint(x: flat[$0], y: flat[$0 + 1]) }
}

let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
    guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

    // The macOS icon grid: an 824pt square centred in 1024, corner ~185.
    let square = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squarePath = CGPath(roundedRect: square, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Shadow, like the system's own icons cast.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 30, color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(squarePath)
    ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.075, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squarePath)
    ctx.clip()
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(cream)
    ctx.setLineWidth(40)

    // The island first, so the screen's own line runs over its top edge.
    let island = curve(points(322, 312, 325, 414, 338, 468, 384, 493, 512, 499, 642, 491, 688, 465, 700, 412, 702, 308))
    ctx.addPath(island)
    ctx.setFillColor(CGColor(red: 0.36, green: 0.355, blue: 0.34, alpha: 1))
    ctx.fillPath()
    ctx.addPath(island)
    ctx.strokePath()

    // The screen: four bowed sides, round corners, none quite square.
    let screen = CGMutablePath()
    screen.move(to: CGPoint(x: 268, y: 314))
    screen.addQuadCurve(to: CGPoint(x: 758, y: 308), control: CGPoint(x: 512, y: 300))
    screen.addQuadCurve(to: CGPoint(x: 826, y: 378), control: CGPoint(x: 828, y: 306))
    screen.addQuadCurve(to: CGPoint(x: 822, y: 650), control: CGPoint(x: 816, y: 512))
    screen.addQuadCurve(to: CGPoint(x: 752, y: 720), control: CGPoint(x: 824, y: 722))
    screen.addQuadCurve(to: CGPoint(x: 270, y: 724), control: CGPoint(x: 512, y: 712))
    screen.addQuadCurve(to: CGPoint(x: 200, y: 654), control: CGPoint(x: 198, y: 726))
    screen.addQuadCurve(to: CGPoint(x: 198, y: 382), control: CGPoint(x: 208, y: 512))
    screen.addQuadCurve(to: CGPoint(x: 268, y: 314), control: CGPoint(x: 196, y: 312))
    screen.closeSubpath()
    ctx.addPath(screen)
    ctx.strokePath()

    // The ears: a glyph-sized disc left, a value-sized bar right, both solid.
    ctx.setFillColor(cream)
    ctx.addPath(curve(points(440, 405, 430, 429, 407, 437, 384, 426, 375, 403, 386, 380, 409, 372, 431, 382), closed: true))
    ctx.fillPath()
    ctx.setLineWidth(38)
    ctx.addPath(curve(points(552, 406, 594, 401, 636, 405)))
    ctx.strokePath()
    ctx.restoreGState()
    return true
}

let out = CommandLine.arguments.dropFirst().first ?? "icon-1024.png"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
image.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024))
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))

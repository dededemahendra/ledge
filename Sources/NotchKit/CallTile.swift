import AppKit

/// A service's stand-in icon (2026-10-22): its glyph in white on a rounded
/// tile of its colour, for a meeting service without a Mac app (Meet). No
/// third-party logo is bundled.
public enum CallTile {
    @MainActor
    public static func png(symbol: String, color: NSColor, side: CGFloat = 64) -> Data? {
        let pixels = Int(side)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let bounds = NSRect(x: 0, y: 0, width: side, height: side)
        color.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: side * 0.22, yRadius: side * 0.22).fill()
        if let doodle = Doodle.shown(symbol) {
            // Flipped: a drawing counts down from its top.
            let scale = side * 0.58 / Doodle.side, inset = side * 0.21
            let place = CGAffineTransform(a: scale, b: 0, c: 0, d: -scale, tx: inset, ty: side - inset)
            let canvas = context.cgContext
            canvas.setFillColor(NSColor.white.withAlphaComponent(doodle.wash).cgColor)
            canvas.addPath(doodle.fill.applying(place).cgPath)
            canvas.fillPath(using: .evenOdd)
            canvas.setStrokeColor(.white)
            canvas.setLineWidth(Doodle.lineWidth * scale * 1.3)
            canvas.setLineCap(.round)
            canvas.setLineJoin(.round)
            canvas.addPath(doodle.ink.applying(place).cgPath)
            canvas.strokePath()
            NSGraphicsContext.restoreGraphicsState()
            return rep.representation(using: .png, properties: [:])
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: side * 0.42, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        if let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) {
            let size = glyph.size
            glyph.draw(in: NSRect(x: (side - size.width) / 2, y: (side - size.height) / 2,
                                  width: size.width, height: size.height))
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}

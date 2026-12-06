import AppKit
import MediaService

/// The artwork for a `GenericStreamingCard`: the service's mark drawn here,
/// so the island ships no copied image file. Rendered once per service and
/// handed over as PNG, the same shape every other artwork takes.
enum StreamingMark {
    private static let size = 256

    static func pngData(for service: GenericStreamingCard.Service) -> Data? {
        switch service {
        case .netflix: return netflix
        }
    }

    private static let netflix: Data? = render { s in
        NSColor.black.setFill()
        NSRect(x: 0, y: 0, width: s, height: s).fill()

        // The mark is a red "N": two bars and a darker diagonal between them,
        // centred and about 60% of the canvas tall.
        let unit = s / 512
        let top = 406 * unit, bottom = 106 * unit
        let left = 161 * unit, right = 351 * unit, bar = 56 * unit

        let diagonal = NSBezierPath()
        diagonal.move(to: NSPoint(x: left, y: top))
        diagonal.line(to: NSPoint(x: left + bar, y: top))
        diagonal.line(to: NSPoint(x: right, y: bottom))
        diagonal.line(to: NSPoint(x: right - bar, y: bottom))
        diagonal.close()
        NSColor(srgbRed: 0.69, green: 0.02, blue: 0.06, alpha: 1).setFill()
        diagonal.fill()

        NSColor(srgbRed: 0.90, green: 0.04, blue: 0.08, alpha: 1).setFill()
        NSRect(x: left, y: bottom, width: bar, height: top - bottom).fill()
        NSRect(x: right - bar, y: bottom, width: bar, height: top - bottom).fill()
    }

    private static func render(_ draw: (CGFloat) -> Void) -> Data? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        draw(CGFloat(size))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}

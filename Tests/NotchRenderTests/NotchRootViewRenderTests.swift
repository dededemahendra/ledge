import Testing
import SwiftUI
import CoreGraphics
@testable import NotchKit

// MARK: - Headless pixel rendering
//
// `ImageRenderer` rasterises the real view tree synchronously, with no
// window, no screen, and no run loop. This is the only place in the whole
// suite that renders anything — everything else (the shape's path math, the
// controller's state machine, the metrics) is unit tested in isolation, and
// none of that would ever have caught either of the two defects this target
// exists to catch: content pinned at opacity 0 outside `.expanded`, and
// content composited 100+pt below the island because `.overlay` defaults to
// `.center` alignment against a `Shape` fill that occupies the whole canvas.
//
// Pixel attribution: `NotchRenderTestHook.contentColor` (internal to
// `NotchKit`, reachable here only via `@testable import`) repaints every
// content element — both ears and the detail row — a single solid colour
// instead of white. Classification below keys off which channel DOMINATES,
// not brightness: even the leading-ear dot, which is drawn at 28% opacity
// over the fully opaque black island fill and therefore composites down to a
// dim (not bright) pixel, still has red strictly greater than green and
// blue — a signature nothing made of black-on-transparent (the island fill
// and its antialiased edges are always exactly grayscale, R == G == B) can
// ever produce by accident. That's what makes this reliable without hand
// tuning a brightness threshold per element/opacity — and it means the real
// `NotchRootView.body` / `islandContent` / `ContentFade` / `.overlay` /
// `.clipShape` code all still runs unmodified; only the colour changes.

private let contentTestColor = Color(red: 1, green: 0, blue: 0)

/// A rendered frame, read back as a y-down, top-left-origin pixel buffer —
/// matching the coordinate convention every geometry test in this package
/// already assumes (see `NotchShapeTests.pathIsAlwaysWeldedToTheTopEdge`).
@MainActor
private struct RenderedImage {
    let width: Int
    let height: Int
    let scale: CGFloat
    private let bytesPerRow: Int
    private let data: [UInt8]

    init(_ controller: NotchController, scale: CGFloat = 2) {
        NotchRenderTestHook.contentColor = contentTestColor
        defer { NotchRenderTestHook.contentColor = nil }

        let renderer = ImageRenderer(content: NotchRootView(controller: controller))
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(
            width: NotchMetrics.canvasSize.width, height: NotchMetrics.canvasSize.height
        )
        guard let cgImage = renderer.cgImage else {
            fatalError("ImageRenderer produced no image — headless rendering is unavailable here")
        }

        self.scale = scale
        width = cgImage.width
        height = cgImage.height
        bytesPerRow = width * 4
        var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &buffer, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: bytesPerRow,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            fatalError("could not create a bitmap context to read pixels back")
        }
        // No manual flip here, deliberately: `CGContext.draw(_:in:)` already
        // places row 0 of `cgImage` (the top of the rendered SwiftUI canvas)
        // at row 0 of `buffer`, verified empirically against
        // `renderedIslandFillMatchesTheComputedShapePath` below — a flip
        // here would put the island at the bottom of every frame instead of
        // welded to the top, which is exactly what that self-check exists to
        // catch.
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        data = buffer
    }

    private struct Pixel { let r, g, b, a: UInt8 }

    private func pixel(atPixelX px: Int, pixelY py: Int) -> Pixel {
        let offset = py * bytesPerRow + px * 4
        return Pixel(r: data[offset], g: data[offset + 1], b: data[offset + 2], a: data[offset + 3])
    }

    /// A pixel painted (at any opacity, over any background) with
    /// `contentTestColor` — red strictly dominant over green and blue. Never
    /// true of the island's black fill or its antialiased edges, which are
    /// always exactly grayscale.
    private func isContent(_ p: Pixel) -> Bool {
        p.a > 10 && Int(p.r) - Int(max(p.g, p.b)) > 15
    }

    /// A pixel that is part of the island's own opaque black fill (or a
    /// solidly-black antialiased edge sample) — grayscale, dark, opaque.
    private func isIslandFill(_ p: Pixel) -> Bool {
        p.a > 200 && p.r < 40 && p.g < 40 && p.b < 40
    }

    /// Visits every pixel where blue dominates: an item's own colour in a
    /// test (pure blue), which the content colour (red) and the island's
    /// grey never make. For checking where that colour lands (2026-10-21).
    func forEachBluePixel(_ body: (_ point: CGPoint) -> Void) {
        for py in 0..<height {
            for px in 0..<width {
                let p = pixel(atPixelX: px, pixelY: py)
                if p.a > 10, Int(p.b) - Int(max(p.r, p.g)) > 15 {
                    body(CGPoint(x: CGFloat(px) / scale, y: CGFloat(py) / scale))
                }
            }
        }
    }

    /// Visits every content pixel with how strong its red is once the
    /// island's black is behind it: full for the content colour itself,
    /// lower for anything drawn at a reduced opacity.
    func forEachBrightness(_ body: (_ point: CGPoint, _ red: UInt8) -> Void) {
        for py in 0..<height {
            for px in 0..<width {
                let p = pixel(atPixelX: px, pixelY: py)
                if isContent(p) {
                    body(CGPoint(x: CGFloat(px) / scale, y: CGFloat(py) / scale), p.r)
                }
            }
        }
    }

    /// Visits every pixel in canvas-point coordinates (i.e. with `scale`
    /// divided back out). Always exhaustive — every assertion in this file
    /// needs the full scan, not just the first hit.
    func forEachPixel(_ body: (_ point: CGPoint, _ isContent: Bool, _ isIslandFill: Bool) -> Void) {
        for py in 0..<height {
            let y = CGFloat(py) / scale
            for px in 0..<width {
                let x = CGFloat(px) / scale
                let p = pixel(atPixelX: px, pixelY: py)
                body(CGPoint(x: x, y: y), isContent(p), isIslandFill(p))
            }
        }
    }
}

// MARK: - Shared fixture

private let testNotchRect = CGRect(x: 0, y: 0, width: 179, height: 32)

@MainActor
private func makeController() -> NotchController {
    NotchController(metrics: NotchMetrics(notchRect: testNotchRect))
}

private struct RenderCheck {
    let islandBounds: CGRect
    let holeRect: CGRect
    let hasContentInsideIsland: Bool
    let contentInsideNotchCount: Int
    let contentOutsideIslandCount: Int
}

@MainActor
private func renderAndClassify(_ controller: NotchController) -> RenderCheck {
    let canvas = CGRect(origin: .zero, size: NotchMetrics.canvasSize)
    let islandBounds = NotchShape(controller.parameters).path(in: canvas).boundingRect
    let hole = CGRect(
        x: canvas.midX - testNotchRect.width / 2, y: 0,
        width: testNotchRect.width, height: testNotchRect.height
    )

    let image = RenderedImage(controller)
    var hasContentInsideIsland = false
    var contentInsideNotchCount = 0
    var contentOutsideIslandCount = 0
    // A half-point tolerance absorbs sub-pixel antialiasing right at the
    // `.clipShape` boundary — utterly swamped by the 100+pt this is meant to
    // catch, so it cannot mask a real defect-2-shaped regression.
    let tolerantBounds = islandBounds.insetBy(dx: -0.5, dy: -0.5)
    image.forEachPixel { point, isContent, _ in
        guard isContent else { return }
        if tolerantBounds.contains(point) {
            hasContentInsideIsland = true
        } else {
            contentOutsideIslandCount += 1
        }
        if hole.contains(point) {
            contentInsideNotchCount += 1
        }
    }

    return RenderCheck(
        islandBounds: islandBounds, holeRect: hole,
        hasContentInsideIsland: hasContentInsideIsland,
        contentInsideNotchCount: contentInsideNotchCount,
        contentOutsideIslandCount: contentOutsideIslandCount
    )
}

// MARK: - The resting states named in the review

@MainActor
@Test func oneActivityContentRendersInsideTheIslandAndClearOfTheNotch() {
    let controller = makeController()
    // A generic activity (not hud/power/device, which each have their own
    // island now): the plain one-activity layout — dot left, value right.
    controller.setActivities(
        [.init(id: "notification", title: "Mail · 3 new", compactText: "3")], overflow: 0
    )
    #expect(controller.state == .activity)
    #expect(controller.parameters == controller.metrics.oneActivity)

    let result = renderAndClassify(controller)
    #expect(
        result.hasContentInsideIsland,
        """
        no content pixel found inside the island bounds \(result.islandBounds) \
        — this is defect 1 (opacity stuck at 0 outside .expanded)
        """
    )
    #expect(
        result.contentInsideNotchCount == 0,
        "\(result.contentInsideNotchCount) content pixel(s) drawn inside the notch rect \(result.holeRect)"
    )
    #expect(
        result.contentOutsideIslandCount == 0,
        """
        \(result.contentOutsideIslandCount) content pixel(s) drawn outside the island bounds \
        \(result.islandBounds) — this is defect 2 (.overlay defaulting to centre alignment)
        """
    )
}

@MainActor
@Test func expandedContentRendersInsideTheIslandAndClearOfTheNotch() {
    let controller = makeController()
    // The expanded panel is only ever the now-playing card (2026-09-29).
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    controller.click()
    #expect(controller.state == .expanded)
    #expect(controller.parameters == controller.metrics.expanded)

    let result = renderAndClassify(controller)
    #expect(
        result.hasContentInsideIsland,
        """
        no content pixel found inside the island bounds \(result.islandBounds) \
        — this is defect 1 (opacity stuck at 0 outside .expanded)
        """
    )
    #expect(
        result.contentInsideNotchCount == 0,
        "\(result.contentInsideNotchCount) content pixel(s) drawn inside the notch rect \(result.holeRect)"
    )
    #expect(
        result.contentOutsideIslandCount == 0,
        """
        \(result.contentOutsideIslandCount) content pixel(s) drawn outside the island bounds \
        \(result.islandBounds) — this is defect 2 (.overlay defaulting to centre alignment)
        """
    )
}

// MARK: - HUD symbol and bar (Task 5)

/// A lone HUD activity: `detailRow` is gated off at one-activity size (it
/// stays exactly notch-height), so the leading ear's `symbolName` glyph is
/// the ONLY new Task 5 surface reachable here — same reasoning that already
/// makes `compactText` load-bearing in the trailing ear at this size.
@MainActor
@Test func hudSymbolInLeadingEarRendersInsideTheIslandAndClearOfTheNotch() {
    let controller = makeController()
    controller.setActivities(
        [.init(id: "hud", title: "Sound", compactText: "62%", symbolName: "speaker.wave.2.fill")],
        overflow: 0
    )
    #expect(controller.state == .activity)
    #expect(controller.parameters == controller.metrics.oneActivity)

    let result = renderAndClassify(controller)
    #expect(
        result.hasContentInsideIsland,
        """
        no content pixel found inside the island bounds \(result.islandBounds) \
        — the symbolName glyph did not render
        """
    )
    #expect(
        result.contentInsideNotchCount == 0,
        "\(result.contentInsideNotchCount) content pixel(s) drawn inside the notch rect \(result.holeRect)"
    )
    #expect(
        result.contentOutsideIslandCount == 0,
        """
        \(result.contentOutsideIslandCount) content pixel(s) drawn outside the island bounds \
        \(result.islandBounds)
        """
    )
}

/// The realistic concurrent case (spec's HUD priority 100 outranks
/// power's 60): a leading HUD activity takes the island ALONE — glyph in
/// one ear, percentage in the other, no detail row — with the other
/// activity queued behind it.
@MainActor
@Test func hudSymbolAndBarAlongsideAnotherActivityRenderInsideTheIslandAndClearOfTheNotch() {
    let controller = makeController()
    controller.setActivities(
        [
            .init(id: "hud", title: "Sound", compactText: "62%",
                  symbolName: "speaker.wave.2.fill", barFill: 0.62),
            .init(id: "power", title: "Charging · 42%", compactText: "42%"),
        ],
        overflow: 0
    )
    #expect(controller.state == .activity)
    #expect(controller.parameters == controller.metrics.oneActivity)

    let result = renderAndClassify(controller)
    #expect(
        result.hasContentInsideIsland,
        "no content pixel found inside the island bounds \(result.islandBounds)"
    )
    #expect(
        result.contentInsideNotchCount == 0,
        "\(result.contentInsideNotchCount) content pixel(s) drawn inside the notch rect \(result.holeRect)"
    )
    #expect(
        result.contentOutsideIslandCount == 0,
        """
        \(result.contentOutsideIslandCount) content pixel(s) drawn outside the island bounds \
        \(result.islandBounds)
        """
    )
}

// MARK: - Media panel (Task 8)

/// One-activity size, media alone: the artwork placeholder in the leading
/// ear is the ONLY new Task 8 surface reachable here — same reasoning as
/// `hudSymbolInLeadingEarRendersInsideTheIslandAndClearOfTheNotch` above.
@MainActor
@Test func mediaArtworkInLeadingEarRendersInsideTheIslandAndClearOfTheNotch() {
    let controller = makeController()
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setMedia(
        MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200)
    )
    #expect(controller.state == .activity)
    #expect(controller.parameters == controller.metrics.oneActivity)

    let result = renderAndClassify(controller)
    #expect(
        result.hasContentInsideIsland,
        """
        no content pixel found inside the island bounds \(result.islandBounds) \
        — the artwork placeholder did not render
        """
    )
    #expect(
        result.contentInsideNotchCount == 0,
        "\(result.contentInsideNotchCount) content pixel(s) drawn inside the notch rect \(result.holeRect)"
    )
    #expect(
        result.contentOutsideIslandCount == 0,
        "\(result.contentOutsideIslandCount) content pixel(s) drawn outside the island bounds \(result.islandBounds)"
    )
}

/// The realistic concurrent case: a HUD activity (priority 100) with
/// `barFill` outranks media (priority 10) at one-activity size. This proves
/// two things at once — the Task 8 guard on `leadingEar`'s media branch
/// (`.first?.id == "media"`) correctly excludes media's artwork when it is
/// NOT the topmost activity, and the Task 8 `trailingEar` design change (a
/// solo `barFill` activity renders a bar, not `compactText`) stays inside
/// the island at exactly the size where `detailRow`'s own bar is gated off.
@MainActor
@Test func hudPercentInTrailingEarRendersInsideTheIslandAndClearOfTheNotchAtOneActivitySize() {
    let controller = makeController()
    controller.setActivities(
        [.init(id: "hud", title: "Sound", compactText: "62%", symbolName: "speaker.wave.2.fill", barFill: 0.62)],
        overflow: 0
    )
    controller.setMedia(
        MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200)
    )
    #expect(controller.state == .activity)
    #expect(controller.parameters == controller.metrics.oneActivity)

    let result = renderAndClassify(controller)
    #expect(
        result.hasContentInsideIsland,
        "no content pixel found inside the island bounds \(result.islandBounds)"
    )
    #expect(
        result.contentInsideNotchCount == 0,
        "\(result.contentInsideNotchCount) content pixel(s) drawn inside the notch rect \(result.holeRect)"
    )
    #expect(
        result.contentOutsideIslandCount == 0,
        "\(result.contentOutsideIslandCount) content pixel(s) drawn outside the island bounds \(result.islandBounds)"
    )
}

/// The expanded media panel: artwork, title, artist, scrub bar and controls,
/// all below the hole. Same shape as
/// `expandedContentRendersInsideTheIslandAndClearOfTheNotch`, but exercising
/// `MediaPanelView` specifically — that test's fixture never calls
/// `setMedia`, so it cannot catch a `MediaPanelView` defect on its own.
@MainActor
@Test func mediaPanelRendersInsideTheIslandAndClearOfTheNotchWhenExpanded() {
    let controller = makeController()
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setMedia(
        MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 30, duration: 200)
    )
    controller.click()
    #expect(controller.state == .expanded)
    #expect(controller.parameters == controller.metrics.expanded)

    let result = renderAndClassify(controller)
    #expect(
        result.hasContentInsideIsland,
        """
        no content pixel found inside the island bounds \(result.islandBounds) \
        — the media panel did not render
        """
    )
    #expect(
        result.contentInsideNotchCount == 0,
        "\(result.contentInsideNotchCount) content pixel(s) drawn inside the notch rect \(result.holeRect)"
    )
    #expect(
        result.contentOutsideIslandCount == 0,
        "\(result.contentOutsideIslandCount) content pixel(s) drawn outside the island bounds \(result.islandBounds)"
    )
}

/// Pins the media panel to its budget: a rendered/clipped pixel check
/// against the full island (the test
/// above) cannot see content silently truncated by `.clipShape` — measuring
/// `detailRow`'s own ideal (UNCLIPPED) height directly, via the same
/// `detailRowForTesting` seam, is what actually catches a panel that has
/// grown past its budget (`expanded.height - notchRect.height`), which would
/// clip away the play/pause row invisibly rather than fail loudly.
@MainActor
@Test func mediaPanelIdealHeightFitsTheExpandedBudget() {
    let controller = makeController()
    let longTitle = "A Fairly Long Now-Playing Song Title"
    controller.setActivities([.init(id: "media", title: longTitle, detail: "An Artist Name")], overflow: 0)
    controller.setMedia(
        MediaPresentation(
            title: longTitle, artist: "An Artist Name", artwork: nil,
            isPlaying: true, elapsed: 30, duration: 200
        )
    )
    controller.click()
    #expect(controller.state == .expanded)

    let budget = controller.metrics.expanded.height - controller.metrics.notchRect.height

    let renderer = ImageRenderer(content: NotchRootView(controller: controller).detailRowForTesting)
    renderer.scale = 2
    renderer.proposedSize = ProposedViewSize(width: controller.parameters.width, height: nil)
    guard let cgImage = renderer.cgImage else {
        fatalError("ImageRenderer produced no image for detailRowForTesting")
    }
    let idealHeight = CGFloat(cgImage.height) / renderer.scale

    #expect(
        idealHeight <= budget,
        """
        media panel's ideal height \(idealHeight)pt exceeds its \(budget)pt budget at expanded \
        size — content that doesn't fit is silently clipped downward by `.clipShape`, invisible \
        to a pixel-level check against the full island
        """
    )
}

// MARK: - Harness self-check

/// Validates the rendering + coordinate-flip pipeline above independently of
/// `NotchRenderTestHook`: the island's own opaque black fill should land at
/// the same bounding box `NotchShape`'s path math says it should — already
/// proven correct by `NotchShapeTests`. If this fails, the three tests above
/// are not trustworthy: the bug would be in this harness, not in
/// `NotchRootView`.
@MainActor
@Test func renderedIslandFillMatchesTheComputedShapePath() {
    let controller = makeController()
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    controller.click()   // expanded: the tallest, widest state — most margin for error

    let canvas = CGRect(origin: .zero, size: NotchMetrics.canvasSize)
    let expected = NotchShape(controller.parameters).path(in: canvas).boundingRect

    var minX = CGFloat.infinity, maxX = -CGFloat.infinity
    var minY = CGFloat.infinity, maxY = -CGFloat.infinity
    var sawAny = false
    RenderedImage(controller).forEachPixel { point, _, isIslandFill in
        guard isIslandFill else { return }
        sawAny = true
        minX = min(minX, point.x); maxX = max(maxX, point.x)
        minY = min(minY, point.y); maxY = max(maxY, point.y)
    }

    #expect(sawAny, "no black island-fill pixels found at all — rendering pipeline produced nothing")
    guard sawAny else { return }
    let renderedBounds = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    // Generous tolerance: antialiasing softens the outermost ring of pixels
    // below the opacity/brightness thresholds `isIslandFill` requires — most
    // visibly along the expanded state's wide, shallow concave fillet arcs,
    // measured at ~3.5pt at this scale/threshold.
    let tolerance: CGFloat = 5
    #expect(abs(renderedBounds.minX - expected.minX) < tolerance, "\(renderedBounds) vs \(expected)")
    #expect(abs(renderedBounds.maxX - expected.maxX) < tolerance, "\(renderedBounds) vs \(expected)")
    #expect(abs(renderedBounds.minY - expected.minY) < tolerance, "\(renderedBounds) vs \(expected)")
    #expect(abs(renderedBounds.maxY - expected.maxY) < tolerance, "\(renderedBounds) vs \(expected)")
}

// MARK: - Device artwork (2026-09-28)

/// A device activity carrying a product render: the image (painted in the
/// content test colour so the classifier can see it) must land in the
/// leading ear — inside the island, clear of the notch — at one-activity
/// size, where the ear is only 38pt wide and the render is scaled to 24pt
/// tall. Pins the `artwork`-over-`symbolName` branch of `leadingEar`.
@MainActor
@Test func deviceArtworkInLeadingEarRendersInsideTheIslandAndClearOfTheNotch() throws {
    // A 140x100 solid-red PNG — the same ~1.4:1 aspect as the system's
    // AirPods renders.
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 140, pixelsHigh: 100, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor(red: 1, green: 0, blue: 0, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: 140, height: 100).fill()
    NSGraphicsContext.restoreGraphicsState()
    let png = try #require(rep.representation(using: .png, properties: [:]))

    let controller = makeController()
    controller.setActivities(
        [.init(id: "device", title: "AirPods Pro", compactText: "87%", symbolName: "airpods.pro", artwork: png)],
        overflow: 0
    )
    #expect(controller.parameters == controller.metrics.oneActivity)

    let result = renderAndClassify(controller)
    #expect(result.hasContentInsideIsland, "the render did not draw")
    #expect(result.contentInsideNotchCount == 0,
            "\(result.contentInsideNotchCount) render pixel(s) inside the notch rect \(result.holeRect)")
    #expect(result.contentOutsideIslandCount == 0,
            "\(result.contentOutsideIslandCount) render pixel(s) outside the island bounds \(result.islandBounds)")
}

// MARK: - Lock screen (2026-09-28)

/// The display-only card (`MediaPanelView.displayOnly`, driven by
/// `NotchController.isLocked`) must render inside the island and clear of
/// the notch exactly like the interactive one — and, being one row
/// shorter, must measure strictly less ideal height than it, which is the
/// only cheap proof that the control row really is gone rather than
/// merely disabled.
@MainActor
@Test func lockedMediaPanelRendersInsideTheIslandWithoutItsControlRow() {
    func controller(locked: Bool) -> NotchController {
        let c = makeController()
        c.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
        c.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 30, duration: 200))
        c.click()
        if locked { c.setLocked(true) }   // a pinned card while locked is the display-only one
        return c
    }

    let locked = controller(locked: true)
    #expect(locked.state == .expanded)

    let result = renderAndClassify(locked)
    #expect(result.hasContentInsideIsland, "the display-only card did not render")
    #expect(result.contentInsideNotchCount == 0,
            "\(result.contentInsideNotchCount) content pixel(s) inside the notch rect \(result.holeRect)")
    #expect(result.contentOutsideIslandCount == 0,
            "\(result.contentOutsideIslandCount) content pixel(s) outside the island bounds \(result.islandBounds)")

    let lockedHeight = NSHostingView(rootView: NotchRootView(controller: locked).detailRowForTesting).fittingSize.height
    let interactiveHeight = NSHostingView(rootView: NotchRootView(controller: controller(locked: false)).detailRowForTesting).fittingSize.height
    #expect(lockedHeight < interactiveHeight,
            "display-only \(lockedHeight)pt should be shorter than interactive \(interactiveHeight)pt: the control row must be gone")
}

/// Device blip over music, the user's screenshot case: the island stays at
/// one-activity size with the artwork in the leading ear and the device's
/// glyph in the trailing one — both inside the island, clear of the notch.
@MainActor
@Test func deviceGlyphOverMusicRendersInTheTrailingEarInsideTheIsland() {
    let controller = makeController()
    controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    controller.setActivities(
        [.init(id: "device", title: "External Headphones", symbolName: "headphones"),
         .init(id: "media", title: "Song", detail: "Artist")],
        overflow: 0
    )
    #expect(controller.parameters == controller.metrics.oneActivity)

    let result = renderAndClassify(controller)
    #expect(result.hasContentInsideIsland, "neither the artwork placeholder nor the glyph rendered")
    #expect(result.contentInsideNotchCount == 0,
            "\(result.contentInsideNotchCount) content pixel(s) inside the notch rect \(result.holeRect)")
    #expect(result.contentOutsideIslandCount == 0,
            "\(result.contentOutsideIslandCount) content pixel(s) outside the island bounds \(result.islandBounds)")
}

/// Power at the one-activity island: bolt left, "95%" right, inside the
/// island and clear of the notch — alone and over music.
@MainActor
@Test func powerGlyphAndPercentRenderInsideTheIslandAndClearOfTheNotch() {
    for overMusic in [false, true] {
        let controller = makeController()
        var activities: [NotchController.ActivityDisplay] = [
            .init(id: "power", title: "Charging · 95% · 20 min to full", compactText: "95%", symbolName: "bolt.fill")
        ]
        if overMusic {
            controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
            activities.append(.init(id: "media", title: "Song", detail: "Artist"))
        }
        controller.setActivities(activities, overflow: 0)
        #expect(controller.parameters == controller.metrics.oneActivity)

        let result = renderAndClassify(controller)
        #expect(result.hasContentInsideIsland, "overMusic=\(overMusic): nothing rendered")
        #expect(result.contentInsideNotchCount == 0,
                "overMusic=\(overMusic): \(result.contentInsideNotchCount) content pixel(s) inside the notch rect")
        #expect(result.contentOutsideIslandCount == 0,
                "overMusic=\(overMusic): \(result.contentOutsideIslandCount) content pixel(s) outside the island")
    }
}

/// The output picker's list must fit the budget the island grows to for it
/// — exactly one row per output — and must actually be taller than the
/// closed card, proving the rows rendered.
@MainActor
@Test func outputPickerListFitsTheGrownBudgetAndAddsRows() {
    let metrics = NotchMetrics(notchRect: testNotchRect)
    let media = MediaPresentation(title: "A Fairly Long Now-Playing Song Title", artist: "An Artist Name", artwork: nil, isPlaying: true, elapsed: 30, duration: 200)
    let outputs = [
        OutputOption(id: "builtin", name: "MacBook Air Speakers", symbolName: "laptopcomputer", isCurrent: true),
        OutputOption(id: "bt-1", name: "Dede's AirPods Pro", symbolName: "airpods.pro", isCurrent: false),
        OutputOption(id: "ap-1", name: "Living Room", symbolName: "airplay.audio", isCurrent: false),
        OutputOption(id: "usb-1", name: "Studio Display Speakers", symbolName: "speaker.wave.2", isCurrent: false),
    ]
    let namespace = Namespace().wrappedValue

    func idealHeight(pickerOpen: Bool) -> CGFloat {
        let panel = MediaPanelView(
            media: media, reduceMotion: true, contentColor: .red,
            artworkNamespace: namespace, emit: { _ in }, outputs: outputs, outputPickerOpen: pickerOpen
        )
        let renderer = ImageRenderer(content: panel.frame(width: metrics.expanded.width))
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(width: metrics.expanded.width, height: nil)
        guard let image = renderer.cgImage else { fatalError("no image") }
        return CGFloat(image.height) / renderer.scale
    }

    let closed = idealHeight(pickerOpen: false)
    let open = idealHeight(pickerOpen: true)
    let closedBudget = metrics.expanded.height - metrics.notchRect.height
    let openBudget = metrics.expanded(outputRows: outputs.count).height - metrics.notchRect.height
    #expect(closed <= closedBudget)
    #expect(open <= openBudget, "open list: \(open)pt exceeds the grown \(openBudget)pt budget")
    #expect(open - closed >= CGFloat(outputs.count) * NotchMetrics.outputRowHeight - 1,
            "the list must add one row per output (\(open - closed)pt for \(outputs.count) rows)")
}

/// The song-change caption: artwork and bars in the (wider) ears, one text
/// line under the hole — inside the island, clear of the notch.
@MainActor
@Test func captionRowRendersUnderTheHoleInsideTheIsland() {
    let controller = makeController()
    controller.setMedia(MediaPresentation(title: "Tangerine Rays", artist: "Zedd, Bea Miller & Grey", artwork: nil, isPlaying: true, elapsed: 3, duration: 200))
    controller.setActivities([.init(id: "media", title: "Tangerine Rays", detail: "Zedd")], overflow: 0)
    controller.setCaption("Tangerine Rays · Zedd, Bea Miller & Grey")
    #expect(controller.parameters.height == controller.metrics.captioned.height && controller.parameters.width >= NotchMetrics.captionedMinimumWidth)

    let result = renderAndClassify(controller)
    #expect(result.hasContentInsideIsland, "the caption did not render")
    #expect(result.contentInsideNotchCount == 0,
            "\(result.contentInsideNotchCount) content pixel(s) inside the notch rect \(result.holeRect)")
    #expect(result.contentOutsideIslandCount == 0,
            "\(result.contentOutsideIslandCount) content pixel(s) outside the island bounds \(result.islandBounds)")
}

/// A Focus blip with a long name (2026-09-30): the island stretched to
/// fit the trailing text — everything still inside it, nothing in the
/// notch, the text not spilling past the ear.
@MainActor
@Test func aWideFocusBlipRendersInsideTheIslandAndClearOfTheNotch() {
    let controller = makeController()
    controller.setActivities(
        [.init(id: "focus", title: "Reduce Interruptions", compactText: "Reduce Interruptions", symbolName: "moon.fill")],
        overflow: 0
    )
    #expect(controller.parameters.width > controller.metrics.oneActivity.width)

    let result = renderAndClassify(controller)
    #expect(result.hasContentInsideIsland, "no content pixel inside \(result.islandBounds)")
    #expect(result.contentInsideNotchCount == 0, "\(result.contentInsideNotchCount) content pixel(s) inside the notch rect")
    #expect(result.contentOutsideIslandCount == 0, "\(result.contentOutsideIslandCount) content pixel(s) outside the island")
}

/// The calendar mode (2026-09-30): four rows and the dots, inside the
/// island, clear of the notch.
@MainActor
@Test func calendarModeRendersInsideTheIslandAndClearOfTheNotch() {
    let controller = makeController()
    controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setCalendarMode(CalendarModeData(
        now: Date(), calendar: Calendar.current, markedDays: [1, 15, 30],
        items: (1...3).map { UpcomingEvent(title: "Item \($0)", compactText: "\($0)h", caption: "Item \($0) · 1\($0):00", time: "1\($0):00", url: nil) }
    ))
    controller.setHovered(true)
    #expect(controller.swipe(.next) && controller.panel == .calendar)
    let result = renderAndClassify(controller)
    #expect(result.hasContentInsideIsland)
    #expect(result.contentInsideNotchCount == 0, "\(result.contentInsideNotchCount) content pixel(s) inside the notch rect")
    #expect(result.contentOutsideIslandCount == 0, "\(result.contentOutsideIslandCount) content pixel(s) outside the island")
}

// MARK: - The pill (2026-10-21)

private let pillHole = CGRect(x: 0, y: 0, width: 44, height: 32)

@MainActor
private func makePillController(reduceMotion: Bool = false) -> NotchController {
    NotchController(metrics: NotchMetrics(notchRect: pillHole, isVirtual: true), reduceMotion: reduceMotion)
}

@MainActor
private func openPillCard(_ c: NotchController) {
    c.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    c.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    c.click()
}

private struct PillCheck {
    var hasContent = false
    /// Content within 1.5 pt of the outline: what a glyph cut by a round
    /// end leaves behind.
    var contentAtTheEdgeCount = 0
    var contentOutsideCount = 0
    /// Content in the 44 pt middle of a compact pill.
    var contentInTheMiddleCount = 0
    /// Content in an open card's top band.
    var contentInTopBandCount = 0
    /// The box around every content pixel inside the outline.
    var contentBounds: CGRect = .null
}

@MainActor
private func renderPill(_ controller: NotchController) -> PillCheck {
    let canvas = CGRect(origin: .zero, size: NotchMetrics.canvasSize)
    let parameters = controller.parameters
    let path = NotchShape(parameters).path(in: canvas)
    let inset = parameters.topInset
    let middle = CGRect(x: canvas.midX - pillHole.width / 2, y: inset, width: pillHole.width, height: pillHole.height)
    let band = controller.state == .expanded
        ? CGRect(x: canvas.midX - parameters.width / 2, y: inset, width: parameters.width,
                 height: controller.metrics.cardTopBand(earsShowing: controller.earsShowAboveCard))
        : CGRect.null
    var check = PillCheck()
    RenderedImage(controller).forEachPixel { point, isContent, _ in
        guard isContent else { return }
        guard path.contains(point) else { check.contentOutsideCount += 1; return }
        check.hasContent = true
        check.contentBounds = check.contentBounds.union(CGRect(origin: point, size: CGSize(width: 1 / 2, height: 1 / 2)))
        let margin: CGFloat = 1.5
        let neighbours = [CGPoint(x: point.x - margin, y: point.y), CGPoint(x: point.x + margin, y: point.y),
                          CGPoint(x: point.x, y: point.y - margin), CGPoint(x: point.x, y: point.y + margin)]
        if !neighbours.allSatisfy({ path.contains($0) }) { check.contentAtTheEdgeCount += 1 }
        if controller.state != .expanded, middle.contains(point) { check.contentInTheMiddleCount += 1 }
        if band.contains(point) { check.contentInTopBandCount += 1 }
    }
    return check
}

@MainActor
@Test func pillVolumeBlipKeepsClearOfItsRoundEnds() {
    let c = makePillController()
    c.setActivities([.init(id: "hud", title: "Sound", compactText: "62%", symbolName: "speaker.wave.2.fill")], overflow: 0)
    #expect(c.parameters == c.metrics.oneActivity)
    let r = renderPill(c)
    #expect(r.hasContent, "the glyph and the percentage did not render")
    #expect(r.contentAtTheEdgeCount == 0, "\(r.contentAtTheEdgeCount) content pixel(s) cut by the pill's outline")
    #expect(r.contentOutsideCount == 0)
    #expect(r.contentInTheMiddleCount == 0)
    #expect(abs(r.contentBounds.midY - (NotchMetrics.pillTopInset + 16)) < 2, "content centred in the pill, not 4 pt high: \(r.contentBounds)")
}

@MainActor
@Test func pillNowPlayingKeepsClearOfItsRoundEnds() {
    let c = makePillController()
    c.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    c.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    #expect(c.state == .activity)
    let r = renderPill(c)
    #expect(r.hasContent, "the artwork placeholder did not render")
    #expect(r.contentAtTheEdgeCount == 0, "\(r.contentAtTheEdgeCount) content pixel(s) cut by the pill's outline")
    #expect(r.contentOutsideCount == 0)
    #expect(r.contentInTheMiddleCount == 0)
    #expect(abs(r.contentBounds.midY - (NotchMetrics.pillTopInset + 16)) < 2, "content centred in the pill, not 4 pt high: \(r.contentBounds)")
}

@MainActor
@Test func pillCardContentStartsBelowItsTwelvePointTop() {
    let c = makePillController()
    openPillCard(c)
    #expect(c.parameters.height == 148)
    let r = renderPill(c)
    #expect(r.hasContent)
    #expect(r.contentOutsideCount == 0)
    #expect(r.contentAtTheEdgeCount == 0)
    #expect(r.contentInTopBandCount == 0, "nothing in the 12 pt band above the card's content")
}

@MainActor
@Test func aBlipOverThePillCardShowsInItsGrownStrip() {
    let c = makePillController()
    openPillCard(c)
    c.setActivities([
        .init(id: "hud", title: "Sound", compactText: "62%", symbolName: "speaker.wave.2.fill"),
        .init(id: "media", title: "Song", detail: "Artist"),
    ], overflow: 0)
    #expect(c.parameters.height == 168)
    let r = renderPill(c)
    #expect(r.contentInTopBandCount > 0, "the blip's glyph and value sit in the strip")
    #expect(r.contentOutsideCount == 0)
    #expect(r.contentAtTheEdgeCount == 0)
}

@MainActor
@Test func pillRendersUnderReduceMotion() {
    let c = makePillController(reduceMotion: true)
    c.setActivities([.init(id: "hud", title: "Sound", compactText: "62%", symbolName: "speaker.wave.2.fill")], overflow: 0)
    let r = renderPill(c)
    #expect(r.hasContent)
    #expect(r.contentOutsideCount == 0)
    #expect(r.contentAtTheEdgeCount == 0)
}

/// The harness self-check, for the pill: the black fill lands where the
/// path says, 4 pt below the top.
@MainActor
@Test func renderedPillFillMatchesItsPath() {
    let c = makePillController()
    openPillCard(c)
    let canvas = CGRect(origin: .zero, size: NotchMetrics.canvasSize)
    let expected = NotchShape(c.parameters).path(in: canvas).boundingRect
    var minX = CGFloat.infinity, maxX = -CGFloat.infinity
    var minY = CGFloat.infinity, maxY = -CGFloat.infinity
    var sawAny = false
    RenderedImage(c).forEachPixel { point, _, isIslandFill in
        guard isIslandFill else { return }
        sawAny = true
        minX = min(minX, point.x); maxX = max(maxX, point.x)
        minY = min(minY, point.y); maxY = max(maxY, point.y)
    }
    #expect(sawAny, "no black island-fill pixels found at all")
    guard sawAny else { return }
    let tolerance: CGFloat = 3
    #expect(abs(minX - expected.minX) < tolerance, "\(minX) vs \(expected)")
    #expect(abs(maxX - expected.maxX) < tolerance, "\(maxX) vs \(expected)")
    #expect(abs(minY - 4) < tolerance, "the fill floats 4 pt below the top: \(minY)")
    #expect(abs(maxY - expected.maxY) < tolerance, "\(maxY) vs \(expected)")
}

// MARK: - Reminders, Apple's way (2026-10-21)

@MainActor
private let reminderScreens: [(name: String, metrics: NotchMetrics)] = [
    ("MacBook", NotchMetrics(notchRect: testNotchRect)),
    ("MacBook, scaled", NotchMetrics(notchRect: CGRect(x: 0, y: 0, width: 208, height: 37))),
    ("pill", NotchMetrics(notchRect: pillHole, isVirtual: true)),
]

/// The content of the row of ears, either side of the middle, and the
/// island's body (its width without a MacBook island's outer fillets,
/// which flare past it at the top edge), in canvas points.
@MainActor
private func earContentBounds(_ controller: NotchController) -> (leading: CGRect, trailing: CGRect, island: CGRect) {
    let canvas = CGRect(origin: .zero, size: NotchMetrics.canvasSize)
    let parameters = controller.parameters
    let row = CGRect(x: canvas.midX - parameters.width / 2, y: parameters.topInset,
                     width: parameters.width, height: controller.metrics.notchRect.height)
    let island = row
    var leading = CGRect.null, trailing = CGRect.null
    RenderedImage(controller).forEachPixel { point, isContent, _ in
        guard isContent, row.contains(point) else { return }
        let box = CGRect(origin: point, size: CGSize(width: 0.5, height: 0.5))
        if point.x < canvas.midX { leading = leading.union(box) } else { trailing = trailing.union(box) }
    }
    return (leading, trailing, island)
}

/// A long title widens the island for its caption; the ears keep a
/// one-activity ear's 38 pt at the outer ends, instead of drifting in
/// towards the notch with the extra width.
@MainActor
@Test func aLongCaptionKeepsTheEarsAtTheOuterEnds() {
    for (name, metrics) in reminderScreens {
        let c = NotchController(metrics: metrics, reduceMotion: true)
        let title = "Call the plumber about the kitchen sink and the tap"
        c.setActivities([.init(id: NotchController.calendarActivityID, title: title, compactText: "Now",
                               symbolName: "circle", url: URL(string: "ledge://reminders"))], overflow: 0)
        c.setCaption("\(title) · 14:00")
        #expect(c.hasCaption)
        #expect(c.parameters.width > metrics.oneActivity.width + 20, "\(name): the caption should widen the island")
        let slot = NotchMetrics.activityEarWidth
        let r = earContentBounds(c)
        let leadingInset = r.leading.midX - r.island.minX, trailingInset = r.island.maxX - r.trailing.midX
        #expect(abs(leadingInset - slot / 2) < 1.5, "\(name): the ring sits \(leadingInset) pt in, want \(slot / 2)")
        #expect(abs(trailingInset - slot / 2) < 1.5, "\(name): \"Now\" sits \(trailingInset) pt in, want \(slot / 2)")
        #expect(r.island.maxX - r.trailing.maxX >= 6, "\(name): \"Now\" ends \(r.island.maxX - r.trailing.maxX) pt from the edge")
    }
}

/// Today's items as widget rows: a reminder is its list's colour only in
/// its ring, with no filled chip behind the row; an event only in its bar.
@MainActor
@Test func aCardRowCarriesItsColourOnlyInItsRingOrBar() {
    let blue = UpcomingEvent.Tint(red: 0, green: 0, blue: 1)
    let items = [
        UpcomingEvent(title: "Call the plumber", symbolName: "circle", compactText: "42m", caption: "", time: "14:00",
                      url: nil, tint: blue, kind: .reminder),
        UpcomingEvent(title: "Design review", compactText: "1h", caption: "", time: "15:00",
                      url: nil, tint: blue, kind: .event),
    ]
    for (name, metrics) in reminderScreens {
        let c = NotchController(metrics: metrics, reduceMotion: true)
        c.setCalendarMode(CalendarModeData(now: Date(), calendar: .current, markedDays: [], items: items))
        c.setHovered(true)
        #expect(c.state == .expanded && c.panel == .calendar, "nothing playing: hover opens the calendar")
        let island = NotchShape(c.parameters).path(in: CGRect(origin: .zero, size: NotchMetrics.canvasSize)).boundingRect
        var bounds = CGRect.null
        var count = 0
        RenderedImage(c).forEachBluePixel { point in
            count += 1
            bounds = bounds.union(CGRect(origin: point, size: CGSize(width: 0.5, height: 0.5)))
        }
        #expect(count > 20, "\(name): the ring and the bar did not render in the item's colour")
        #expect(bounds.width <= 14, "\(name): the colour spans \(bounds.width) pt, a chip's width, not a ring's")
        #expect(bounds.minX >= island.minX + 12 && bounds.maxX < island.midX, "\(name): the colour sits at \(bounds), not at the rows' leading edge")
    }
}

/// A plain blip in a MacBook's scaled display mode (2026-10-21): its 208 pt
/// notch gets the measured notch's 38 pt ears, so "100%" and "Now" sit
/// exactly where they do there, instead of clipped at the island's edge.
@MainActor
@Test func aScaledModeBlipPlacesItsFiguresAsTheMeasuredNotchDoes() {
    func insets(_ metrics: NotchMetrics, _ figure: String) -> (leading: CGFloat, trailing: CGFloat) {
        let c = NotchController(metrics: metrics, reduceMotion: true)
        c.setActivities([.init(id: "power", title: "Charged", compactText: figure, symbolName: "bolt.fill")], overflow: 0)
        #expect(c.parameters == metrics.oneActivity)
        let r = earContentBounds(c)
        return (r.leading.minX - r.island.minX, r.island.maxX - r.trailing.maxX)
    }
    let measured = NotchMetrics(notchRect: testNotchRect)
    let scaled = NotchMetrics(notchRect: CGRect(x: 0, y: 0, width: 208, height: 37))
    for figure in ["100%", "Now"] {
        let want = insets(measured, figure), got = insets(scaled, figure)
        #expect(got.trailing > 2, "\(figure) ends \(got.trailing) pt from the edge")
        #expect(abs(got.trailing - want.trailing) < 0.75, "\(figure) ends \(got.trailing) pt in, the measured notch's \(want.trailing)")
        #expect(abs(got.leading - want.leading) < 0.75, "the glyph starts \(got.leading) pt in, the measured notch's \(want.leading)")
    }
}

// MARK: - The calendar's days (2026-10-26)

/// The next day's all-day event as the reference app draws it: a chip in
/// its calendar's colour, as wide as its title rather than a row's bar, in
/// the card's right half and inside the island, on every screen.
@MainActor
@Test func theNextDaysAllDayChipSitsInTheRightHalfInItsColour() {
    let blue = UpcomingEvent.Tint(red: 0, green: 0, blue: 1)
    let holiday = UpcomingEvent(title: "Hari Sumpah Pemuda", symbolName: "star.circle.fill", compactText: "",
                                caption: "", url: nil, tint: blue)
    for (name, metrics) in reminderScreens {
        let c = NotchController(metrics: metrics, reduceMotion: true)
        c.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
        c.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
        c.setCalendarMode(CalendarModeData(now: Date(), calendar: .current, markedDays: [], items: [],
                                           next: CalendarDay(title: "WEDNESDAY, 28 OCT", allDay: [holiday])))
        c.setHovered(true)
        #expect(c.swipe(.next) && c.panel == .calendar)
        let island = NotchShape(c.parameters).path(in: CGRect(origin: .zero, size: NotchMetrics.canvasSize)).boundingRect
        var bounds = CGRect.null
        var count = 0
        RenderedImage(c).forEachBluePixel { point in
            count += 1
            bounds = bounds.union(CGRect(origin: point, size: CGSize(width: 0.5, height: 0.5)))
        }
        #expect(count > 200, "\(name): the chip did not render in its calendar's colour")
        #expect(bounds.width > 60, "\(name): the colour spans \(bounds.width) pt, not a chip's width")
        #expect(bounds.minX > island.midX && island.insetBy(dx: 8, dy: 0).contains(bounds),
                "\(name): the chip sits at \(bounds), not in the right half of \(island)")
    }
}

/// A clear day: "No events today" under the date, the next day beside it,
/// all inside the island and clear of the notch.
@MainActor
@Test func aClearDayRendersInsideTheIslandAndClearOfTheNotch() {
    let controller = makeController()
    controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setCalendarMode(CalendarModeData(
        now: Date(), calendar: Calendar.current, markedDays: [], items: [],
        next: CalendarDay(title: "TOMORROW", items: (1...5).map {
            UpcomingEvent(title: "Item \($0)", compactText: "", caption: "", time: "1\($0):00", url: nil)
        })
    ))
    controller.setHovered(true)
    #expect(controller.swipe(.next) && controller.panel == .calendar)
    let result = renderAndClassify(controller)
    #expect(result.hasContentInsideIsland)
    #expect(result.contentInsideNotchCount == 0, "\(result.contentInsideNotchCount) content pixel(s) inside the notch rect")
    #expect(result.contentOutsideIslandCount == 0, "\(result.contentOutsideIslandCount) content pixel(s) outside the island")
}

// MARK: - The battery glyph

/// The battery as it sits in the leading ear, measured in points: how far
/// anything is drawn, and how far the full-strength fill reaches. The rim
/// is held back to a dim red under the test colour, so a bright pixel can
/// only be the fill.
@MainActor
private func batteryExtents(level: Double) -> (drawn: CGFloat, fill: CGFloat, left: CGFloat) {
    let controller = makeController()
    controller.setActivities(
        [.init(id: "power", title: "Battery", compactText: "33%", symbolName: "battery.100percent", barFill: level)],
        overflow: 0
    )
    let image = RenderedImage(controller)
    let canvas = CGRect(origin: .zero, size: NotchMetrics.canvasSize)
    let ear = CGRect(x: canvas.midX - testNotchRect.width / 2 - 100, y: 0, width: 100, height: 60)
    var left = CGFloat.infinity, drawn = -CGFloat.infinity, fill = -CGFloat.infinity
    image.forEachBrightness { point, red in
        guard ear.contains(point) else { return }
        left = min(left, point.x)
        drawn = max(drawn, point.x)
        if red > 230 { fill = max(fill, point.x) }
    }
    return (drawn, fill, left)
}

/// macOS 27 redrew `battery.100percent` as one solid layer, which took the
/// rim away and left a stump of green with the bolt floating beside it. The
/// outline has to stand at its full length whatever the charge, with the
/// fill reaching only as far as the charge does.
@MainActor
@Test func theBatteryKeepsItsRimAndFillsOnlyToItsCharge() {
    let low = batteryExtents(level: 0.33)
    let width = low.drawn - low.left
    #expect(width > 20 && width < 30, "the whole battery is drawn, measured \(width) pt")
    #expect(low.fill < low.left + width * 0.5, "a third of a charge stops well short of the middle")
    #expect(low.fill > low.left + width * 0.2, "a third of a charge is visibly in there")

    let full = batteryExtents(level: 1)
    #expect(full.fill > full.left + width * 0.8, "a full battery fills its cell")
    #expect(abs((full.drawn - full.left) - width) < 0.6, "the outline does not change with the charge")

    let empty = batteryExtents(level: 0)
    #expect(empty.fill < empty.left + width * 0.1, "an empty battery has no fill, only its rim")
    #expect(abs((empty.drawn - empty.left) - width) < 0.6, "an empty battery still has its whole rim")
}

// MARK: - The agents card's height (2026-11-18)

/// `AgentPanelData.contentHeight` is the view's own measurements added up;
/// the island is sized from it. If the layout changes and the sum does not,
/// the card clips or leaves black again — this pins the sum to what the view
/// actually renders (its ideal height, plus the 12 pt left under the last line).
@MainActor
@Test func agentsCardContentHeightMatchesTheRenderedCard() {
    func row(_ n: Int) -> AgentPanelData.Row {
        .init(id: "r\(n)", name: "Session \(n)", mark: .idle, url: URL(string: "ledge://agent/r\(n)")!)
    }
    let hero = AgentPanelData.Hero(
        id: "h", kind: .working, name: "A session", icon: nil, detail: "Thinking", isCommand: false,
        since: Date(timeIntervalSince1970: 1_800_000_000), url: URL(string: "ledge://agent/h")!
    )
    func ask(_ detail: String) -> AgentPanelData.Hero {
        .init(id: "h", kind: .needsYou, name: "A session", icon: nil, detail: detail, isCommand: true,
              since: Date(timeIntervalSince1970: 1_800_000_000), url: URL(string: "ledge://agent/h")!, ask: 7)
    }
    let long = "Bash: git log --oneline --decorate --graph --all --since yesterday | head -n 50 > /tmp/a-file-with-a-name.txt"
    let cases: [(String, AgentPanelData)] = [
        ("an ask", AgentPanelData(hero: ask("Bash: make test"), rows: [])),
        ("a long ask", AgentPanelData(hero: ask(long), rows: [])),
        ("a long ask, three rows and more", AgentPanelData(hero: ask(long), rows: (0..<5).map(row))),
        ("hero alone", AgentPanelData(hero: hero, rows: [])),
        ("hero and one row", AgentPanelData(hero: hero, rows: [row(0)])),
        ("hero, three rows and more", AgentPanelData(hero: hero, rows: (0..<5).map(row))),
        ("rows only", AgentPanelData(hero: nil, rows: (0..<3).map(row))),
    ]
    for (name, data) in cases {
        let controller = makeController()
        controller.setAgentPanel(data)
        controller.setActivities([.init(id: NotchController.agentActivityID, title: "Agent", compactText: "x")], overflow: 0)
        controller.setHovered(true)
        #expect(controller.state == .expanded && controller.panel == .agents, "\(name)")

        let renderer = ImageRenderer(content: NotchRootView(controller: controller).detailRowForTesting)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(width: controller.parameters.width, height: nil)
        guard let cgImage = renderer.cgImage else { fatalError("no image for the agents card") }
        let ideal = CGFloat(cgImage.height) / renderer.scale
        let budget = controller.parameters.height - controller.metrics.notchRect.height

        #expect(ideal <= budget, "\(name): content \(ideal)pt would be clipped by its \(budget)pt card")
        #expect(abs(ideal + 12 - data.contentHeight) <= 2, "\(name): the sum says \(data.contentHeight)pt, the view renders \(ideal)pt + 12")
    }
}

// MARK: - Audio bars (2026-12-16)

/// The trailing ear's bars in place of the output glyph, only while music
/// plays and the visualizer is listening, silent or failed: any state but off.
@Test func earShowsBarsOnlyWhilePlayingWithTheVisualizerOn() {
    #expect(NotchRootView.showsLevelBars(isPlaying: true, state: .listening))
    #expect(NotchRootView.showsLevelBars(isPlaying: true, state: .silent))
    #expect(NotchRootView.showsLevelBars(isPlaying: true, state: .unavailable))
    #expect(!NotchRootView.showsLevelBars(isPlaying: true, state: .off))
    #expect(!NotchRootView.showsLevelBars(isPlaying: false, state: .listening))
}

/// How many separate vertical runs of content colour there are among the
/// pixel columns right of the notch: five thin bars read as five.
@MainActor
private func contentColumnRuns(rightOfTheNotchIn controller: NotchController) -> [Int] {
    let hole = CGRect(
        x: NotchMetrics.canvasSize.width / 2 - testNotchRect.width / 2, y: 0,
        width: testNotchRect.width, height: testNotchRect.height
    )
    let image = RenderedImage(controller)
    var columns = Set<Int>()
    image.forEachPixel { point, isContent, _ in
        if isContent, point.x > hole.maxX { columns.insert(Int((point.x * 2).rounded())) }
    }
    var runs: [Int] = []
    var length = 0
    var previous: Int?
    for column in columns.sorted() {
        if let previous, column == previous + 1 { length += 1 } else {
            if length > 0 { runs.append(length) }
            length = 1
        }
        previous = column
    }
    if length > 0 { runs.append(length) }
    return runs
}

@MainActor
@Test func earRendersFiveBarsInPlaceOfTheOutputGlyphWhilePlaying() {
    let controller = makeController()
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    controller.audioLevels.set(state: .listening)
    controller.audioLevels.set(bands: [Float](repeating: 1, count: 12))

    let runs = contentColumnRuns(rightOfTheNotchIn: controller)
    #expect(runs.count == 5, "expected five bars right of the notch, found column runs \(runs)")
    #expect(runs.allSatisfy { $0 >= 3 }, "a bar should be about 2 pt (4 px) wide, found \(runs)")
}

/// The card shows no bars of its own (user's call, 2026-12-16): the ear carries
/// the visualizer, and a field behind the controls was in the way.
@MainActor
@Test func cardDrawsNothingExtraWhileTheVisualizerListens() {
    func content(listening: Bool) -> Int {
        let controller = makeController()
        controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
        controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 30, duration: 200))
        controller.click()
        if listening {
            controller.audioLevels.set(state: .listening)
            controller.audioLevels.set(bands: [Float](repeating: 1, count: 12))
        }
        var count = 0
        RenderedImage(controller).forEachPixel { _, isContent, _ in if isContent { count += 1 } }
        return count
    }
    #expect(content(listening: true) == content(listening: false))
}

/// The ear's bars are grey, not the full content colour (user's call,
/// 2026-12-16): with the content colour as solid red in these tests, grey shows
/// as a red channel well under full.
@MainActor
@Test func earBarsAreGreyNotFullBrightness() {
    let controller = makeController()
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    controller.audioLevels.set(state: .listening)
    controller.audioLevels.set(bands: [Float](repeating: 1, count: 12))

    var brightest: UInt8 = 0
    let hole = NotchMetrics.canvasSize.width / 2 + testNotchRect.width / 2
    RenderedImage(controller).forEachBrightness { point, red in
        if point.x > hole { brightest = max(brightest, red) }
    }
    #expect((120...200).contains(brightest), "the bars' brightest pixel is \(brightest); grey should sit between 120 and 200")
}

/// The ear's bars stand 16 pt tall at full level. They were cut to 12 on a
/// misread ("bars too long" meant too wide, 2026-12-16) and put back.
@MainActor
@Test func earBarsStandSixteenPointsTall() {
    let controller = makeController()
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    controller.audioLevels.set(state: .listening)
    controller.audioLevels.set(bands: [Float](repeating: 1, count: 12))

    var top = CGFloat.infinity, bottom = -CGFloat.infinity
    let hole = NotchMetrics.canvasSize.width / 2 + testNotchRect.width / 2
    RenderedImage(controller).forEachPixel { point, isContent, _ in
        if isContent, point.x > hole { top = min(top, point.y); bottom = max(bottom, point.y) }
    }
    #expect((15...16.5).contains(bottom - top), "the bars span \(bottom - top) pt; they should be about 16")
}

// MARK: - The creature (2026-12-16)

/// What the right ear shows while music leads: the creature when picked, in
/// any state of the music (asleep when paused), else the bars or the glyph.
@Test func earPicksTheCreatureOverBarsAndGlyph() {
    #expect(NotchRootView.earVisual(isPlaying: true, state: .listening, showsCreature: true) == .creature)
    #expect(NotchRootView.earVisual(isPlaying: false, state: .off, showsCreature: true) == .creature)
    #expect(NotchRootView.earVisual(isPlaying: true, state: .listening, showsCreature: false) == .bars)
    #expect(NotchRootView.earVisual(isPlaying: false, state: .listening, showsCreature: false) == .glyph)
    #expect(NotchRootView.earVisual(isPlaying: true, state: .off, showsCreature: false) == .glyph)
}

@MainActor
@Test func creatureInTheEarStaysInsideTheIslandAndClearOfTheNotch() {
    let controller = makeController()
    controller.setActivities([.init(id: "media", title: "Song", detail: "Artist")], overflow: 0)
    controller.setMedia(MediaPresentation(title: "Song", artist: "Artist", artwork: nil, isPlaying: true, elapsed: 10, duration: 200))
    controller.showsCreature = true

    let result = renderAndClassify(controller)
    #expect(result.hasContentInsideIsland)
    #expect(result.contentInsideNotchCount == 0)
    #expect(result.contentOutsideIslandCount == 0)
    let runs = contentColumnRuns(rightOfTheNotchIn: controller)
    #expect(runs.count == 1, "one solid creature right of the notch, found column runs \(runs)")
}

import SwiftUI
import AppKit
import ImageIO
import NotchKit

/// The live preview at the top of a Settings pane (2026-10-22, user's
/// call): a strip of the user's desktop with the real island on it, run by
/// a private `NotchController` that `PreviewStage` puts into the
/// director's scene. Fenced: nothing in it takes a click and its
/// controller's intents go nowhere. Its clock runs only while it is on
/// screen.
public struct PreviewStrip: View {
    public static let shortHeight: CGFloat = 104
    public static let tallHeight: CGFloat = 214

    let director: PreviewDirector
    let height: CGFloat
    let options: PreviewStage.Options
    let wallpaper: NSImage?
    let content: () -> PreviewContent
    /// The menu bar band's height, the screen's own: see `menuBarHeight`.
    let menuBar: CGFloat

    // Spelled-out State: no macro plugin on this toolchain.
    private var _controller: State<NotchController>
    private var controller: NotchController { _controller.wrappedValue }
    private var _caption: State<PreviewCaption?>
    private var caption: PreviewCaption? {
        get { _caption.wrappedValue }
        nonmutating set { _caption.wrappedValue = newValue }
    }

    public init(director: PreviewDirector, height: CGFloat, options: PreviewStage.Options = .init(),
                metrics: NotchMetrics? = nil, wallpaper: NSImage? = PreviewStrip.desktopPicture(),
                content: @escaping () -> PreviewContent) {
        self.director = director
        self.height = height
        self.options = options
        self.wallpaper = wallpaper
        self.content = content
        let resolved = metrics ?? Self.hostMetrics()
        menuBar = Self.menuBarHeight(for: resolved, screenMenuBar: metrics == nil ? Self.hostMenuBar() : nil)
        let controller = Self.makeController(metrics: resolved)
        // The first scene goes on now, so the strip is right on its first
        // frame (and in a headless render, which runs no `onChange`).
        let first = director.stagedUntracked.map { PreviewStage.apply($0, content: content(), to: controller, options: options) }
        _controller = State(initialValue: controller)
        _caption = State(initialValue: first)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            backdrop
            Rectangle()
                .fill(Color.black.opacity(0.3))
                .frame(height: menuBar)
            if director.staged == .lockScreen {
                TimelineView(.everyMinute) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .padding(.top, 46)
            }
            // The island's own fixed canvas, centred and cropped by the strip.
            NotchRootView(controller: controller)
                .frame(width: NotchMetrics.canvasSize.width, height: NotchMetrics.canvasSize.height, alignment: .top)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            if let caption {
                Text(caption.text + (director.isShowingOff ? " · Off" : ""))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.92))
                    .shadow(color: .black.opacity(0.5), radius: 2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(10)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: director.staged) { _, staged in show(staged) }
        .onChange(of: director.replays) { _, _ in show(director.staged) }
        .onChange(of: options) { _, _ in show(director.staged) }
        .task {
            while !Task.isCancelled {
                director.tick(at: Date())
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    @ViewBuilder private var backdrop: some View {
        if let wallpaper {
            Image(nsImage: wallpaper)
                .resizable()
                .scaledToFill()
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
                .overlay(Color.black.opacity(director.staged == .lockScreen ? 0.35 : 0))
        } else {
            LinearGradient(
                colors: [Color(red: 0.12, green: 0.43, blue: 0.55), Color(red: 0.24, green: 0.25, blue: 0.62),
                         Color(red: 0.64, green: 0.27, blue: 0.54)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        }
    }

    private func show(_ staged: PreviewScene?) {
        guard let staged else {
            PreviewStage.reset(controller)
            caption = nil
            return
        }
        caption = PreviewStage.apply(staged, content: content(), to: controller, options: options)
    }

    /// The island's size on this Mac: the notch, or the pill without one.
    static func hostMetrics() -> NotchMetrics {
        let placement = NSScreen.islandHost?.placement
        let size = placement?.notchRect.size ?? CGSize(width: 179, height: 32)
        return NotchMetrics(notchRect: CGRect(origin: .zero, size: size), isVirtual: placement?.isVirtual ?? false)
    }

    /// The menu bar band's height (2026-10-22): on a MacBook the menu bar
    /// is as tall as the notch, so the notch island sits inside it as it does
    /// on screen; elsewhere it is the screen's own menu bar, or 24 pt when
    /// that reads as nothing (a menu bar that hides itself).
    nonisolated static func menuBarHeight(for metrics: NotchMetrics, screenMenuBar: CGFloat?) -> CGFloat {
        if !metrics.isVirtual { return metrics.notchRect.height }
        guard let screenMenuBar, screenMenuBar > 0 else { return 24 }
        return screenMenuBar
    }

    /// The island's screen's menu bar: the strip above its visible frame.
    static func hostMenuBar() -> CGFloat? {
        guard let screen = NSScreen.islandHost?.screen ?? NSScreen.main else { return nil }
        return screen.frame.maxY - screen.visibleFrame.maxY
    }

    static func makeController(metrics: NotchMetrics) -> NotchController {
        let controller = NotchController(metrics: metrics, reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        controller.onIntent = nil
        return controller
    }

    private static var picture: (url: URL, image: NSImage?)?

    /// The desktop picture behind the island's screen, read once per
    /// picture; `nil` when there is none to read (the strip then draws a
    /// gradient).
    public static func desktopPicture() -> NSImage? {
        guard let screen = NSScreen.islandHost?.screen ?? NSScreen.main,
              let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        if let picture, picture.url == url { return picture.image }
        let image = thumbnail(of: url) ?? NSImage(contentsOf: url)
        picture = (url, image)
        return image
    }

    /// Lets the picture go; the settings window calls it as it closes.
    public static func forgetDesktopPicture() { picture = nil }

    /// A desktop picture can be 6K, a hundred megabytes once drawn
    /// (2027-01-02); the strip is some 560 pt wide.
    static func thumbnail(of url: URL, maxPixels: Int = 1600) -> NSImage? {
        let noCache = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, noCache),
              let image = CGImageSourceCreateThumbnailAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels,
              ] as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }
}

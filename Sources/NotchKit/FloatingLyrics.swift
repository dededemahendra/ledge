import AppKit
import Observation
import SwiftUI

/// What the floating words' window and its view tell each other.
@MainActor @Observable
final class FloatingLyricsModel {
    /// ⌘ is held over the words: they can be dragged, and say so.
    var isGrabbable = false
    /// Where the words are, from the window's top left.
    @ObservationIgnored var textFrame: CGRect = .zero
}

/// The song's words on the screen itself (2027-01-02, user's call): no window
/// to see, only the line being sung and, dimmer, the one after it. Clicks go
/// through to what is beneath, except with ⌘ held over the words, which drags
/// them. `update` is called every tick.
@MainActor
public final class FloatingLyrics {
    public static let size = CGSize(width: 820, height: 170)

    private let controller: NotchController
    private let model = FloatingLyricsModel()
    private var window: FloatingLyricsWindow?
    private var isShowing = false
    /// The middle of the words, where the user put them; nil for the default.
    private var center: CGPoint?
    private let onMove: (CGPoint) -> Void

    public init(controller: NotchController, center: CGPoint?, onMove: @escaping (CGPoint) -> Void) {
        self.controller = controller
        self.center = center
        self.onMove = onMove
    }

    /// Puts the words somewhere else, nil for where they start out.
    public func place(at center: CGPoint?) {
        guard center != self.center else { return }
        self.center = center
        if isShowing { window?.setFrame(currentFrame, display: true) }
    }

    private var currentFrame: CGRect {
        Self.frame(center: center, screens: NSScreen.screens.map { ($0.frame, $0.visibleFrame) })
    }

    public func update(shows: Bool) {
        let shows = shows && !controller.lyricLines.isEmpty && controller.media != nil
        if shows != isShowing {
            isShowing = shows
            shows ? show() : hide()
        }
        guard isShowing, let window else { return }
        // A drag under way keeps the window whatever the keys do.
        guard NSEvent.pressedMouseButtons == 0 else { return }
        if window.wasDragged {
            window.wasDragged = false
            let middle = CGPoint(x: window.frame.midX, y: window.frame.midY)
            center = middle
            onMove(middle)
        }
        let words = model.textFrame.insetBy(dx: -12, dy: -8)
        let onScreen = CGRect(x: window.frame.minX + words.minX, y: window.frame.maxY - words.maxY, width: words.width, height: words.height)
        let grabbable = NSEvent.modifierFlags.contains(.command) && onScreen.contains(NSEvent.mouseLocation)
        if grabbable != model.isGrabbable {
            model.isGrabbable = grabbable
            window.ignoresMouseEvents = !grabbable
        }
    }

    /// The window's frame: round `center` while that is on a screen, else above
    /// the Dock in the middle of the first one.
    static func frame(center: CGPoint?, screens: [(frame: CGRect, visible: CGRect)]) -> CGRect {
        func frame(_ middle: CGPoint) -> CGRect {
            CGRect(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
        }
        if let center, screens.contains(where: { $0.frame.contains(center) }) { return frame(center) }
        guard let first = screens.first?.visible else { return frame(.zero) }
        return frame(CGPoint(x: first.midX, y: first.minY + size.height / 2 + 12))
    }

    private func show() {
        let window = self.window ?? FloatingLyricsWindow(rootView: FloatingLyricsView(controller: controller, model: model))
        self.window = window
        window.setFrame(currentFrame, display: true)
        window.orderFrontRegardless()
        fade(window, to: 1)
    }

    private func hide() {
        guard let window else { return }
        model.isGrabbable = false
        window.ignoresMouseEvents = true
        fade(window, to: 0) { [weak self] in
            guard let self, !self.isShowing else { return }
            // Let go of, not kept: nothing stays in memory while it is off.
            self.window?.orderOut(nil)
            self.window = nil
        }
    }

    private func fade(_ window: NSWindow, to alpha: CGFloat, then done: (@MainActor () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            window.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { done?() }
        }
    }
}

final class FloatingLyricsWindow: NSPanel {
    /// Set by a drag, for the owner to save where it ended.
    var wasDragged = false

    init(rootView: some View) {
        super.init(contentRect: CGRect(origin: .zero, size: FloatingLyrics.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        level = .floating
        alphaValue = 0
        contentView = NSHostingView(rootView: rootView)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        guard event.type == .leftMouseDown else { return super.sendEvent(event) }
        wasDragged = true
        performDrag(with: event)
    }
}

struct FloatingLyricsView: View {
    let controller: NotchController
    let model: FloatingLyricsModel

    var body: some View {
        Group {
            if let media = controller.media {
                let lines = controller.lyricLines
                TimelineView(.explicit(LyricsPanelView.changes(lines, media: media, now: Date()))) { context in
                    let index = LyricLine.index(at: media.position(at: max(context.date, Date())) + LyricsPanelView.lead, in: lines)
                    words(index, lines: lines, media: media)
                }
            }
        }
        .environment(\.sweepsLyrics, controller.sweepsLyrics)
        .frame(width: FloatingLyrics.size.width, height: FloatingLyrics.size.height)
    }

    private func words(_ index: Int?, lines: [LyricLine], media: MediaPresentation) -> some View {
        let next = lines[((index ?? -1) + 1)...].first?.text ?? ""
        return VStack(spacing: 8) {
            ZStack {
                if let index { current(index, lines: lines, media: media).id(index).transition(change) }
            }
            if !next.isEmpty, controller.floatingLyricsShowsNext {
                Text(next)
                    .font(.system(size: controller.floatingLyricsSize * 0.57, weight: .semibold))
                    .lineLimit(1)
                    .opacity(0.85)
                    .id(next)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.white)
        // Two: a tight one for the letters' edges, a wide one for a pale page.
        .shadow(color: .black.opacity(0.55), radius: 1.5, y: 0.5)
        .shadow(color: .black.opacity(0.5), radius: 9, y: 2)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.black.opacity(model.isGrabbable ? 0.35 : 0))
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.textFrame = $0 }
        .animation(controller.reduceMotion ? NotchAnimation.reduced : .spring(response: 0.45, dampingFraction: 0.9), value: index)
        .animation(.easeOut(duration: 0.15), value: model.isGrabbable)
    }

    private var change: AnyTransition {
        guard !controller.reduceMotion else { return .opacity }
        let blur = BlurReplaceTransition(configuration: .downUp)
        return .asymmetric(insertion: AnyTransition(OffsetTransition(CGSize(width: 0, height: 18)).combined(with: blur)),
                           removal: AnyTransition(OffsetTransition(CGSize(width: 0, height: -18)).combined(with: blur)))
    }

    @ViewBuilder private func current(_ index: Int, lines: [LyricLine], media: MediaPresentation) -> some View {
        if lines[index].text.isEmpty {
            LyricDots(start: lines[index].at, end: index + 1 < lines.count ? lines[index + 1].at : lines[index].at + 1,
                      media: media, contentColor: .white, size: controller.floatingLyricsSize * 0.37)
                .frame(height: controller.floatingLyricsSize * 1.2)
        } else {
            SungText(line: lines[index], media: media, color: .white, resting: 0.5)
                .font(.system(size: controller.floatingLyricsSize, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
    }
}

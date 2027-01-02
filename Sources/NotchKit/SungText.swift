import AppKit
import SwiftUI

/// How the light runs along a line as it is sung (2027-01-02, user's call: as
/// Apple Music does, letter after letter). A guess: the database times lines
/// only. The letters share the line's time evenly, and a line with a long rest
/// after it is not stretched over that.
struct LineSweep: Equatable {
    let at: Double
    /// How long the line takes to sing.
    let length: Double
    let letters: Int

    /// The light's soft front, in letters.
    static let front: Double = 3
    /// A slow singer's time for a letter, and for getting a line started.
    private static let perLetter = 0.11, atLeast = 0.5

    init(_ line: LyricLine) {
        at = line.at
        letters = line.text.count
        // A Chinese character or a kana is a syllable, not a letter.
        let isSyllabic = line.text.unicodeScalars.contains { $0.properties.isIdeographic || (0x3040...0x30FF).contains($0.value) }
        let slowest = Self.atLeast + Self.perLetter * (isSyllabic ? 2.5 : 1) * Double(letters)
        length = max(0.1, min(slowest, line.end.map { ($0 - line.at) * 0.95 } ?? slowest))
    }

    /// The light's way along one row of the wrapped line: from `from` seconds
    /// into the song it crosses the row and its own front in `lasting`.
    struct Row: Equatable {
        let from: Double
        let lasting: Double
    }

    /// The soft front in points, and each row's turn: one after the other, all
    /// at one speed.
    func rows(widths: [CGFloat]) -> (front: CGFloat, rows: [Row]) {
        let total = max(1, widths.reduce(0, +))
        let front = total / CGFloat(max(1, letters)) * Self.front
        let speed = Double(total + front) / length
        var before = 0.0
        return (front, widths.map { width in
            defer { before += Double(width) }
            return Row(from: at + before / speed, lasting: Double(width + front) / speed)
        })
    }
}

/// The line being sung: dim, with the same words bright over it, uncovered from
/// left to right. Core Animation moves the cover (2027-01-02): redrawing the
/// letters twenty times a second cost more than everything else on the island.
/// Wraps and shrinks like any `Text`.
struct SungText: View {
    let line: LyricLine
    let media: MediaPresentation
    let color: Color
    /// How bright a letter still to come is.
    let resting: Double
    /// For words on the bare screen.
    let hasShadow: Bool
    private var _environment = Environment(\.self)

    init(line: LyricLine, media: MediaPresentation, color: Color, resting: Double = 0.4, hasShadow: Bool = false) {
        self.line = line
        self.media = media
        self.color = color
        self.resting = resting
        self.hasShadow = hasShadow
    }

    var body: some View {
        let environment = _environment.wrappedValue
        let sweeps = environment.sweepsLyrics
        Text(line.text)
            .foregroundStyle(color.opacity(sweeps ? resting : 1))
            // The shadow fades with the letters that cast it: made up for.
            .lyricShadow(hasShadow ? (sweeps ? 1 / resting : 1) : 0)
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                if sweeps, let laid = layouts.first {
                    GeometryReader { geometry in
                        let origin = geometry[laid.origin]
                        LitWords(line: line, media: media, color: color, style: .init(environment),
                                 rows: laid.layout.map { $0.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y) })
                    }
                    .accessibilityHidden(true)
                }
            }
    }
}

extension View {
    /// Two: a tight one for the letters' edges, a wide one for a pale page.
    @ViewBuilder func lyricShadow(_ strength: Double = 1) -> some View {
        if strength > 0 {
            shadow(color: .black.opacity(min(1, 0.55 * strength)), radius: 1.5, y: 0.5)
                .shadow(color: .black.opacity(min(1, 0.5 * strength)), radius: 9, y: 2)
        } else {
            self
        }
    }
}

/// The bright words, a still picture behind a moving mask.
private struct LitWords: NSViewRepresentable {
    /// What the words around it are set in, for the same words to fall in the
    /// same places.
    struct Style: Equatable {
        let font: Font?
        let limit: Int?
        let scale: CGFloat
        let alignment: TextAlignment

        init(_ environment: EnvironmentValues) {
            font = environment.font
            limit = environment.lineLimit
            scale = environment.minimumScaleFactor
            alignment = environment.multilineTextAlignment
        }
    }

    let line: LyricLine
    let media: MediaPresentation
    let color: Color
    let style: Style
    let rows: [CGRect]

    func makeNSView(context: Context) -> LitWordsView { LitWordsView() }

    func updateNSView(_ view: LitWordsView, context: Context) {
        let look = LitWordsView.Look(text: line.text, color: color, font: style.font, limit: style.limit,
                                     scale: style.scale, alignment: style.alignment)
        view.show(look, rows: rows, sweep: LineSweep(line), media: media)
    }
}

final class LitWordsView: NSView {
    struct Look: Equatable {
        let text: String
        let color: Color
        let font: Font?
        let limit: Int?
        let scale: CGFloat
        let alignment: TextAlignment
    }

    /// Where the song is, as a thing that stays the same while it just plays.
    private struct Clock {
        let isRunning: Bool
        let rate: Double
        /// Running: when the song's zero was. Held: its position.
        let value: Double

        init(_ media: MediaPresentation, now: Date) {
            isRunning = media.isPlaying && media.rate > 0
            rate = isRunning ? media.rate : 1
            let position = media.position(at: now)
            value = isRunning ? now.timeIntervalSinceReferenceDate - position / rate : position
        }

        func isClose(to other: Clock) -> Bool {
            isRunning == other.isRunning && rate == other.rate && abs(value - other.value) < 0.04
        }
    }

    private var words: NSHostingView<AnyView>?
    private var look: Look?
    private var rows: [CGRect] = []
    private var sweep: LineSweep?
    private var clock: Clock?
    private var media: MediaPresentation?
    private let cover = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.mask = cover
    }

    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override var isFlipped: Bool { true }
    /// The line under it takes the clicks.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        words?.frame = bounds
        light()
    }

    func show(_ look: Look, rows: [CGRect], sweep: LineSweep, media: MediaPresentation) {
        if look != self.look {
            self.look = look
            let text = AnyView(
                Text(look.text)
                    .font(look.font)
                    .foregroundStyle(look.color)
                    .lineLimit(look.limit)
                    .minimumScaleFactor(look.scale)
                    .multilineTextAlignment(look.alignment)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: look.alignment == .center ? .center : .leading)
            )
            if let words { words.rootView = text } else {
                let made = NSHostingView(rootView: text)
                made.sizingOptions = []
                made.safeAreaRegions = []
                made.frame = bounds
                addSubview(made)
                words = made
            }
            clock = nil
        }
        let now = Clock(media, now: Date())
        self.media = media
        guard rows != self.rows || sweep != self.sweep || clock.map({ !now.isClose(to: $0) }) ?? true else { return }
        self.rows = rows
        self.sweep = sweep
        clock = now
        light()
    }

    /// One gradient a row, opaque with a soft front edge, sliding in from the
    /// row's left. Started once; the window server does the rest.
    private func light() {
        guard let sweep, let media else { return }
        let (front, turns) = sweep.rows(widths: rows.map(\.width))
        let position = media.position(at: Date())
        let now = (layer ?? cover).convertTime(CACurrentMediaTime(), from: nil)
        let isRunning = media.isPlaying && media.rate > 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cover.frame = CGRect(origin: .zero, size: bounds.size)
        cover.sublayers = zip(rows, turns).enumerated().map { index, pair in
            let (row, turn) = pair
            let gradient = CAGradientLayer()
            gradient.startPoint = CGPoint(x: 0, y: 0.5)
            gradient.endPoint = CGPoint(x: 1, y: 0.5)
            gradient.colors = [CGColor.black, CGColor.black, CGColor.clear]
            gradient.locations = [0, NSNumber(value: Double(row.width / (row.width + front))), 1]
            gradient.anchorPoint = .zero
            // The first and last rows take the letters that stand out of them.
            let top = index == 0 ? min(0, row.minY) : row.minY
            let bottom = index == rows.count - 1 ? max(bounds.height, row.maxY) : row.maxY
            let y = isCoverFlipped ? top : bounds.height - bottom
            gradient.bounds = CGRect(x: 0, y: 0, width: row.width + front, height: bottom - top)
            let hidden = row.minX - row.width - front
            let done = min(1, max(0, (position - turn.from) / turn.lasting))
            gradient.position = CGPoint(x: hidden + (row.minX - hidden) * (isRunning ? 1 : done), y: y)
            if isRunning, done < 1 {
                let slide = CABasicAnimation(keyPath: "position.x")
                slide.fromValue = hidden
                slide.toValue = row.minX
                slide.beginTime = now + (turn.from - position) / media.rate
                slide.duration = turn.lasting / media.rate
                slide.fillMode = .backwards
                // As smooth as it needs to be at this speed.
                slide.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
                gradient.add(slide, forKey: "slide")
            }
            return gradient
        }
        CATransaction.commit()
    }

    private var isCoverFlipped: Bool { layer?.contentsAreFlipped() ?? true }
}

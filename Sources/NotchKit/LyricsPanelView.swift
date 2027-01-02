import SwiftUI

/// One line of the song on the card (2027-01-02); no words is a stretch
/// without singing, drawn as three dots.
public struct LyricLine: Sendable, Equatable {
    public let at: Double
    public let text: String
    /// When the next mark comes, a short breath's included; nil for the last.
    public let end: Double?

    public init(at: Double, text: String, end: Double? = nil) {
        self.at = at
        self.text = text
        self.end = end
    }

    /// The one being sung at `position`; nil before the first.
    static func index(at position: Double, in lines: [LyricLine]) -> Int? {
        lines.lastIndex { $0.at <= position }
    }
}

/// The song's words under the player's controls, as Apple Music shows them
/// (2027-01-02, user's call): the line being sung bright and near the top,
/// the rest dim, moving up as the song goes. A click on a line goes there.
/// Scrolling by hand works, until the next line brings it back.
struct LyricsPanelView: View {
    let lines: [LyricLine]
    let media: MediaPresentation
    let contentColor: Color
    let reduceMotion: Bool
    /// Nil where nothing may be pressed, or the length is unknown.
    let seek: ((Double) -> Void)?

    /// A line lights this much early: the move to it takes a moment.
    nonisolated static let lead: Double = 0.2
    private static let anchor = UnitPoint(x: 0, y: 0.22)

    /// When the line changes, from now on: the view wakes then and not
    /// between, rather than on every frame.
    nonisolated static func changes(_ lines: [LyricLine], media: MediaPresentation, now: Date) -> [Date] {
        guard media.isPlaying, media.rate > 0 else { return [now] }
        let position = media.position(at: now) + lead
        return [now] + lines.filter { $0.at > position }.map { now.addingTimeInterval(($0.at - position) / media.rate + 0.005) }
    }

    var body: some View {
        TimelineView(.explicit(Self.changes(lines, media: media, now: Date()))) { context in
            // A wake-up's own date can be the past one: the clock is the truth.
            let current = LyricLine.index(at: media.position(at: max(context.date, Date())) + Self.lead, in: lines)
            scroller(current: current)
        }
        .frame(height: NotchMetrics.lyricsHeight)
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.16),
                                   .init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    private func scroller(current: Int?) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(lines.indices, id: \.self) { index in
                        row(index, current: current).id(index)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 24)
                .padding(.bottom, NotchMetrics.lyricsHeight)
            }
            .scrollIndicators(.never)
            .onChange(of: current, initial: true) { before, now in
                let isFirst = before == now
                // Not a spring: its long settling, unseen, had every line of the
                // song drawn again for a second at each change.
                withAnimation(isFirst ? nil : reduceMotion ? NotchAnimation.reduced : .easeOut(duration: 0.4)) {
                    proxy.scrollTo(now ?? 0, anchor: Self.anchor)
                }
            }
        }
    }

    private func row(_ index: Int, current: Int?) -> some View {
        let isCurrent = index == current
        return Button {
            seek?(lines[index].at)
        } label: {
            Group {
                if lines[index].text.isEmpty {
                    dots(index, isCurrent: isCurrent)
                } else {
                    Group {
                        if isCurrent {
                            SungText(line: lines[index], media: media, color: contentColor)
                        } else {
                            Text(lines[index].text).foregroundStyle(contentColor.opacity(0.32))
                        }
                    }
                        .font(.system(size: 17, weight: .bold))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .scaleEffect(isCurrent || reduceMotion ? 1 : 0.96, anchor: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .animation(reduceMotion ? NotchAnimation.reduced : .easeOut(duration: 0.3), value: isCurrent)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(seek != nil)
        .accessibilityHidden(lines[index].text.isEmpty)
    }

    /// Three dots lighting one after the other until the words come back.
    /// Only the one going on shows; its room is kept, so nothing jumps.
    @ViewBuilder private func dots(_ index: Int, isCurrent: Bool) -> some View {
        let start = lines[index].at
        let end = index + 1 < lines.count ? lines[index + 1].at : start + 1
        Group {
            if isCurrent {
                LyricDots(start: start, end: end, media: media, contentColor: contentColor, size: 9)
            } else {
                Color.clear
            }
        }
        .frame(height: 14, alignment: .leading)
    }
}

/// Three dots lighting one after the other from `start` to `end`.
struct LyricDots: View {
    let start: Double
    let end: Double
    let media: MediaPresentation
    let contentColor: Color
    let size: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 10, paused: !media.isPlaying)) { context in
            let done = (media.position(at: context.date) - start) / max(0.1, end - start)
            HStack(spacing: size * 0.8) {
                ForEach(0..<3, id: \.self) { dot in
                    Circle()
                        .fill(contentColor.opacity(0.25 + 0.75 * min(1, max(0, done * 3 - Double(dot)))))
                        .frame(width: size, height: size)
                }
            }
        }
    }
}

/// The line being sung under the closed island (2027-01-02, user's call to
/// polish it): centred under the notch, each line rising in as the last one
/// leaves above it, and the card's three dots for a stretch without words.
struct LyricCaptionView: View {
    let lyric: String
    let lines: [LyricLine]
    let media: MediaPresentation?
    let contentColor: Color
    let reduceMotion: Bool

    /// What `LyricsService` says for a stretch without words.
    static let wordless = "♪"

    private var change: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let blur = BlurReplaceTransition(configuration: .downUp)
        return .asymmetric(
            insertion: AnyTransition(OffsetTransition(CGSize(width: 0, height: 11)).combined(with: blur)),
            removal: AnyTransition(OffsetTransition(CGSize(width: 0, height: -11)).combined(with: blur))
        )
    }

    var body: some View {
        ZStack {
            words
                .id(lyric)
                .transition(change)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // A hair above the middle: the round corners make the foot look deeper.
        .padding(.bottom, 4)
        .padding(.horizontal, 16)
        .clipped()
        .animation(reduceMotion ? NotchAnimation.reduced : .easeOut(duration: 0.3), value: lyric)
    }

    @ViewBuilder private var words: some View {
        if lyric == Self.wordless {
            if let media, let gap {
                LyricDots(start: gap.start, end: gap.end, media: media, contentColor: contentColor, size: 6)
                    .accessibilityHidden(true)
            } else {
                Text(lyric).font(.system(size: 13, weight: .semibold))
            }
        } else {
            Group {
                if let media, let sung {
                    SungText(line: sung, media: media, color: contentColor, resting: 0.45)
                } else {
                    Text(lyric).foregroundStyle(contentColor)
                }
            }
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                // A long line draws smaller before it is cut.
                .minimumScaleFactor(0.75)
                .truncationMode(.tail)
        }
    }

    /// The line `lyric` is, with its times.
    private var sung: LyricLine? {
        guard let media, let index = LyricLine.index(at: media.position(at: Date()) + 0.3, in: lines) else { return nil }
        // One back as well: the old line is drawn again while it leaves.
        return [index, index - 1].first { $0 >= 0 && lines[$0].text == lyric }.map { lines[$0] }
    }

    private var gap: (start: Double, end: Double)? {
        guard let media, let index = LyricLine.index(at: media.position(at: Date()) + 0.3, in: lines),
              lines[index].text.isEmpty, index + 1 < lines.count else { return nil }
        return (lines[index].at, lines[index + 1].at)
    }
}

import SwiftUI

/// The audio bars (2026-12-16), on layers of their own: strokes of the icons'
/// marker (2027-01-02, user's call), each leaning and bowed its own way, at
/// least a dot when quiet, standing about the middle of the ear. `mirrored` puts the lowest band in the middle and the higher ones
/// outward on both sides, the waveform look: tall in the middle, short at the
/// edges, since music is heaviest in the bass.
///
/// While listening they follow the levels. When the tap is silent or could not
/// start, `showsFallback` swaps in a slow low breathing so the ear never looks
/// broken; without it nothing is drawn. Under Reduce Motion the breathing holds
/// still. Always the same size, so the island does not shift when it changes.
struct LevelBars: View {
    let levels: AudioLevels
    let count: Int
    let barWidth: CGFloat
    let gap: CGFloat
    let height: CGFloat
    let color: Color
    let reduceMotion: Bool
    let showsFallback: Bool
    var mirrored = false

    private static let breathSeconds = 3.2

    private var width: CGFloat { CGFloat(count) * barWidth + CGFloat(max(count - 1, 0)) * gap }

    /// Resting heights, as fractions of `height`, in 0.1...0.3, with each bar a
    /// little behind the one before so the ripple travels.
    nonisolated static func breathingHeights(count: Int, phase: Double) -> [Float] {
        (0..<max(count, 0)).map { index in
            0.2 + 0.1 * Float(sin((phase + Double(index) * 0.14) * 2 * .pi))
        }
    }

    /// `values` (lowest band first) spread over `count` bars so the first value
    /// sits in the middle and the last at both ends. Nothing to spread gives
    /// zeros; a count that is not positive gives nothing.
    nonisolated static func mirroredHeights(_ values: [Float], count: Int) -> [Float] {
        guard count > 0 else { return [] }
        let centre = Double(count - 1) / 2
        let half = Int(centre.rounded(.up)) + 1
        let spread = AudioLevels.resample(values, to: half)
        return (0..<count).map { spread[Int(abs(Double($0) - centre).rounded(.up))] }
    }

    /// Each bar's height now, as a fraction; nil for none to draw.
    static func heights(state: AudioLevels.State, bands: [Float], count: Int, mirrored: Bool, breathes: Bool,
                        reduceMotion: Bool, at now: Date) -> [Float]? {
        switch state {
        case .off:
            return nil
        case .listening:
            return mirrored ? mirroredHeights(bands, count: count) : resampled(bands, count)
        case .silent, .unavailable:
            guard breathes else { return nil }
            return breathingHeights(count: count, phase: reduceMotion ? 0 : now.timeIntervalSinceReferenceDate / breathSeconds)
        }
    }

    var body: some View {
        Group {
            if Self.drawsStill {
                still
            } else {
                LevelBarsLayer(levels: levels, look: .init(count: count, barWidth: barWidth, gap: gap, color: color, isPlain: Ink.shared.isPlain,
                                                           isMirrored: mirrored, breathes: showsFallback, reduceMotion: reduceMotion))
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    /// A picture of the island taken by the tests has no layers of its own.
    private static var drawsStill: Bool {
        #if DEBUG
        NotchRenderTestHook.contentColor != nil
        #else
        false
        #endif
    }

    @ViewBuilder private var still: some View {
        if let heights = Self.heights(state: levels.state, bands: levels.bands, count: count, mirrored: mirrored,
                                      breathes: showsFallback, reduceMotion: reduceMotion, at: Date()) {
            bars(heights)
        } else {
            Color.clear
        }
    }

    private static func resampled(_ bands: [Float], _ count: Int) -> [Float] {
        AudioLevels.resample(bands, to: count)
    }

    /// One bar's line, its round ends within `height`. How a bar leans is its
    /// own and never changes: only its length follows the music.
    nonisolated static func stroke(_ index: Int, level: Float, barWidth: CGFloat, gap: CGFloat, height: CGFloat, isPlain: Bool = false) -> Path {
        let lean: [CGFloat] = [0.3, -0.35, 0.15, 0.4, -0.3]
        let bow: [CGFloat] = [-0.6, 0.55, -0.45, 0.6, 0.5]
        let shift: [CGFloat] = [0.5, -0.6, 0.2, -0.4, 0.6]
        let full = CGFloat(min(max(level, 0), 1)) * height
        let length = max(0.1, full - barWidth)
        // A short one is a dot, straight and in the middle.
        let hand = isPlain ? 0 : min(1, length / 6)
        let room = max(0, (height - barWidth - length) / 2)
        let x = CGFloat(index) * (barWidth + gap) + barWidth / 2
        let y = height / 2 + min(room, max(-room, shift[index % 5] * hand))
        let tilt = lean[index % 5] * hand
        var path = Path()
        path.move(to: CGPoint(x: x + tilt, y: y - length / 2))
        path.addQuadCurve(to: CGPoint(x: x - tilt, y: y + length / 2), control: CGPoint(x: x + bow[index % 5] * 2 * hand, y: y))
        return path
    }

    private func bars(_ heights: [Float]) -> some View {
        let isPlain = Ink.shared.isPlain
        return Canvas { context, size in
            for (index, value) in heights.enumerated() {
                context.stroke(Self.stroke(index, level: value, barWidth: barWidth, gap: gap, height: size.height, isPlain: isPlain),
                               with: .color(color), style: StrokeStyle(lineWidth: barWidth, lineCap: .round))
            }
        }
    }
}

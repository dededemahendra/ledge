import SwiftUI

/// The audio bars (2026-12-16), drawn in one `Canvas`: rounded capsules, each
/// at least 2 pt so a quiet bar still reads as a dot. In the ear they stand
/// centred; on the card they rise from the bottom edge (`fromBottom`).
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
    var fromBottom = false

    private static let breathSeconds = 3.2

    private var width: CGFloat { CGFloat(count) * barWidth + CGFloat(max(count - 1, 0)) * gap }

    /// Resting heights, as fractions of `height`, in 0.1...0.3, with each bar a
    /// little behind the one before so the ripple travels.
    nonisolated static func breathingHeights(count: Int, phase: Double) -> [Float] {
        (0..<max(count, 0)).map { index in
            0.2 + 0.1 * Float(sin((phase + Double(index) * 0.14) * 2 * .pi))
        }
    }

    var body: some View {
        let state = levels.state
        let bands = levels.bands
        Group {
            switch state {
            case .off:
                Color.clear
            case .listening:
                bars(Self.resampled(bands, count))
            case .silent, .unavailable:
                if showsFallback {
                    TimelineView(.animation(paused: reduceMotion)) { context in
                        let phase = context.date.timeIntervalSinceReferenceDate / Self.breathSeconds
                        bars(Self.breathingHeights(count: count, phase: reduceMotion ? 0 : phase))
                    }
                } else {
                    Color.clear
                }
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    private static func resampled(_ bands: [Float], _ count: Int) -> [Float] {
        AudioLevels.resample(bands, to: count)
    }

    private func bars(_ heights: [Float]) -> some View {
        Canvas { context, size in
            for (index, value) in heights.enumerated() {
                let barHeight = max(2, CGFloat(min(max(value, 0), 1)) * size.height)
                let x = CGFloat(index) * (barWidth + gap)
                let y = fromBottom ? size.height - barHeight : (size.height - barHeight) / 2
                let rect = CGRect(x: x, y: y, width: barWidth, height: barHeight)
                context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2), with: .color(color))
            }
        }
    }
}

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
    /// Redraws while it runs, in seconds.
    static let step: Double = 0.05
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

    /// 0 for a letter still to come, 1 for one sung, in between at the front.
    func light(_ letter: Int, at position: Double) -> Double {
        let reached = (position - at) / length * (Double(letters) + Self.front)
        return min(1, max(0, (reached - Double(letter)) / Self.front))
    }

    /// When the drawing changes: only while the light runs.
    func changes(media: MediaPresentation, now: Date) -> [Date] {
        guard media.isPlaying, media.rate > 0 else { return [now] }
        let position = media.position(at: now)
        guard position < at + length else { return [now] }
        let first = max(position, at)
        let count = Int(((at + length - first) / Self.step).rounded(.up))
        return [now] + (1...max(1, count)).map { now.addingTimeInterval((first + Double($0) * Self.step - position) / media.rate) }
    }
}

/// The line being sung, the light running along it. One `Text`, so it wraps and
/// shrinks like any other.
struct SungText: View {
    let line: LyricLine
    let media: MediaPresentation
    let color: Color
    /// How bright a letter still to come is.
    var resting: Double = 0.4
    private var _sweeps = Environment(\.sweepsLyrics)

    init(line: LyricLine, media: MediaPresentation, color: Color, resting: Double = 0.4) {
        self.line = line
        self.media = media
        self.color = color
        self.resting = resting
    }

    var body: some View {
        let sweep = LineSweep(line)
        Group {
            if _sweeps.wrappedValue {
                TimelineView(.explicit(sweep.changes(media: media, now: Date()))) { context in
                    Text(text(sweep, at: media.position(at: max(context.date, Date()))))
                }
            } else {
                Text(line.text).foregroundStyle(color)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.text)
    }

    /// Letters of one brightness go in one run: a handful, not one a letter.
    private func text(_ sweep: LineSweep, at position: Double) -> AttributedString {
        var whole = AttributedString(), run = "", brightness = -1.0
        func close() {
            guard !run.isEmpty else { return }
            var piece = AttributedString(run)
            piece.foregroundColor = color.opacity(resting + (1 - resting) * brightness)
            whole += piece
            run = ""
        }
        for (index, letter) in line.text.enumerated() {
            let light = sweep.light(index, at: position)
            if light != brightness { close(); brightness = light }
            run.append(letter)
        }
        close()
        return whole
    }
}

import Foundation

/// A song's lines and when each is sung (2027-01-02), from the LRC text
/// "[01:23.45]Words". Pure.
public struct SyncedLyrics: Sendable, Equatable {
    struct Line: Sendable, Equatable {
        let at: Double
        let text: String
    }

    static let maxLine = 120
    /// Timed lines in all: a line may repeat under many marks, so the count of
    /// raw lines alone bounds nothing. No song comes near it.
    static let maxLines = 600
    /// What stands for a stretch without words.
    public static let interlude = "♪"

    let lines: [Line]

    /// Nil when nothing in it is timed.
    init?(lrc: String) {
        var found: [Line] = []
        for raw in lrc.split(whereSeparator: \.isNewline).prefix(2000) {
            var rest = raw[...]
            var times: [Double] = []
            // A repeated line carries all its times: "[00:10.00][01:10.00]Words".
            while found.count + times.count < Self.maxLines, rest.first == "[", let end = rest.firstIndex(of: "]") {
                if let time = Self.seconds(rest[rest.index(after: rest.startIndex)..<end]) { times.append(time) }
                rest = rest[rest.index(after: end)...]
            }
            if times.isEmpty { continue }
            let text = Self.plain(String(rest))
            found += times.map { Line(at: $0, text: text) }
        }
        guard found.contains(where: { !$0.text.isEmpty }) else { return nil }
        lines = found.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\.element)
    }

    /// The line being sung at `position`; nil before the first words and once
    /// the last are marked over. A short breath keeps the line before it.
    public func line(at position: Double) -> String? {
        func isBlank(_ line: Line) -> Bool { line.text.isEmpty || line.text == Self.interlude }
        guard let index = lines.lastIndex(where: { $0.at <= position }) else { return nil }
        guard isBlank(lines[index]) else { return lines[index].text }
        guard let before = lines[..<index].lastIndex(where: { !isBlank($0) }),
              let after = lines[index...].firstIndex(where: { !isBlank($0) }) else { return nil }
        return lines[after].at - lines[before + 1].at < Self.shortestBreak ? lines[before].text : Self.interlude
    }

    /// How long a stretch without words must be to be shown as one.
    static let shortestBreak: Double = 3

    /// Every line for a list that follows the song: an empty text is a stretch
    /// without words, the one before the singing starts included. A short
    /// breath, and what comes after the last words, are no line of their own.
    /// `end` is when the next mark comes, a breath's too: the words are over by then.
    public var following: [(at: Double, text: String, end: Double?)] {
        var result: [(at: Double, text: String, end: Double?)] = []
        if let first = lines.first, first.at >= Self.shortestBreak { result.append((0, "", first.at)) }
        // Backwards once, remembering the next later mark.
        var ends = [Double?](repeating: nil, count: lines.count)
        for index in lines.indices.dropLast().reversed() {
            ends[index] = lines[index + 1].at > lines[index].at ? lines[index + 1].at : ends[index + 1]
        }
        for (index, line) in lines.enumerated() {
            let text = line.text == Self.interlude ? "" : line.text
            if text.isEmpty {
                guard index + 1 < lines.count, lines[index + 1].at - line.at >= Self.shortestBreak,
                      result.last?.text.isEmpty != true else { continue }
            }
            result.append((line.at, text, ends[index]))
        }
        return result
    }

    /// "01:23.45", "1:23" or "01:23:45".
    private static func seconds(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3, let minutes = Int(parts[0]), minutes >= 0,
              let seconds = Double(parts.count == 3 ? "\(parts[1]).\(parts[2])" : String(parts[1])),
              seconds >= 0, seconds < 60 else { return nil }
        return Double(minutes) * 60 + seconds
    }

    /// Somebody typed this into a public database: one line of plain text.
    /// Bounded in scalars too, and at most three marks on a letter: one
    /// character can otherwise be thousands of accents tall.
    private static func plain(_ text: String) -> String {
        var marks = 0
        let kept = text.unicodeScalars.prefix(maxLine * 4).filter { scalar in
            switch scalar.properties.generalCategory {
            // Never seen, so never a new letter: the count goes on.
            case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned:
                return scalar == "\u{200D}"
            case .nonspacingMark, .enclosingMark, .spacingMark:
                marks += 1
                return marks <= 3
            default:
                marks = 0
                return true
            }
        }
        return String(String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespaces).prefix(maxLine))
    }
}

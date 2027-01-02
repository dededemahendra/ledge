import Foundation

/// A song's lines and when each is sung (2027-01-02), from the LRC text
/// "[01:23.45]Words". Pure.
public struct SyncedLyrics: Sendable, Equatable {
    struct Line: Sendable, Equatable {
        let at: Double
        let text: String
    }

    static let maxLine = 120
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
            while rest.first == "[", let end = rest.firstIndex(of: "]") {
                if let time = Self.seconds(rest[rest.index(after: rest.startIndex)..<end]) { times.append(time) }
                rest = rest[rest.index(after: end)...]
            }
            let text = Self.plain(String(rest))
            found += times.map { Line(at: $0, text: text) }
        }
        guard found.contains(where: { !$0.text.isEmpty }) else { return nil }
        lines = found.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\.element)
    }

    /// The line being sung at `position`; nil before the first.
    public func line(at position: Double) -> String? {
        guard let line = lines.last(where: { $0.at <= position }) else { return nil }
        return line.text.isEmpty ? Self.interlude : line.text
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

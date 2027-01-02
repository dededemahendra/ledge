import Foundation

/// A script's progress (2027-01-02): `ledge progress 40 "Deploy"`, one line to
/// Ledge's `progress.sock`.
public struct ProgressMessage: Codable, Sendable, Equatable {
    public enum State: String, Codable, Sendable { case running, done, failed }

    public var v = 1
    public var label: String
    public var state: State
    /// 0 to 1.
    public var fraction: Double

    public static let usage = """
        usage: ledge progress <0-100> ["label"]
               ledge progress done|fail ["label"]

        """

    /// From what follows `progress`; nil when it makes no sense. A hundred is done.
    public init?(arguments: [String]) {
        guard let first = arguments.first, arguments.count <= 2 else { return nil }
        switch first {
        case "done": (state, fraction) = (.done, 1)
        case "fail", "failed": (state, fraction) = (.failed, 1)
        default:
            let text = first.hasSuffix("%") ? String(first.dropLast()) : first
            guard let percent = Double(text), (0...100).contains(percent) else { return nil }
            (state, fraction) = (percent >= 100 ? .done : .running, percent / 100)
        }
        label = Self.trimmed(arguments.count > 1 ? arguments[1] : "") ?? "Progress"
    }

    /// One short line of text, or nil for none: what reaches the island.
    public static func trimmed(_ text: String) -> String? {
        let plain = String(String.UnicodeScalarView(text.unicodeScalars.map { scalar in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned: " "
            default: scalar
            }
        }))
        let line = plain.split(separator: " ").joined(separator: " ")
        guard !line.isEmpty else { return nil }
        return line.count > 40 ? line.prefix(39) + "…" : line
    }
}

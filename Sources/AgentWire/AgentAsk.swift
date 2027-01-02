import Foundation

/// The answer to a permission ask given on the island (2027-01-02).
public enum AgentDecision: String, Sendable, Equatable {
    case allow, deny

    /// What Claude Code reads from a PermissionRequest hook's stdout.
    public var hookOutput: String {
        #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"\#(rawValue)"}}}"#
    }
}

/// The whole of a permission ask in a line or two (2027-01-02), or nil. Nobody
/// should allow what they can't see: a command of several lines, one too long
/// for the card, one with anything but plain ASCII in it, or a tool whose input
/// Ledge doesn't know how to say gets no buttons, and is answered in the
/// terminal as before. So does a change to a file: its path says nothing of
/// what would be written.
public enum AgentAsk {
    public static let maxLength = 110
    /// The helper waits this long for an answer; the hook's own timeout is a little longer.
    public static let patience: TimeInterval = 590
    public static let hookTimeout = 600

    public static func text(tool: String, input: [String: Any]) -> String? {
        let key: String
        switch tool {
        case "Bash": key = "command"
        case "Read": key = "file_path"
        case "WebFetch": key = "url"
        default: return nil
        }
        // Outside the sandbox is a bigger ask than the command alone says.
        if input["dangerouslyDisableSandbox"] as? Bool == true { return nil }
        guard let value = input[key] as? String else { return nil }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return isPlain(text) ? text : nil
    }

    /// Short, on one line, and printable ASCII only: every other character is
    /// one that could hide, reorder or pass for something else.
    public static func isPlain(_ text: String) -> Bool {
        guard !text.isEmpty, text.utf8.count <= maxLength else { return false }
        return text.utf8.allSatisfy { (0x20...0x7E).contains($0) }
            // A run of spaces could push the rest of a command out of sight.
            && !text.contains("    ")
    }
}

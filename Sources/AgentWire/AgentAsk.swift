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
/// for the card, one with characters that don't show as they are, or a tool
/// whose input Ledge doesn't know how to say gets no buttons, and is answered
/// in the terminal as before.
public enum AgentAsk {
    public static let maxLength = 110
    /// The helper waits this long for an answer; the hook's own timeout is a little longer.
    public static let patience: TimeInterval = 590
    public static let hookTimeout = 600

    public static func text(tool: String, input: [String: Any]) -> String? {
        let key: String
        switch tool {
        case "Bash": key = "command"
        case "Edit", "MultiEdit", "Write", "Read": key = "file_path"
        case "NotebookEdit": key = "notebook_path"
        case "WebFetch": key = "url"
        default: return nil
        }
        // Outside the sandbox is a bigger ask than the command alone says.
        if input["dangerouslyDisableSandbox"] as? Bool == true { return nil }
        guard let value = input[key] as? String else { return nil }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return isPlain(text) ? text : nil
    }

    /// Short, on one line, and with nothing in it that hides or reorders text.
    public static func isPlain(_ text: String) -> Bool {
        guard !text.isEmpty, text.count <= maxLength else { return false }
        return text.unicodeScalars.allSatisfy { scalar in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned: false
            default: scalar == " " || !scalar.properties.isWhitespace
            }
        }
        // A run of spaces could push the rest of a command out of sight.
        && !text.contains("    ")
    }
}

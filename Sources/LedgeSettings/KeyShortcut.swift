import Foundation

/// What a global shortcut does (2027-01-02).
public enum ShortcutAction: String, CaseIterable, Sendable {
    case openCard, goToAgent, muteCall

    public var title: String {
        switch self {
        case .openCard:  "Open the card"
        case .goToAgent: "Go to the agent waiting for you"
        case .muteCall:  "Mute the call"
        }
    }
}

/// One key with its modifiers (2027-01-02), and the key's name as the keyboard
/// had it when it was pressed: a layout's own letter can't be told later.
public struct KeyShortcut: Codable, Sendable, Equatable {
    public struct Modifiers: OptionSet, Codable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let control = Modifiers(rawValue: 1), option = Modifiers(rawValue: 2)
        public static let shift = Modifiers(rawValue: 4), command = Modifiers(rawValue: 8)
    }

    public let keyCode: UInt16
    public let modifiers: Modifiers
    public let key: String

    private static let named: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 76: "⌤", 117: "⌦", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19",
    ]

    /// Nil for a key that would take ordinary typing away from every app: it
    /// needs Control, Option or Command, unless it is a function key.
    public init?(keyCode: UInt16, modifiers: Modifiers, characters: String?) {
        let name = Self.named[keyCode] ?? characters?.uppercased() ?? ""
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)).isEmpty else { return nil }
        let isFunctionKey = name.count > 1 && name.hasPrefix("F")
        // Option alone types a character ("å"), with or without Shift.
        guard isFunctionKey || !modifiers.isDisjoint(with: [.control, .command]) else { return nil }
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = name
    }

    /// "⌃⌥N", in the menus' order.
    public var text: String {
        [(Modifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            .filter { modifiers.contains($0.0) }.map(\.1).joined() + key
    }

    public static func == (a: KeyShortcut, b: KeyShortcut) -> Bool {
        a.keyCode == b.keyCode && a.modifiers == b.modifiers
    }
}

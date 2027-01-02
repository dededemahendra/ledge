import Testing
import SwiftUI
import AppKit
@testable import SettingsKit

/// Every symbol a settings row or the sidebar names has its drawing, or one
/// typeset icon would sit among the hand-drawn ones.
@Test func everySettingsSymbolIsDrawn() throws {
    let sources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Sources/Ledge")
    var names: Set<String> = []
    for file in ["SettingsWindow", "SettingsPanes", "GitHubSettings", "AgentSettings"] {
        let text = try String(contentsOf: sources.appending(path: "\(file).swift"), encoding: .utf8)
        // A quoted word that is a real SF Symbol, less the exceptions below.
        for match in text.matches(of: /"([a-z0-9]+(?:\.[a-z0-9]+)*)"/) {
            names.insert(String(match.output.1))
        }
    }
    // Search words that happen to be symbols, and the list's own delete button.
    names.subtract(["cat", "pill", "keyboard", "minus.circle.fill"])
    let symbols = names.filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }
    #expect(symbols.count > 30)
    for symbol in symbols.sorted() {
        #expect(Doodle.named(symbol) != nil, "\(symbol) has no drawing")
    }
}

/// The line stays inside its square, its own width included.
@Test func everyDrawingFitsItsSquare() {
    let square = CGRect(x: 0, y: 0, width: Doodle.side, height: Doodle.side)
    for (name, doodle) in Doodle.all {
        let box = doodle.ink.boundingRect.insetBy(dx: -Doodle.lineWidth / 2, dy: -Doodle.lineWidth / 2)
        #expect(square.contains(box), "\(name): \(box)")
    }
}

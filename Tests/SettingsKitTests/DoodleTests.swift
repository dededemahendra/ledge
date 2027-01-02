import Testing
import SwiftUI
import AppKit
@testable import SettingsKit
@testable import NotchKit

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
    for (name, doodle) in Doodle.all.merging(Doodle.island, uniquingKeysWith: { first, _ in first }) {
        let box = doodle.levels.reduce(doodle.ink.boundingRect) { $0.union($1.boundingRect) }.insetBy(dx: -Doodle.lineWidth / 2, dy: -Doodle.lineWidth / 2)
        #expect(square.contains(box), "\(name): \(box)")
    }
}

/// No two menus or rows wear the same icon (2027-01-02, user's call). GitHub's
/// own pane repeats its sidebar icon as a picture, and the warning sign on a
/// problem is a mark; neither is a row.
@Test func noTwoSettingsShareAnIcon() throws {
    let sources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Sources/Ledge")
    var uses: [String: Int] = [:]
    for file in ["SettingsWindow", "SettingsPanes", "GitHubSettings", "AgentSettings"] {
        let text = try String(contentsOf: sources.appending(path: "\(file).swift"), encoding: .utf8)
        for line in text.split(separator: "\n") where !line.contains("SettingsIcon(symbol:")
            && !line.contains("Image(systemName:") && !line.contains("default:") {
            for match in line.matches(of: /"([a-z0-9]+(?:\.[a-z0-9]+)*)"/) where Doodle.named(String(match.output.1)) != nil {
                uses[String(match.output.1), default: 0] += 1
            }
        }
    }
    #expect(uses.count > 40)
    #expect(uses.filter { $0.value > 1 }.keys.sorted() == [])
}

/// Every symbol the island can name has its drawing too, a Focus of the user's
/// own aside (2027-01-02). The battery is drawn from its own shapes.
@Test func everyIslandSymbolIsDrawn() throws {
    let sources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Sources")
    var names: Set<String> = []
    for folder in ["NotchKit", "HUDService", "DeviceService", "CalendarService", "GitHubService", "FocusService", "UpdateService", "AgentService", "Ledge"] {
        let files = try FileManager.default.contentsOfDirectory(at: sources.appending(path: folder), includingPropertiesForKeys: nil)
        for file in files where file.pathExtension == "swift" && !file.lastPathComponent.contains("Settings") {
            for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
            where line.contains("ymbol") || line.contains("IslandIcon(") || line.contains("return \"") || line.contains("return (\"") {
                for match in line.matches(of: /"([a-z0-9]+(?:\.[a-z0-9]+)*)"/) { names.insert(String(match.output.1)) }
            }
        }
    }
    // A word a device's name is searched for, and one in a comment.
    names.subtract(["keyboard", "rectangle"])
    let symbols = names.filter { !$0.hasPrefix("battery.") && NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }
    #expect(symbols.count > 45)
    #expect(symbols.filter { Doodle.named($0) == nil }.sorted() == [])
}

@Test func aLevelLightsItsPartsInOrder() {
    func lit(_ level: Double?) -> [Bool] { (0..<3).map { DoodleView.isLit($0, of: 3, level: level) } }
    #expect(lit(nil) == [true, true, true])
    #expect(lit(0) == [false, false, false])
    #expect(lit(0.3) == [true, false, false])
    #expect(lit(0.5) == [true, true, false])
    #expect(lit(1) == [true, true, true])
}

import Testing
import Foundation
@testable import LedgeSettings

@Test func aShortcutReadsAsMenusWriteIt() {
    #expect(KeyShortcut(keyCode: 45, modifiers: [.option, .control], characters: "n")?.text == "⌃⌥N")
    #expect(KeyShortcut(keyCode: 49, modifiers: [.command, .shift], characters: " ")?.text == "⇧⌘Space")
    #expect(KeyShortcut(keyCode: 96, modifiers: [], characters: "\u{F708}")?.text == "F5")
}

@Test func aKeyThatTypesIsNoShortcut() {
    #expect(KeyShortcut(keyCode: 45, modifiers: [], characters: "n") == nil)
    #expect(KeyShortcut(keyCode: 45, modifiers: [.shift], characters: "N") == nil)
    #expect(KeyShortcut(keyCode: 45, modifiers: [.option], characters: "n") == nil)
    #expect(KeyShortcut(keyCode: 200, modifiers: [.command], characters: "") == nil)
}

@MainActor @Test func shortcutsPersistAndNeverClash() throws {
    let defaults = try #require(UserDefaults(suiteName: "ledge.tests.\(UUID().uuidString)"))
    let s = AppSettings(defaults: defaults)
    #expect(s.shortcuts.isEmpty, "none until picked")
    let keys = try #require(KeyShortcut(keyCode: 45, modifiers: [.control], characters: "n"))
    s.setShortcut(keys, for: .openCard)
    s.setShortcut(keys, for: .muteCall)
    #expect(s.shortcuts == [.muteCall: keys])
    #expect(AppSettings(defaults: defaults).shortcuts == [.muteCall: keys])
    s.setShortcut(nil, for: .muteCall)
    #expect(AppSettings(defaults: defaults).shortcuts.isEmpty)
}

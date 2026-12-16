import Testing
@testable import SettingsKit

@Test func anEmptyOrBlankQueryMatchesEverything() {
    #expect(SettingsSearch.matches("", title: "Media", keywords: []))
    #expect(SettingsSearch.matches("   ", title: "Media", keywords: []))
}

@Test func aQueryMatchesATitleOrAKeywordIgnoringCaseAndSpaces() {
    #expect(SettingsSearch.matches("med", title: "Media", keywords: []))
    #expect(SettingsSearch.matches("  MEDIA ", title: "Media", keywords: []))
    #expect(SettingsSearch.matches("spin", title: "Agents", keywords: ["claude", "spinner"]))
    #expect(SettingsSearch.matches("Claude", title: "Agents", keywords: ["claude", "spinner"]))
}

@Test func aQueryThatIsNeitherDoesNotMatch() {
    #expect(!SettingsSearch.matches("zzz", title: "Media", keywords: ["music"]))
    #expect(!SettingsSearch.matches("audio", title: "Calendar", keywords: ["meeting"]))
}

@Test func filteringKeepsTheOriginalOrderAndNeverInventsRows() {
    let rows = [("General", [String]()), ("Media", ["music"]), ("Calendar", ["meeting"])]
    let kept = SettingsSearch.filter(rows, query: "m", title: { $0.0 }, keywords: { $0.1 }).map(\.0)
    #expect(kept == ["Media", "Calendar"], "General has no m, Calendar has one in a keyword; the order is the sidebar's")
    #expect(SettingsSearch.filter(rows, query: "m", title: { $0.0 }).map(\.0) == ["Media"], "keywords are optional")
    #expect(SettingsSearch.filter(rows, query: "", title: { $0.0 }, keywords: { $0.1 }).count == 3)
    #expect(SettingsSearch.filter(rows, query: "music", title: { $0.0 }, keywords: { $0.1 }).map(\.0) == ["Media"])
}

// MARK: - Groups with a gap between them (2026-12-16)

@Test func groupingKeepsEachGroupsOrderAndOrdersGroupsByNumber() {
    let rows = [("General", 0), ("Media", 1), ("Island", 0), ("About", 2), ("Calendar", 1)]
    let groups = SettingsSearch.grouped(rows, group: { $0.1 }).map { $0.map(\.0) }
    #expect(groups == [["General", "Island"], ["Media", "Calendar"], ["About"]])
}

@Test func groupingDropsNothingAndInventsNoEmptyGroups() {
    #expect(SettingsSearch.grouped([Int](), group: { $0 }).isEmpty)
    let only = SettingsSearch.grouped([("A", 2), ("B", 2)], group: { $0.1 })
    #expect(only.count == 1 && only[0].count == 2, "a filtered-out group leaves no gap")
}

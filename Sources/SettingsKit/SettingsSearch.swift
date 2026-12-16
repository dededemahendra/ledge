import Foundation

/// The sidebar's search (2026-12-16): which sections a typed query keeps. A
/// section matches on its title or on a word for something inside it ("music"
/// finds Media), ignoring case and surrounding spaces; an empty query keeps
/// everything.
public enum SettingsSearch {
    public static func matches(_ query: String, title: String, keywords: [String]) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if needle.isEmpty { return true }
        return ([title] + keywords).contains { $0.localizedCaseInsensitiveContains(needle) }
    }

    public static func filter<T>(_ items: [T], query: String, title: (T) -> String,
                                 keywords: (T) -> [String] = { _ in [] }) -> [T] {
        items.filter { matches(query, title: title($0), keywords: keywords($0)) }
    }

    /// Splits `items` into groups by their number, groups in ascending order and
    /// each keeping its items' order, with no empty groups (2026-12-16): the
    /// sidebar leaves a gap between groups, and a search that empties one
    /// leaves no gap behind.
    public static func grouped<T>(_ items: [T], group: (T) -> Int) -> [[T]] {
        Dictionary(grouping: items, by: group).sorted { $0.key < $1.key }.map(\.value)
    }
}

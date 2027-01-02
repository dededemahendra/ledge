import Foundation

/// The downloads going now (2027-01-02). Pure: no clock, no files.
struct DownloadList: Sendable, Equatable {
    struct Item: Sendable, Equatable {
        let started: Date
        var file: URL?
        /// 0 to 1; nil while the size is unknown.
        var fraction: Double?
    }

    /// One over sooner than this is not worth a word.
    static let quiet: TimeInterval = 2

    private(set) var items: [UUID: Item] = [:]

    mutating func begin(_ id: UUID, now: Date) { items[id] = Item(started: now) }

    mutating func update(_ id: UUID, file: URL?, completed: Int64, total: Int64) {
        guard items[id] != nil else { return }
        if let file { items[id]?.file = file }
        items[id]?.fraction = total > 0 ? min(max(Double(completed) / Double(total), 0), 1) : nil
    }

    /// The item, if it went on long enough to have been on the island.
    mutating func end(_ id: UUID, now: Date) -> Item? {
        guard let item = items.removeValue(forKey: id), now.timeIntervalSince(item.started) >= Self.quiet else { return nil }
        return item
    }

    /// The one that started first, past the quiet seconds.
    func shown(now: Date) -> Item? {
        items.values.filter { now.timeIntervalSince($0.started) >= Self.quiet }.min { $0.started < $1.started }
    }

    /// The name it will have: browsers add their own ending while it comes
    /// in. Chrome's "Unconfirmed 457160" is no name at all.
    static func finalURL(_ url: URL) -> URL? {
        let partial = ["crdownload", "download", "part", "opdownload"].contains(url.pathExtension.lowercased())
        let final = partial ? url.deletingPathExtension() : url
        return partial && final.lastPathComponent.hasPrefix("Unconfirmed ") ? nil : final
    }
}

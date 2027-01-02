import Foundation
import OSLog

/// Follows browsers' downloads into ~/Downloads (2027-01-02) by the progress
/// they publish for Finder, and the note they send the Dock when one is done.
/// It reads no file and lists no folder, so macOS asks for no permission.
@MainActor
public final class DownloadMonitor {
    private static let log = Logger(subsystem: "com.dedemahendra.ledge", category: "downloads")
    private static let finished = Notification.Name("com.apple.DownloadFileFinished")

    public struct Shown: Sendable, Equatable {
        public let started: Date
        /// Nil until the browser has settled on one.
        public let name: String?
        public let fraction: Double?
    }

    /// A download of more than a moment is done, and where it is.
    public var onFinish: ((URL) -> Void)?
    public let folder: URL
    public private(set) var isOn = false

    private var list = DownloadList()
    private var observations: [UUID: [NSKeyValueObservation]] = [:]
    private var subscriber: Any?
    private var observer: (any NSObjectProtocol)?
    /// Done by its progress, its final name not heard yet.
    private var awaiting: [(item: DownloadList.Item, since: Date)] = []

    public init(folder: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Downloads")) {
        self.folder = folder
    }

    public func shown(now: Date) -> Shown? {
        list.shown(now: now).map { item in
            Shown(started: item.started, name: item.file.flatMap(DownloadList.finalURL)?.lastPathComponent, fraction: item.fraction)
        }
    }

    public func start() {
        guard !isOn else { return }
        isOn = true
        subscriber = Progress.addSubscriber(forFileURL: folder) { [weak self] progress in
            // Foundation calls both back on the main thread it was asked from.
            nonisolated(unsafe) let progress = progress
            let id = UUID()
            MainActor.assumeIsolated { self?.began(id, progress) }
            return { MainActor.assumeIsolated { self?.ended(id, progress) } }
        }
        observer = DistributedNotificationCenter.default().addObserver(forName: Self.finished, object: nil, queue: .main) { [weak self] note in
            guard let path = note.object as? String else { return }
            MainActor.assumeIsolated { self?.arrived(URL(fileURLWithPath: path), now: Date()) }
        }
    }

    public func stop() {
        if let subscriber { Progress.removeSubscriber(subscriber) }
        if let observer { DistributedNotificationCenter.default().removeObserver(observer) }
        subscriber = nil
        observer = nil
        list = DownloadList()
        observations = [:]
        awaiting = []
        isOn = false
    }

    /// A browser that sends no note: the name it had is the one, a second on.
    public func tick(now: Date) {
        for waiting in awaiting where now.timeIntervalSince(waiting.since) >= 1 {
            if let url = waiting.item.file.flatMap(DownloadList.finalURL) { onFinish?(url) }
        }
        awaiting.removeAll { now.timeIntervalSince($0.since) >= 1 }
    }

    private func began(_ id: UUID, _ progress: Progress) {
        guard isOn, progress.userInfo[.fileOperationKindKey] as? String == Progress.FileOperationKind.downloading.rawValue else { return }
        list.begin(id, now: Date())
        read(id, progress)
        let changed: @Sendable (Progress) -> Void = { [weak self] progress in
            nonisolated(unsafe) let progress = progress
            guard Thread.isMainThread else { return }
            MainActor.assumeIsolated { self?.read(id, progress) }
        }
        observations[id] = [
            progress.observe(\.fractionCompleted) { progress, _ in changed(progress) },
            progress.observe(\.totalUnitCount) { progress, _ in changed(progress) },
        ]
    }

    private func read(_ id: UUID, _ progress: Progress) {
        list.update(id, file: progress.userInfo[.fileURLKey] as? URL,
                    completed: progress.completedUnitCount, total: progress.totalUnitCount)
    }

    private func ended(_ id: UUID, _ progress: Progress) {
        observations[id] = nil
        read(id, progress)
        // Cancelled or broken off: it just goes.
        guard let item = list.end(id, now: Date()), progress.isFinished, !progress.isCancelled else { return }
        awaiting.append((item, Date()))
    }

    /// The browser's note, with the file's final place. Anyone can send one, so
    /// it counts only for a download that has just ended, in this folder.
    func arrived(_ url: URL, now: Date) {
        guard !awaiting.isEmpty, url.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path else { return }
        awaiting.removeFirst()
        onFinish?(url)
    }
}

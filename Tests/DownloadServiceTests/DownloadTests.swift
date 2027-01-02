import Foundation
import Testing
@testable import DownloadService

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@Test func aShortDownloadIsNeverShownAndALongOneIs() {
    var list = DownloadList()
    let a = UUID(), b = UUID()
    list.begin(a, now: t0)
    #expect(list.shown(now: t0 + 1) == nil)
    #expect(list.end(a, now: t0 + 1) == nil)
    list.begin(a, now: t0)
    list.begin(b, now: t0 + 1)
    list.update(a, file: nil, completed: 0, total: -1)
    #expect(list.shown(now: t0 + 5)?.fraction == nil, "no size yet")
    list.update(a, file: nil, completed: 1, total: 4)
    #expect(list.shown(now: t0 + 5)?.fraction == 0.25, "the first stays until it is done")
    #expect(list.end(a, now: t0 + 6) != nil)
    #expect(list.shown(now: t0 + 6)?.started == t0 + 1)
}

@Test func browsersEndingsComeOffTheName() {
    func name(_ file: String) -> String? { DownloadList.finalURL(URL(fileURLWithPath: "/d/\(file)"))?.lastPathComponent }
    #expect(name("report.zip.download") == "report.zip")
    #expect(name("report.zip.part") == "report.zip")
    #expect(name("report.zip") == "report.zip")
    #expect(name("Unconfirmed 457160.crdownload") == nil)
}

/// The real thing, from this process: what Foundation publishes comes back.
@MainActor @Test func publishedProgressIsHeardAndEndsWithTheBrowsersNote() async throws {
    let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: "ledge-d-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let monitor = DownloadMonitor(folder: folder)
    var done: [URL] = []
    monitor.onFinish = { done.append($0) }
    monitor.start()
    defer { monitor.stop() }
    monitor.arrived(folder.appending(path: "x.zip"), now: Date())
    #expect(done.isEmpty, "a note with no download behind it")
    let progress = Progress(parent: nil, userInfo: nil)
    progress.kind = .file
    progress.totalUnitCount = 4
    progress.setUserInfoObject(folder.appending(path: "Unconfirmed 1.crdownload"), forKey: .fileURLKey)
    progress.setUserInfoObject(Progress.FileOperationKind.downloading.rawValue, forKey: .fileOperationKindKey)
    progress.publish()
    try await Task.sleep(for: .seconds(1))
    progress.completedUnitCount = 2
    try await Task.sleep(for: .seconds(1.5))
    #expect(monitor.shown(now: Date())?.fraction == 0.5)
    progress.completedUnitCount = 4
    progress.unpublish()
    try await Task.sleep(for: .seconds(0.5))
    #expect(monitor.shown(now: Date()) == nil)
    monitor.arrived(URL(fileURLWithPath: "/etc/hosts"), now: Date())
    monitor.arrived(folder.appending(path: "report.zip"), now: Date())
    #expect(done == [folder.appending(path: "report.zip")])
}

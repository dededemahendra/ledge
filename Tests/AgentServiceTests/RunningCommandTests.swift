import AgentWire
import CallService
import Foundation
import Testing
@testable import AgentService

private let start = Date(timeIntervalSince1970: 1_800_000_000)

@MainActor private func monitor(front: @escaping () -> pid_t? = { nil }) -> CommandMonitor {
    CommandMonitor(frontmostPID: front, appFor: { pids in
        CallAppInfo(bundleID: "t", name: "T", pid: pids.last ?? 0)
    })
}

private func line(_ text: String, pid: Int32 = 9, stamp: Int64 = 1) throws -> Data {
    try JSONEncoder().encode(#require(RunningCommand.message(line: text, cwd: nil, pids: [pid], stamp: stamp)))
}

@MainActor @Test func aRunningCommandShowsUntilItsLineCloses() throws {
    let m = monitor()
    let reply = AgentReply()
    #expect(m.hold(try line("make test"), reply: reply, now: start))
    #expect(m.shown?.label == "make test")
    #expect(m.shown?.since == start.addingTimeInterval(-10), "it had already run ten seconds")
    reply.onClose?()
    #expect(m.shown == nil)
}

@MainActor @Test func itHidesWhileItsTerminalIsInFront() throws {
    var front: pid_t? = 9
    let m = monitor(front: { front })
    #expect(m.hold(try line("make test"), reply: AgentReply(), now: start))
    #expect(m.shown == nil)
    #expect(m.hold(try line("npm run build", pid: 7, stamp: 2), reply: AgentReply(), now: start))
    #expect(m.shown?.label == "npm run build")
    front = nil
    #expect(m.shown?.label == "make test" || m.shown?.label == "npm run build")
}

@MainActor @Test func aFinishedCommandIsNotHeldAndAMadeUpLabelIsDropped() throws {
    let m = monitor()
    let done = CommandMessage(label: "make test", status: 0, seconds: 20, cwd: nil, pids: [], stamp: 1)
    #expect(!m.hold(try JSONEncoder().encode(done), reply: AgentReply()))
    var odd = done
    odd.event = "running"
    odd.label = "curl -H secret"
    #expect(!m.hold(try JSONEncoder().encode(odd), reply: AgentReply()))
    #expect(RunningCommand.message(line: "vim a", cwd: nil, pids: [], stamp: 1) == nil)
}

@Test func anOlderBlockIsBroughtUpToDateWhereItStands() {
    let old = "a\n\n\(ShellHookBlock.begin)\nold\n\(ShellHookBlock.end)\nb\n"
    let new = ShellHookBlock.installing(into: old)
    #expect(new == "a\n\n" + ShellHookBlock.text + "b\n")
    #expect(ShellHookBlock.installing(into: new) == new)
}

// MARK: - Progress from scripts

private func progress(_ arguments: String...) throws -> Data {
    try JSONEncoder().encode(#require(ProgressMessage(arguments: arguments)))
}

@Test func progressReadsPercentsAndWords() {
    #expect(ProgressMessage(arguments: ["40", "Deploy"])?.fraction == 0.4)
    #expect(ProgressMessage(arguments: ["40%"])?.label == "Progress")
    #expect(ProgressMessage(arguments: ["100", "x"])?.state == .done)
    #expect(ProgressMessage(arguments: ["fail", "x"])?.state == .failed)
    for bad in [[], ["x"], ["-1"], ["101"], ["nan"], ["4", "a", "b"]] { #expect(ProgressMessage(arguments: bad) == nil) }
    #expect(ProgressMessage.trimmed("a\n\u{202E} b") == "a b")
    #expect(ProgressMessage.trimmed(String(repeating: "x", count: 99))?.count == 40)
}

@MainActor @Test func progressGoesOnUntilDoneOrSilent() throws {
    let m = ProgressMonitor()
    var ended: [String] = []
    m.onFinish = { ended.append("\($0) \($1)") }
    m.receive(try progress("10", "A"), now: start)
    m.receive(try progress("20", "B"), now: start.addingTimeInterval(1))
    #expect(m.latest?.label == "B")
    m.receive(try progress("done", "B"), now: start.addingTimeInterval(2))
    #expect(ended == ["B true"] && m.latest?.fraction == 0.1)
    m.tick(now: start.addingTimeInterval(899))
    #expect(m.latest != nil)
    m.tick(now: start.addingTimeInterval(901))
    #expect(m.latest == nil)
}

@MainActor @Test func theCommandIsALinkAndNeverOverwritesAFile() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "ledge-p-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let sockets = URL(fileURLWithPath: "/tmp/ledge-p-\(UInt32.random(in: 0...UInt32.max)).sock")
    let command = dir.appending(path: "bin/ledge")
    let m = ProgressMonitor(socket: sockets, helper: dir.appending(path: "h"), helperSource: nil, command: command)
    m.enable()
    #expect(m.isOn && m.problem == nil)
    #expect(try FileManager.default.destinationOfSymbolicLink(atPath: command.path) == dir.appending(path: "h").path)
    m.disable()
    #expect((try? FileManager.default.attributesOfItem(atPath: command.path)) == nil)
    try "mine".write(to: command, atomically: true, encoding: .utf8)
    m.enable()
    #expect(!m.isOn && m.problem != nil)
    m.disable()
    #expect(try String(contentsOf: command, encoding: .utf8) == "mine")
}

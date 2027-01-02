import Testing
import Foundation
import AgentWire
import CallService
@testable import AgentService

private let facts = AgentFacts(claudePID: nil, isHeadless: false, host: nil)
private let start = Date(timeIntervalSince1970: 1_800_000_000)


@MainActor private func monitor() -> AgentMonitor {
    let dir = FileManager.default.temporaryDirectory.appending(path: "ledge-a-\(UUID().uuidString)")
    let host = AgentHostLookup(name: { _ in "other" }, arguments: { _ in [] }, app: { _ in nil })
    let monitor = AgentMonitor(paths: AgentPaths(settingsFile: dir.appending(path: "s.json"), socket: dir.appending(path: "s"),
                                                 helper: dir.appending(path: "h"), helperSource: nil), host: host, listens: false)
    monitor.answers = true
    return monitor
}

@MainActor private func ask(_ monitor: AgentMonitor, _ stamp: Int64, agent: String? = nil, whole: String? = "make test") throws -> Bool {
    let message = AgentMessage(event: "PermissionRequest", session: "s", stamp: stamp, tool: "Bash", summary: "make test",
                               agent: agent, ask: whole)
    monitor.receive(message, facts: facts, now: start)
    return monitor.hold(try JSONEncoder().encode(message), reply: AgentReply())
}

@MainActor private func later(_ seconds: TimeInterval = 2) -> Date { start.addingTimeInterval(seconds) }

@MainActor @Test func anAnswerEndsTheWait() throws {
    let m = monitor()
    #expect(try ask(m, 5))
    let session = m.sessions.sessions[0]
    #expect(m.canAnswer(session))
    let hero = AgentPanelRows.card(m.sessions.sessions, now: start, canAnswer: m.canAnswer).hero
    #expect(hero?.ask == 5)
    #expect(hero?.detail == "Bash: make test")
    m.answer(session: "s", ask: 5, .allow, now: later())
    #expect(m.canAnswer(m.sessions.sessions[0]), "nothing the card doesn't show is answered")
    m.cardShows(session: "s", ask: 5, now: start)
    m.answer(session: "s", ask: 4, .allow, now: later())
    #expect(m.canAnswer(m.sessions.sessions[0]), "another ask's answer changes nothing")
    m.answer(session: "s", ask: 5, .allow, now: start.addingTimeInterval(0.1))
    #expect(m.canAnswer(m.sessions.sessions[0]), "a click meant for what was there before is ignored")
    m.answer(session: "s", ask: 5, .allow, now: later())
    #expect(m.sessions.sessions[0].state == .working)
    #expect(!m.canAnswer(m.sessions.sessions[0]))
}

@MainActor @Test func anAskThatDoesNotShowWholeIsNotHeld() throws {
    let m = monitor()
    #expect(try !ask(m, 5, whole: nil))
    #expect(AgentPanelRows.card(m.sessions.sessions, now: start, canAnswer: m.canAnswer).hero?.ask == nil)
    m.answers = false
    #expect(try !ask(m, 6))
}

@MainActor @Test func theTerminalAnsweringFirstTakesTheButtonsAway() throws {
    let m = monitor()
    #expect(try ask(m, 5))
    m.receive(AgentMessage(event: "PostToolUse", session: "s", stamp: 9, tool: "Bash"), facts: facts, now: later())
    #expect(!m.canAnswer(m.sessions.sessions[0]))
    #expect(m.sessions.sessions[0].state == .working)
}

@MainActor @Test func twoAgentsAsksAreAnsweredInTurn() throws {
    let m = monitor()
    #expect(try ask(m, 5, agent: "a"))
    #expect(try ask(m, 6, agent: "b", whole: "make build"))
    #expect(m.sessions.sessions[0].ask == "make build")
    m.cardShows(session: "s", ask: 6, now: start)
    m.answer(session: "s", ask: 6, .deny, now: later())
    #expect(m.sessions.sessions[0].ask == "make test")
    m.cardShows(session: "s", ask: 5, now: later())
    m.answer(session: "s", ask: 5, .allow, now: later(2.1))
    #expect(m.canAnswer(m.sessions.sessions[0]), "the older ask has only just come up")
    m.answer(session: "s", ask: 5, .allow, now: later(3))
    #expect(m.sessions.sessions[0].state == .working)
}

@MainActor private func waitFor(_ condition: () -> Bool) async {
    for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
}

@MainActor @Test func anAnswerTravelsBackOverTheSocket() async throws {
    let url = URL(fileURLWithPath: "/tmp/ledge-q-\(UInt32.random(in: 0...UInt32.max)).sock")
    var replies: [AgentReply] = []
    let listener = AgentListener(url: url, onAsk: { line, reply in
        guard line == Data("keep".utf8) else { return false }
        replies.append(reply)
        return true
    }, onLine: { _ in })
    try listener.start()
    defer { listener.stop() }
    func send(_ text: String, patience: TimeInterval = 5) -> Task<String?, Never> {
        Task.detached { AgentSocket.ask(Data((text + "\n").utf8), of: url, timeout: 1, patience: patience) }
    }
    let answered = send("keep")
    await waitFor { replies.count == 1 }
    replies[0].send("allow")
    #expect(await answered.value == "allow")
    // Not one to keep: let go at once.
    #expect(await send("other").value == nil)
    // Released: no answer.
    let released = send("keep")
    await waitFor { replies.count == 2 }
    replies[1].release()
    #expect(await released.value == nil)
    // A helper that gives up is noticed.
    var gone = false
    let impatient = send("keep", patience: 0.3)
    await waitFor { replies.count == 3 }
    replies[2].onClose = { gone = true }
    #expect(await impatient.value == nil)
    await waitFor { gone }
    #expect(gone)
}

@Test func theAskingHookWaitsAndTheOthersDoNot() {
    let helper = "/H/Ledge/ledge-agent-hook"
    let out = AgentHooks.installing(into: .object([]), helper: helper, answers: true)
    guard case .array(let groups)? = out["hooks"]?["PermissionRequest"], case .array(let hooks)? = groups[0]["hooks"] else {
        Issue.record("no hook"); return
    }
    #expect(hooks[0]["command"] == .string("[ -x '\(helper)' ] && '\(helper)' ask || true"))
    #expect(hooks[0]["async"] == nil)
    #expect(hooks[0]["timeout"] == .number("600"))
    #expect(AgentHooks.isInstalled(in: out, helper: helper, answers: true))
    #expect(!AgentHooks.isInstalled(in: out, helper: helper))
    let back = AgentHooks.installing(into: out, helper: helper)
    #expect(back == AgentHooks.installing(into: .object([]), helper: helper))
    #expect(AgentHooks.removing(from: out)["hooks"] == nil)
}

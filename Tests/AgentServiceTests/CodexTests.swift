import AgentWire
import Foundation
import Testing
@testable import AgentService

private let helper = "/Users/a/Ledge/ledge-agent-hook"

@Test func codexHooksGoBesideOthersAndComeOutWhole() throws {
    let before = try OrderedJSON.parse(Data(#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"other"}]}]}}"#.utf8))
    let after = AgentHooks.installing(into: before, helper: helper, answers: true, kind: .codex)
    #expect(AgentHooks.isInstalled(in: after, helper: helper, kind: .codex))
    #expect(!AgentHooks.isInstalled(in: after, helper: helper, kind: .claude))
    let text = String(decoding: after.written(), as: UTF8.self)
    #expect(text.contains("ledge-agent-hook' codex || true") && !text.contains("' ask"), "never an answer to Codex")
    #expect(text.contains("Interrupt") && !text.contains("StopFailure") && text.contains("other"))
    #expect(AgentHooks.removing(from: after, kind: .codex) == before)
}

@Test func aCodexLineSaysSoAndLeavesClaudesFolderAndTranscriptAlone() throws {
    let json = Data(#"{"session_id":"s","hook_event_name":"PermissionRequest","cwd":"/tmp/web","transcript_path":"/t.jsonl","tool_name":"Bash","tool_input":{"command":"ls"}}"#.utf8)
    let m = try #require(AgentTrim.message(hookJSON: json, environment: ["CLAUDE_PROJECT_DIR": "/other"], stamp: 1, pids: [], asks: true, kind: .codex))
    #expect(m.kind == .codex && m.project == "/tmp/web" && m.transcript == nil && m.ask == nil)
    let old = try JSONDecoder().decode(AgentMessage.self, from: Data(#"{"v":1,"event":"Stop","session":"s","stamp":1,"pids":[]}"#.utf8))
    #expect(old.kind == nil)
}

@Test func escInCodexEndsTheTurn() {
    var sessions = AgentSessions()
    let facts = AgentFacts(claudePID: nil, isHeadless: false, host: nil)
    func send(_ event: String, _ stamp: Int64) {
        var m = AgentMessage(event: event, session: "s", stamp: stamp, cwd: "/tmp/web")
        m.kind = .codex
        _ = sessions.apply(m, facts: facts, now: Date(timeIntervalSince1970: TimeInterval(stamp)))
    }
    send("UserPromptSubmit", 1)
    #expect(sessions.sessions.first?.state == .working && sessions.sessions.first?.kind == .codex)
    send("Interrupt", 2)
    #expect(sessions.sessions.first?.state == .idle)
    sessions.forget(AgentKind.codex)
    #expect(sessions.sessions.isEmpty)
}

@MainActor @Test func codexIsFoundByItsOwnNameAndExecIsHeadless() {
    func lookup(_ args: [String]) -> AgentHostLookup {
        AgentHostLookup(name: { $0 == 5 ? "codex" : "sh" }, arguments: { $0 == 5 ? args : ["sh"] }, app: { _ in nil })
    }
    #expect(lookup(["codex"]).facts(for: [4, 5, 6], kind: .codex) == AgentFacts(claudePID: 5, isHeadless: false, host: nil))
    #expect(lookup(["codex", "exec", "x"]).facts(for: [4, 5, 6], kind: .codex).isHeadless)
    #expect(!lookup(["codex", "-p", "work"]).facts(for: [4, 5], kind: .codex).isHeadless, "-p is Codex's profile")
}

@MainActor @Test func eachAgentsFileFollowsItsOwnSwitch() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "ledge-c-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let source = dir.appending(path: "source")
    try Data("x".utf8).write(to: source)
    let paths = AgentPaths(settingsFile: dir.appending(path: "settings.json"), socket: URL(fileURLWithPath: "/tmp/ledge-c.sock"),
                           helper: dir.appending(path: "Ledge/ledge-agent-hook"), helperSource: source, codexFile: dir.appending(path: "hooks.json"))
    let monitor = AgentMonitor(paths: paths, listens: false)
    let claude = AgentSettingsFile(url: paths.settingsFile), codex = AgentSettingsFile(url: dir.appending(path: "hooks.json"), kind: .codex)
    func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: dir.appending(path: name).path) }

    monitor.enable()
    #expect(claude.isInstalled(helper: paths.helper.path) && !exists("hooks.json"), "off: not even created")
    monitor.kinds = [.codex]
    monitor.enable()
    #expect(!claude.isInstalled(helper: paths.helper.path) && codex.isInstalled(helper: paths.helper.path))
    var line = AgentMessage(event: "UserPromptSubmit", session: "c", stamp: 1, cwd: "/tmp/web")
    monitor.receive(try JSONEncoder().encode(line))
    #expect(monitor.sessions.sessions.isEmpty, "Claude is off")
    line.kind = .codex
    monitor.receive(try JSONEncoder().encode(line))
    #expect(monitor.sessions.sessions.count == 1)
    monitor.disable()
    #expect(!codex.mentionsLedge() && monitor.status == .off)
}

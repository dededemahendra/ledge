import Foundation
import Darwin
import OSLog
import AgentWire
import CallService

public struct AgentPaths: Sendable {
    public let settingsFile: URL
    public let socket: URL
    public let helper: URL
    public let helperSource: URL?
    /// Codex's hooks.json (2027-01-02).
    public let codexFile: URL?

    public init(settingsFile: URL, socket: URL, helper: URL, helperSource: URL?, codexFile: URL? = nil) {
        self.codexFile = codexFile
        self.settingsFile = settingsFile
        self.socket = socket
        self.helper = helper
        self.helperSource = helperSource
    }

    public static var live: AgentPaths {
        let source = Bundle.main.bundleURL.appending(path: "Contents/MacOS/ledge-agent-hook")
        return AgentPaths(
            settingsFile: AgentSocket.home.appending(path: ".claude/settings.json"),
            socket: AgentSocket.socketURL(),
            helper: AgentSocket.helperURL(),
            helperSource: FileManager.default.fileExists(atPath: source.path) ? source : nil,
            codexFile: AgentSocket.home.appending(path: ".codex/hooks.json"))
    }
}

/// Claude Code sessions as Ledge sees them (2026-10-23): sets the hooks up,
/// listens, and keeps `sessions` current.
@MainActor
public final class AgentMonitor {
    public enum Status: Sendable, Equatable { case off, ready(lastHeard: Date?), problem(String) }

    private static let log = Logger(subsystem: "com.dedemahendra.ledge", category: "agents")

    public private(set) var status: Status = .off
    /// Switched off, but taking the hooks out failed: `status` says why (2026-10-23).
    public private(set) var hooksLeftBehind = false
    public private(set) var sessions = AgentSessions()
    public var onMoment: ((AgentMoment) -> Void)?
    public var onChange: (() -> Void)?

    private let paths: AgentPaths
    /// The settings file Ledge edits; tests swap in one that plays another writer.
    var settingsFile: AgentSettingsFile
    private let host: AgentHostLookup
    private let listens: Bool
    private var listener: AgentListener?
    private lazy var watchers = AgentWatchers(
        onExit: { [weak self] pid in self?.processExited(pid) },
        onLine: { [weak self] session, line in self?.transcriptLine(session: session, line: line) })
    private var lastHeard: Date?
    private var isEnabled = false
    /// Permission asks whose helper is waiting for the island's answer (2027-01-02).
    private struct OpenAsk {
        let message: AgentMessage
        let reply: AgentReply
    }
    /// The ask the card shows, and since when. One this new may have slid under
    /// a click meant for the one before it, whenever it was asked.
    static let settling: TimeInterval = 0.5
    private var shownAsk: (session: String, ask: Int64, since: Date)?
    private var asks: [OpenAsk] = []
    /// Whether the island may answer. Changing it takes effect at `enable()`.
    public var answers = false
    /// Whose sessions to follow (2027-01-02). Changing it takes effect at `enable()`.
    public var kinds: Set<AgentKind> = [.claude]
    private let codexFile: AgentSettingsFile?

    public init(paths: AgentPaths = .live, host: AgentHostLookup = .live, listens: Bool = true) {
        self.paths = paths
        self.settingsFile = AgentSettingsFile(url: paths.settingsFile)
        self.codexFile = paths.codexFile.map { AgentSettingsFile(url: $0, kind: .codex) }
        self.host = host
        self.listens = listens
    }

    /// Copy the helper, install the hooks, listen. Idempotent; also the Repair button.
    public func enable() {
        hooksLeftBehind = false
        guard let source = paths.helperSource else {
            fail("The helper is missing from Ledge.app")
            return
        }
        // A socket Ledge can't listen on installs nothing (2026-10-23).
        guard AgentListener.fits(paths.socket) else {
            fail("Your home folder's path is too long for Ledge's socket")
            return
        }
        do {
            try Self.installHelper(from: source, to: paths.helper)
        } catch {
            fail("Can't copy the helper: \(error.localizedDescription)")
            return
        }
        for file in [settingsFile, codexFile].compactMap(\.self) {
            let name = file.url.lastPathComponent
            guard kinds.contains(file.kind) else {
                sessions.forget(file.kind)
                guard file.mentionsLedge() else { continue }
                do { try file.uninstall() } catch {
                    fail("Can't remove Ledge's hooks: \(Self.reason(error, in: name))")
                    return
                }
                continue
            }
            do {
                try file.install(helper: paths.helper.path, answers: answers)
            } catch {
                fail(Self.describe(error, in: name))
                return
            }
            // Another program may have written the file over Ledge's change.
            guard file.isInstalled(helper: paths.helper.path, answers: answers) else {
                fail("Can't install Ledge's hooks: \(name) didn't keep them")
                return
            }
        }
        settleAsks()
        if listens {
            do {
                try startListening()
            } catch .inUse {
                fail("Another Ledge is listening for sessions")
                return
            } catch {
                fail("Can't listen for sessions: \(describe(error))")
                return
            }
        }
        isEnabled = true
        status = .ready(lastHeard: lastHeard)
        Self.log.info("agents enabled")
        onChange?()
    }

    /// Stop listening and remove Ledge's hooks. Hooks that can't be removed
    /// leave a problem, and Repair (this again) tries once more (2026-10-23).
    public func disable() {
        isEnabled = false
        stopListening()
        lastHeard = nil
        sessions = AgentSessions()
        hooksLeftBehind = false
        status = .off
        for file in [settingsFile, codexFile].compactMap(\.self) {
            // Codex's file is none of Ledge's business until it has hooks in it.
            if file.kind == .codex, !file.mentionsLedge() { continue }
            do { try file.uninstall() } catch {
                hooksLeftBehind = true
                status = .problem("Can't remove Ledge's hooks: \(Self.reason(error, in: file.url.lastPathComponent))")
                Self.log.error("could not remove hooks")
            }
        }
        if !hooksLeftBehind { Self.log.info("agents disabled") }
        onChange?()
    }

    /// Stop listening, keep the hooks (Ledge quitting).
    public func suspend() {
        isEnabled = false
        stopListening()
        sessions = AgentSessions()
    }

    /// One line from the socket (also the tests' and the probe's way in).
    public func receive(_ line: Data, now: Date = Date()) {
        guard let message = try? JSONDecoder().decode(AgentMessage.self, from: line), message.v == 1 else {
            Self.log.debug("dropped an unreadable line")
            return
        }
        // A session keeps the hooks it started with after its agent is switched off.
        let kind = message.kind ?? .claude
        guard kinds.contains(kind) else { return }
        receive(message, facts: host.facts(for: message.pids, kind: kind), now: now)
    }

    // MARK: - Answering (2027-01-02)

    /// A line whose helper may be waiting. True keeps it waiting: the ask is
    /// one the card can show whole, and its session now waits on it.
    func hold(_ line: Data, reply: AgentReply) -> Bool {
        guard answers, let message = try? JSONDecoder().decode(AgentMessage.self, from: line),
              let ask = message.ask, AgentAsk.isPlain(ask),
              sessions.sessions.contains(where: { $0.id == message.session && $0.askID == message.stamp && $0.ask != nil })
        else { return false }
        asks.append(OpenAsk(message: message, reply: reply))
        reply.onClose = { [weak self] in self?.askClosed(session: message.session, stamp: message.stamp) }
        onChange?()
        return true
    }

    /// Whether `session`'s ask can be answered from the island now.
    public func canAnswer(_ session: AgentSession) -> Bool {
        guard let id = session.askID, session.ask != nil else { return false }
        return asks.contains { $0.message.session == session.id && $0.message.stamp == id }
    }

    /// The card's word on which ask it shows, nil for none.
    public func cardShows(session: String?, ask: Int64?, now: Date = Date()) {
        guard let session, let ask else { shownAsk = nil; return }
        if shownAsk?.session != session || shownAsk?.ask != ask { shownAsk = (session, ask, now) }
    }

    /// Answers exactly the ask the card showed: one that has gone meanwhile,
    /// or given way to another, gets nothing.
    public func answer(session: String, ask: Int64, _ decision: AgentDecision, now: Date = Date()) {
        guard let i = asks.firstIndex(where: { $0.message.session == session && $0.message.stamp == ask }),
              let shownAsk, shownAsk.session == session, shownAsk.ask == ask,
              now.timeIntervalSince(shownAsk.since) >= Self.settling else { return }
        let open = asks.remove(at: i)
        open.reply.send(decision.rawValue)
        sessions.answered(session: session, next: asks.last { $0.message.session == session }?.message, now: now)
        Self.log.info("answered an ask from the island")
        onChange?()
    }

    /// Lets go of every waiting helper: the terminal's dialog answers.
    public func releaseAsks() {
        let open = asks
        asks = []
        for ask in open { ask.reply.release() }
    }

    /// The helper went away: answered in the terminal, or the session ended.
    private func askClosed(session: String, stamp: Int64) {
        asks.removeAll { $0.message.session == session && $0.message.stamp == stamp }
        onChange?()
    }

    /// Asks the session has moved past: the same agent went on, or it no longer waits.
    private func settleAsks(after message: AgentMessage? = nil) {
        let waiting = Set(sessions.sessions.filter { if case .waiting = $0.state { true } else { false } }.map(\.id))
        let done = asks.filter { open in
            if !waiting.contains(open.message.session) { return true }
            guard let message, message.session == open.message.session, message.agent == open.message.agent else { return false }
            return message.stamp > open.message.stamp && message.event != "Notification"
                && message.event != "PermissionRequest"
        }
        guard !done.isEmpty else { return }
        asks.removeAll { open in done.contains { $0.reply === open.reply } }
        for open in done { open.reply.release() }
    }

    /// The probe's way in: a message with made-up facts.
    public func receive(_ message: AgentMessage, facts: AgentFacts, now: Date = Date()) {
        let moment = sessions.apply(message, facts: facts, now: now)
        settleAsks(after: message)
        syncWatchers()
        lastHeard = now
        if isEnabled, case .ready = status { status = .ready(lastHeard: now) }
        Self.log.debug("received an event, \(self.sessions.sessions.count) sessions")
        if let moment { onMoment?(moment) }
        onChange?()
    }

    public func tick(now: Date) {
        let before = sessions
        sessions.forget(now: now)
        guard sessions != before else { return }
        settleAsks()
        syncWatchers()
        onChange?()
    }

    public func focus(sessionID: String) {
        guard let session = sessions.sessions.first(where: { $0.id == sessionID }) else { return }
        AgentWindows.focus(session)
    }

    public func isLooking(at session: AgentSession) -> Bool {
        AgentWindows.isLooking(at: session)
    }

    // MARK: - Internals

    /// Copies the helper beside its final place, strips the quarantine flag a
    /// downloaded Ledge passes on, and renames it over the old one, so a hook
    /// never finds the helper missing (2026-10-23).
    static func installHelper(from source: URL, to destination: URL) throws {
        let fm = FileManager.default
        let folder = destination.deletingLastPathComponent()
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = folder.appending(path: ".\(destination.lastPathComponent)-\(UUID().uuidString)")
        func check(_ result: Int32) throws {
            if result != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
        do {
            try fm.copyItem(at: source, to: temporary)
            if removexattr(temporary.path, "com.apple.quarantine", 0) != 0, errno != ENOATTR {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            try check(chmod(temporary.path, 0o755))
            try check(rename(temporary.path, destination.path))
        } catch {
            try? fm.removeItem(at: temporary)
            throw error
        }
    }

    /// A settings problem while installing, as the status line says it.
    private static func describe(_ problem: AgentSettingsFile.Problem, in file: String) -> String {
        switch problem {
        case .notAnObject: "Can't read \(file): it isn't a JSON object"
        case .unreadable(let reason), .unexpectedShape(let reason): "Can't read \(file): \(reason)"
        case .unwritable(let reason): "Can't write \(file): \(reason)"
        }
    }

    /// A settings problem while removing, after "Can't remove Ledge's hooks: ".
    private static func reason(_ problem: AgentSettingsFile.Problem, in file: String) -> String {
        switch problem {
        case .notAnObject: "\(file) isn't a JSON object"
        case .unreadable(let reason), .unexpectedShape(let reason), .unwritable(let reason): reason
        }
    }

    private func startListening() throws(AgentListener.Failure) {
        if listener?.isListening == true, FileManager.default.fileExists(atPath: paths.socket.path) { return }
        listener?.stop()
        let listener = AgentListener(url: paths.socket, onAsk: { [weak self] line, reply in
            guard let self, self.isEnabled else { return false }
            return self.hold(line, reply: reply)
        }, onLine: { [weak self] line in
            guard let self, self.isEnabled else { return }
            self.receive(line)
        })
        try listener.start()
        self.listener = listener
    }

    private func stopListening() {
        releaseAsks()
        listener?.stop()
        listener = nil
        watchers.stopAll()
    }

    private func syncWatchers() {
        watchers.sync(pids: sessions.claudePIDs, transcripts: sessions.transcriptsToWatch)
    }

    private func processExited(_ pid: Int32) {
        sessions.processExited(pid)
        settleAsks()
        syncWatchers()
        Self.log.debug("a claude process exited")
        onChange?()
    }

    private func transcriptLine(session: String, line: Data) {
        guard AgentTranscript.isInterrupt(line) else { return }
        sessions.interrupt(session: session, now: Date())
        settleAsks()
        syncWatchers()
        Self.log.debug("an interrupt was seen")
        onChange?()
    }

    private func fail(_ text: String) {
        isEnabled = false
        stopListening()
        status = .problem(text)
        Self.log.error("agents problem")
        onChange?()
    }

    private func describe(_ error: AgentListener.Failure) -> String {
        switch error {
        case .pathTooLong: "the socket path is too long"
        case .inUse: "another Ledge is listening"
        case .system(let reason): reason
        }
    }
}

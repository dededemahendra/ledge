import Foundation
import AgentWire
import CallService

/// What Ledge learned about a message's process, resolved outside the machine.
public struct AgentFacts: Sendable, Equatable {
    public let claudePID: Int32?
    public let isHeadless: Bool
    public let host: CallAppInfo?
    public init(claudePID: Int32?, isHeadless: Bool, host: CallAppInfo?) {
        self.claudePID = claudePID
        self.isHeadless = isHeadless
        self.host = host
    }
}

public struct AgentSession: Sendable, Equatable, Identifiable {
    public enum Waiting: Sendable, Equatable {
        case permission(String)
        case question(String?)
        case plan
        case input(String?)
    }
    public enum State: Sendable, Equatable {
        /// `took` is nil when no turn start is known: a session first heard at its Stop, or one already idle.
        case idle, working, waiting(Waiting), finished(took: TimeInterval?), failed(reason: String)
    }
    public let id: String
    public var name: String
    /// The name before any " 2" suffix, so a clash can be re-resolved.
    var baseName: String
    /// The project's folder name, for names and window titles.
    public var project: String
    /// The project's full path, for opening it (2026-10-23).
    public var projectPath: String
    public var transcript: String?
    public var host: CallAppInfo?
    public var claudePID: Int32?
    public var state: State
    public var stateSince: Date
    public var turnStart: Date?
    public var lastStamp: Int64
    public var lastEvent: Date
    /// What a working session is doing now ("Thinking", "Running make test").
    public var action: String?
    /// True when `action` is a shell command, which is drawn monospaced.
    public var actionIsCommand: Bool
    public internal(set) var kind = AgentKind.claude
    /// The subagent whose ask the session waits on; nil is the main thread.
    var waitingAgent: String?

    /// The permission ask it waits on, by the asking hook's stamp, and the
    /// whole of it when the island may answer (2027-01-02).
    public internal(set) var askID: Int64?
    public internal(set) var ask: String?

    /// A session as a preview or a test sample (2026-10-23).
    public init(id: String, name: String, project: String, projectPath: String = "", state: AgentSession.State,
                stateSince: Date = Date(), turnStart: Date? = nil) {
        let shown = AgentNames.display(name)
        self.id = id
        self.name = shown
        self.baseName = shown
        self.project = project
        self.projectPath = projectPath
        self.transcript = nil
        self.host = nil
        self.claudePID = nil
        self.state = state
        self.stateSince = stateSince
        self.turnStart = turnStart
        self.lastStamp = 0
        self.lastEvent = stateSince
        self.action = nil
        self.actionIsCommand = false
        self.waitingAgent = nil
    }

    init(id: String, name: String, baseName: String, project: String, projectPath: String = "", transcript: String?, host: CallAppInfo?,
         claudePID: Int32?, state: State, stateSince: Date, turnStart: Date?, lastStamp: Int64, lastEvent: Date,
         action: String? = nil, actionIsCommand: Bool = false) {
        self.id = id
        self.name = name
        self.baseName = baseName
        self.project = project
        self.projectPath = projectPath
        self.transcript = transcript
        self.host = host
        self.claudePID = claudePID
        self.state = state
        self.stateSince = stateSince
        self.turnStart = turnStart
        self.lastStamp = lastStamp
        self.lastEvent = lastEvent
        self.action = action
        self.actionIsCommand = actionIsCommand
        self.waitingAgent = nil
    }
}

public enum AgentMoment: Sendable, Equatable {
    case waiting(AgentSession), finished(AgentSession), failed(AgentSession)
}

/// The per-session state machine (2026-10-23). Pure: no clock, no processes.
public struct AgentSessions: Sendable, Equatable {
    public static let forgetAfter: TimeInterval = 3600
    private static let waitingNotifications: Set<String> = [
        "permission_prompt", "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input",
    ]
    private static let handled: Set<String> = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
        "PermissionRequest", "Notification", "Stop", "StopFailure", "Interrupt",
    ]

    public init() {}

    /// Most recently active first.
    public private(set) var sessions: [AgentSession] = []

    public mutating func apply(_ message: AgentMessage, facts: AgentFacts, now: Date) -> AgentMoment? {
        let existing = sessions.firstIndex { $0.id == message.session }
        if message.event == "SessionEnd" {
            if let existing { sessions.remove(at: existing) }
            return nil
        }
        guard !facts.isHeadless, Self.handled.contains(message.event) else { return nil }

        var session: AgentSession
        var needsName = existing == nil
        if let existing {
            session = sessions[existing]
            if message.stamp < session.lastStamp { return nil }
        } else {
            let base = Self.baseName(message)
            session = AgentSession(id: message.session, name: base, baseName: base,
                                   project: Self.projectName(message), projectPath: Self.projectPath(message) ?? "",
                                   transcript: message.transcript,
                                   host: nil, claudePID: nil, state: .idle, stateSince: now,
                                   turnStart: nil, lastStamp: message.stamp, lastEvent: now)
        }

        session.kind = message.kind ?? .claude
        session.lastStamp = message.stamp
        session.lastEvent = now
        if let transcript = message.transcript { session.transcript = transcript }
        if let path = Self.projectPath(message) {
            session.projectPath = path
            session.project = Self.projectName(message)
        }
        if let host = facts.host { session.host = host }
        if let pid = facts.claudePID { session.claudePID = pid }
        if let title = message.title.map(AgentNames.display), title != session.baseName {
            session.baseName = title
            needsName = true
        }

        let moment = transition(&session, message, now: now)

        sessions.removeAll { $0.id == session.id }
        if needsName { session.name = Self.freeName(for: session.baseName, among: sessions) }
        sessions.append(session)
        sortSessions()
        return moment.map { $0(session) }
    }

    /// Esc (2026-10-23). The stamp moves to now, so a hook the cancelled tool
    /// started before it (its PostToolUseFailure) comes too late to count.
    public mutating func interrupt(session id: String, now: Date) {
        guard let i = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[i].state = .idle
        sessions[i].stateSince = now
        sessions[i].turnStart = nil
        sessions[i].action = nil
        sessions[i].actionIsCommand = false
        sessions[i].waitingAgent = nil
        sessions[i].askID = nil
        sessions[i].ask = nil
        sessions[i].lastStamp = max(sessions[i].lastStamp, Int64(now.timeIntervalSince1970 * 1_000_000))
    }

    /// Answered on the island (2027-01-02): back to work, or on to `next`,
    /// another ask of the same session still open.
    mutating func answered(session id: String, next: AgentMessage?, now: Date) {
        guard let i = sessions.firstIndex(where: { $0.id == id }), case .waiting = sessions[i].state else { return }
        var session = sessions[i]
        if let next {
            _ = wait(&session, next, now: now)
            session.stateSince = now
            session.askID = next.stamp
            session.ask = next.ask
        } else {
            work(&session, now: now)
        }
        sessions[i] = session
    }

    /// Forgets every session of an agent that was switched off (2027-01-02).
    mutating func forget(_ kind: AgentKind) {
        sessions.removeAll { $0.kind == kind }
    }

    public mutating func processExited(_ pid: Int32) {
        sessions.removeAll { $0.claudePID == pid }
    }

    public mutating func forget(now: Date) {
        sessions.removeAll { session in
            switch session.state {
            case .working, .waiting: false
            case .idle, .finished, .failed: now.timeIntervalSince(session.stateSince) >= Self.forgetAfter
            }
        }
    }

    /// Sessions working or waiting, by id, with their transcript paths.
    public var transcriptsToWatch: [String: String] {
        var out: [String: String] = [:]
        for s in sessions {
            guard let path = s.transcript else { continue }
            switch s.state {
            case .working, .waiting: out[s.id] = path
            case .idle, .finished, .failed: break
            }
        }
        return out
    }

    public var claudePIDs: Set<Int32> { Set(sessions.compactMap(\.claudePID)) }

    // MARK: - The table

    private func transition(_ s: inout AgentSession, _ m: AgentMessage, now: Date) -> ((AgentSession) -> AgentMoment)? {
        switch m.event {
        case "SessionStart":
            // Auto-compaction restarts the session mid-turn: nothing changes (2026-10-23).
            if m.source == "compact" { return nil }
            set(&s, .idle, now: now)
            s.turnStart = nil
            clearAction(&s)
        case "UserPromptSubmit":
            set(&s, .working, now: now)
            s.turnStart = now
            s.action = "Thinking"
            s.actionIsCommand = false
        case "PreToolUse":
            if m.tool == "AskUserQuestion" || m.tool == "ExitPlanMode" { return wait(&s, m, now: now) }
            s.action = AgentNotice.action(tool: m.tool, summary: m.summary)
            s.actionIsCommand = m.tool == "Bash"
            // Another agent's tool keeps a wait; only the agent that asked ends it.
            if case .waiting = s.state, m.agent != s.waitingAgent { return nil }
            work(&s, now: now)
        case "PostToolUse", "PostToolUseFailure":
            // A tool ending only ends a wait (by the agent that asked) or keeps a
            // turn going; it never starts one (2026-10-23).
            switch s.state {
            case .working: work(&s, now: now)
            case .waiting where m.agent == s.waitingAgent: work(&s, now: now)
            case .waiting, .idle, .finished, .failed: break
            }
        case "PermissionRequest":
            let moment = wait(&s, m, now: now)
            s.askID = m.stamp
            // A plan and a question are answered where they can be read.
            if case .waiting(.permission) = s.state { s.ask = m.ask }
            return moment
        case "Notification":
            guard let kind = m.notification, Self.waitingNotifications.contains(kind) else { return nil }
            // Already waiting: keep the existing detail, which (e.g. "Bash: make test") is more specific than the notification's text.
            if case .waiting = s.state { return nil }
            enter(&s, .waiting(.input(m.message)), agent: m.agent, now: now)
            return { .waiting($0) }
        case "Stop":
            switch s.state {
            case .finished, .failed: return nil
            default: break
            }
            let took = s.turnStart.map { now.timeIntervalSince($0) }
            set(&s, .finished(took: took), now: now)
            s.turnStart = nil
            clearAction(&s)
            return { .finished($0) }
        case "Interrupt":
            set(&s, .idle, now: now)
            s.turnStart = nil
            clearAction(&s)
        case "StopFailure":
            switch s.state {
            case .finished, .failed: return nil
            default: break
            }
            set(&s, .failed(reason: m.error ?? ""), now: now)
            s.turnStart = nil
            clearAction(&s)
            return { .failed($0) }
        default:
            break
        }
        return nil
    }

    private func wait(_ s: inout AgentSession, _ m: AgentMessage, now: Date) -> ((AgentSession) -> AgentMoment)? {
        let kind: AgentSession.Waiting
        switch m.tool {
        case "AskUserQuestion": kind = .question(m.summary)
        case "ExitPlanMode": kind = .plan
        default:
            let tool = m.tool ?? (m.kind ?? .claude).name
            kind = .permission(m.summary.map { tool + ": " + $0 } ?? tool)
        }
        return enter(&s, .waiting(kind), agent: m.agent, now: now)
    }

    /// Enter waiting on `agent`'s ask; a moment only when coming from a state that was not waiting.
    @discardableResult
    private func enter(_ s: inout AgentSession, _ state: AgentSession.State, agent: String?,
                       now: Date) -> ((AgentSession) -> AgentMoment)? {
        var wasWaiting = false
        if case .waiting = s.state { wasWaiting = true }
        if s.turnStart == nil { s.turnStart = now }
        s.waitingAgent = agent
        s.askID = nil
        s.ask = nil
        if wasWaiting {
            s.state = state
            return nil
        }
        set(&s, state, now: now)
        return { .waiting($0) }
    }

    private func clearAction(_ s: inout AgentSession) {
        s.action = nil
        s.actionIsCommand = false
    }

    private func work(_ s: inout AgentSession, now: Date) {
        set(&s, .working, now: now)
        if s.turnStart == nil { s.turnStart = now }
    }

    private func set(_ s: inout AgentSession, _ state: AgentSession.State, now: Date) {
        if s.state != state { s.stateSince = now }
        s.state = state
        if case .waiting = state {} else {
            s.waitingAgent = nil
            s.askID = nil
            s.ask = nil
        }
    }

    // MARK: - Names and order

    /// The full path a message names, if any.
    private static func projectPath(_ m: AgentMessage) -> String? {
        m.project ?? m.cwd
    }

    /// The folder's name; "" for none, and for "/" (2026-10-23), whose last component is "/" itself.
    private static func projectName(_ m: AgentMessage) -> String {
        let name = ((projectPath(m) ?? "") as NSString).lastPathComponent
        return name == "/" ? "" : name
    }

    private static func baseName(_ m: AgentMessage) -> String {
        if let title = m.title { return AgentNames.display(title) }
        return AgentNames.display(projectName(m))
    }

    private static func freeName(for base: String, among others: [AgentSession]) -> String {
        let taken = Set(others.map(\.name))
        if !taken.contains(base) { return base }
        var n = 2
        while taken.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }

    /// Newest `lastEvent` first; on a tie the session just applied goes behind the others.
    private mutating func sortSessions() {
        sessions = sessions.enumerated().sorted { a, b in
            a.element.lastEvent != b.element.lastEvent ? a.element.lastEvent > b.element.lastEvent : a.offset < b.offset
        }.map(\.element)
    }
}

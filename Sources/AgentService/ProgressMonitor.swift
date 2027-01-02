import Foundation
import OSLog
import AgentWire

/// Progress from the user's scripts (2027-01-02): puts a `ledge` command in
/// `~/.local/bin`, listens on its own socket, and keeps what is going now.
@MainActor
public final class ProgressMonitor {
    public struct Item: Sendable, Equatable {
        public let label: String
        public let fraction: Double
        let heard: Date
    }

    private static let log = Logger(subsystem: "com.dedemahendra.ledge", category: "progress")
    /// A script that died says nothing more: its ring goes after this long.
    static let silence: TimeInterval = 15 * 60
    static let maxItems = 16

    public private(set) var problem: String?
    public private(set) var isOn = false
    /// A finished item: its label, and whether it went well.
    public var onFinish: ((String, Bool) -> Void)?
    private var items: [String: Item] = [:]

    private let socket: URL
    private let helper: URL
    private let helperSource: URL?
    private let command: URL
    private var listener: AgentListener?

    public init(socket: URL = AgentSocket.progressSocketURL(), helper: URL = AgentSocket.helperURL(),
                helperSource: URL? = AgentPaths.live.helperSource,
                command: URL = AgentSocket.home.appending(path: ".local/bin/ledge")) {
        self.socket = socket
        self.helper = helper
        self.helperSource = helperSource
        self.command = command
    }

    /// The one heard from last; nil with nothing going.
    public var latest: Item? { items.values.max { ($0.heard, $0.label) < ($1.heard, $1.label) } }
    public var count: Int { items.count }

    public func enable() {
        problem = nil
        guard AgentListener.fits(socket) else { return fail("Your home folder's path is too long for Ledge's socket") }
        do {
            if let helperSource { try AgentMonitor.installHelper(from: helperSource, to: helper) }
            try link()
        } catch {
            return fail("Can't add the ledge command: \(error.localizedDescription)")
        }
        do {
            if listener?.isListening != true || !FileManager.default.fileExists(atPath: socket.path) {
                listener?.stop()
                let listener = AgentListener(url: socket) { [weak self] line in self?.receive(line) }
                try listener.start()
                self.listener = listener
            }
        } catch {
            return fail("Can't listen for progress")
        }
        isOn = true
    }

    public func disable() {
        suspend()
        problem = nil
        if isOurs { try? FileManager.default.removeItem(at: command) }
    }

    /// Stop listening, keep the command (Ledge quitting).
    public func suspend() {
        listener?.stop()
        listener = nil
        items = [:]
        isOn = false
    }

    /// A click on the ring: enough of it.
    public func dismissLatest() {
        if let latest { items[latest.label] = nil }
    }

    public func tick(now: Date) {
        items = items.filter { now.timeIntervalSince($0.value.heard) < Self.silence }
    }

    func receive(_ line: Data, now: Date = Date()) {
        // Any local program can write here: the label is trimmed again.
        guard let message = try? JSONDecoder().decode(ProgressMessage.self, from: line), message.v == 1,
              message.fraction.isFinite, let label = ProgressMessage.trimmed(message.label) else {
            Self.log.debug("dropped an unreadable line")
            return
        }
        switch message.state {
        case .running:
            guard items[label] != nil || items.count < Self.maxItems else { return }
            items[label] = Item(label: label, fraction: min(max(message.fraction, 0), 1), heard: now)
        case .done, .failed:
            items[label] = nil
            onFinish?(label, message.state == .done)
        }
    }

    private var isOurs: Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: command.path)) == helper.path
    }

    /// A link to the helper, never over a file that is somebody else's.
    private func link() throws {
        if isOurs { return }
        let fm = FileManager.default
        if (try? fm.attributesOfItem(atPath: command.path)) != nil {
            throw CocoaError(.fileWriteFileExists, userInfo: [NSLocalizedDescriptionKey: "~/.local/bin/ledge is already there"])
        }
        try fm.createDirectory(at: command.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: command, withDestinationURL: helper)
    }

    private func fail(_ text: String) {
        suspend()
        problem = text
        Self.log.error("progress problem")
    }
}

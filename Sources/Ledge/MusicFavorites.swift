import AppKit
import NotchKit
import OSLog

/// The card's favourite star, for Apple Music (2026-09-29). The adapter has
/// no "love this track" command, so this goes through Music's scripting
/// interface (`favorited of current track`). Spotify has no local way to
/// like a track, so for every other source the star is `.unsupported`.
///
/// **Permission, in context only.** Sending Apple Events to Music makes
/// macOS ask once to let Ledge control Music. That prompt must come from a
/// tap on the star, never from a track change in the background — so
/// until the star has been tapped once (remembered in `UserDefaults`),
/// this never queries Music at all and the star shows `.unknown`, hollow.
/// After that first tap it keeps the state in step on every track change.
@MainActor
final class MusicFavorites {
    nonisolated private static let log = Logger(subsystem: "com.dedemahendra.ledge", category: "favorites")
    static let supportedBundleIdentifier = "com.apple.music"
    private static let syncedKey = "favorites.synced"

    private(set) var state: MediaPresentation.Favorite = .unsupported
    /// Fired on the main actor when `state` changes.
    var onChange: (() -> Void)?

    private var supported = false
    private var synced = UserDefaults.standard.bool(forKey: MusicFavorites.syncedKey)
    private var generation = 0

    /// A new track (or source). Re-reads the state only once the user has
    /// opted in by tapping the star.
    func trackChanged(bundleIdentifier: String?) {
        supported = bundleIdentifier?.lowercased() == Self.supportedBundleIdentifier
        guard supported else { set(.unsupported); return }
        set(.unknown)
        if synced { refresh() }
    }

    func toggle() {
        guard supported else { return }
        synced = true
        UserDefaults.standard.set(true, forKey: Self.syncedKey)
        run { try Self.toggled() }
    }

    private func refresh() {
        run { try Self.isFavorited() }
    }

    private func run(_ ask: @escaping @Sendable () throws -> Bool) {
        generation += 1
        let generation = self.generation
        Task { @MainActor [weak self] in
            let result = await Self.execute(ask)
            guard let self, generation == self.generation else { return }
            switch result {
            case true?:  self.set(.on)
            case false?: self.set(.off)
            case nil:    self.set(self.supported ? .unknown : .unsupported)
            }
        }
    }

    private func set(_ new: MediaPresentation.Favorite) {
        guard new != state else { return }
        state = new
        onChange?()
    }

    /// Off the main actor: an Apple Event can wait on Music for a while,
    /// and the first one blocks on the permission prompt. Nil when there is
    /// no answer: nothing is playing, or control was refused.
    private nonisolated static func execute(_ ask: @escaping @Sendable () throws -> Bool) async -> Bool? {
        await Task.detached(priority: .userInitiated) {
            do {
                return try ask()
            } catch {
                log.info("Music did not answer: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }.value
    }

    // MARK: - Asking Music

    // The events are made by hand (2027-01-02), not by compiling a script: for
    // each script macOS loads its malware rules into the app, 200 MB for a
    // moment, to ask one question.

    private nonisolated static func isFavorited() throws -> Bool {
        let answer = try send("getd")
        guard let value = answer.paramDescriptor(forKeyword: code("----")) else { throw CocoaError(.coderValueNotFound) }
        return value.booleanValue
    }

    private nonisolated static func toggled() throws -> Bool {
        let wanted = try !isFavorited()
        _ = try send("setd", value: NSAppleEventDescriptor(boolean: wanted))
        return try isFavorited()
    }

    /// Gets or sets `favorited of current track`.
    private nonisolated static func send(_ event: String, value: NSAppleEventDescriptor? = nil) throws -> NSAppleEventDescriptor {
        guard let music = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").first,
              let track = property("pTrk", of: .null()), let favorited = property("pLov", of: track)
        else { throw CocoaError(.featureUnsupported) }
        let message = NSAppleEventDescriptor(
            eventClass: code("core"), eventID: code(event),
            targetDescriptor: NSAppleEventDescriptor(processIdentifier: music.processIdentifier),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        message.setParam(favorited, forKeyword: code("----"))
        if let value { message.setParam(value, forKeyword: code("data")) }
        // As long as a script would wait: the first may sit under the prompt.
        let answer = try message.sendEvent(options: [.waitForReply], timeout: 120)
        if let number = answer.paramDescriptor(forKeyword: code("errn"))?.int32Value, number != 0 {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(number))
        }
        return answer
    }

    private nonisolated static func property(_ name: String, of object: NSAppleEventDescriptor) -> NSAppleEventDescriptor? {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code("prop")), forKeyword: code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code("prop")), forKeyword: code("form"))
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code(name)), forKeyword: code("seld"))
        record.setDescriptor(object, forKeyword: code("from"))
        return record.coerce(toDescriptorType: code("obj "))
    }

    private nonisolated static func code(_ four: String) -> FourCharCode {
        four.utf8.reduce(0) { $0 << 8 | FourCharCode($1) }
    }
}

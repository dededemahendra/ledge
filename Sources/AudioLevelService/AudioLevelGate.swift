import Foundation

/// When the tap may run (2026-12-16). Pure, like `BrowserVideoGate`: the
/// caller keeps the clock and the "unwanted since" mark.
///
/// The tap runs only while the switch is on, a source is playing, the island
/// is showing it, the screen is unlocked and no call holds the island. It
/// stays up for `stopDelay` once that stops holding, so a track change does
/// not tear it down and rebuild it; switching the setting off stops it at
/// once.
public enum AudioLevelGate {
    public static let stopDelay: TimeInterval = 2

    public struct Inputs: Sendable, Equatable {
        public var enabled: Bool
        public var playing: Bool
        public var mediaShown: Bool
        public var locked: Bool
        public var onCall: Bool

        public init(enabled: Bool, playing: Bool, mediaShown: Bool, locked: Bool, onCall: Bool) {
            self.enabled = enabled
            self.playing = playing
            self.mediaShown = mediaShown
            self.locked = locked
            self.onCall = onCall
        }

        public var wantsTap: Bool { enabled && playing && mediaShown && !locked && !onCall }
    }

    public enum Action: Sendable, Equatable { case start, stop, keep }

    public static func action(_ inputs: Inputs, running: Bool, unwantedSince: Date?, now: Date) -> Action {
        if inputs.wantsTap { return running ? .keep : .start }
        guard running else { return .keep }
        if !inputs.enabled { return .stop }
        guard let unwantedSince else { return .keep }
        return now.timeIntervalSince(unwantedSince) >= stopDelay ? .stop : .keep
    }
}

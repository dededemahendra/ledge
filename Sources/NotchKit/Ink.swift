import Observation
import SwiftUI
import Synchronization

/// Whether icons, rings, lines and bars are drawn by hand or plain (2027-01-02,
/// user's call: a choice). One for the whole app, the island, its previews and
/// Settings alike. A view that reads it in its body redraws when it changes.
public final class Ink: Observable, Sendable {
    public static let shared = Ink()

    private let registrar = ObservationRegistrar()
    private let plain = Mutex(false)

    public var isPlain: Bool {
        get {
            registrar.access(self, keyPath: \.isPlain)
            return plain.withLock { $0 }
        }
        set {
            guard plain.withLock({ $0 }) != newValue else { return }
            registrar.withMutation(of: self, keyPath: \.isPlain) { plain.withLock { $0 = newValue } }
        }
    }
}

extension Doodle {
    /// The drawing to show for a symbol: none when the user picked plain icons.
    public static func shown(_ symbol: String) -> Doodle? { Ink.shared.isPlain ? nil : named(symbol) }
}

private struct SweepsLyricsKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// Whether the light runs along the line being sung, or it is lit whole.
    var sweepsLyrics: Bool {
        get { self[SweepsLyricsKey.self] }
        set { self[SweepsLyricsKey.self] = newValue }
    }
}

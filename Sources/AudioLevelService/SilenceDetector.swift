import Foundation

/// Tells silence from a refused permission (2026-12-16). A tap macOS has not
/// allowed delivers digital zeros, and real music has a noise floor, so only
/// samples that are exactly zero for `window` seconds count as silent. Any
/// sound clears it at once.
public struct SilenceDetector: Sendable {
    public static let window: TimeInterval = 3
    private var zeroSince: Date?

    public init() {}

    /// Feed the loudest sample of each chunk; true once it has been zero for
    /// the whole window.
    public mutating func feed(peak: Float, at now: Date) -> Bool {
        guard peak == 0 else {
            zeroSince = nil
            return false
        }
        let since = zeroSince ?? now
        zeroSince = since
        return now.timeIntervalSince(since) >= Self.window
    }

    public mutating func reset() { zeroSince = nil }
}

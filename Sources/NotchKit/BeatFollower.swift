import Foundation

/// Finds the beats in a bass level (2026-12-16). A raw level that stays high
/// would hold the creature stretched in the air; a beat is the level jumping
/// above what it has just been. This keeps a slow running average and pulses
/// when the level rises over it, then lets the pulse die away fast, so a
/// steady sound settles to nothing and a regular beat keeps hopping.
struct BeatFollower {
    static let averageSeconds = 0.6
    static let releaseSeconds = 0.12
    static let gain: Float = 2.5

    private var average: Float = 0
    private var pulse: Float = 0

    /// `level` in 0...1 (anything else counts as 0), `dt` seconds since the
    /// last step; returns the pulse in 0...1.
    mutating func step(level: Float, dt: Double) -> Float {
        let level = level.isFinite ? min(max(level, 0), 1) : 0
        let dt = dt.isFinite ? max(dt, 0) : 0
        let onset = min(max((level - average) * Self.gain, 0), 1)
        average += (level - average) * Float(1 - exp(-dt / Self.averageSeconds))
        pulse = max(onset, pulse * Float(exp(-dt / Self.releaseSeconds)))
        return pulse
    }
}

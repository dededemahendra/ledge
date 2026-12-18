import Foundation
import Observation

/// What the island's bars read (2026-12-16): the latest band levels and
/// whether anything is listening. A class of its own, apart from
/// `NotchController`, so a 30 Hz update redraws only the bar views and not the
/// whole island. `AppModel` fills it from `AudioLevelService`, which `NotchKit`
/// cannot import; `State` mirrors that service's four cases.
@MainActor
@Observable
public final class AudioLevels {
    public enum State: Sendable, Equatable {
        /// Switched off, or nothing playing: no bars.
        case off
        /// Hearing the system's audio.
        case listening
        /// Playing, but every sample is zero: macOS may have refused.
        case silent
        /// The tap could not start.
        case unavailable
    }

    public private(set) var bands: [Float] = []
    public private(set) var state: State = .off

    public init() {}

    /// 0...1, jumps when the bass hits and dies away fast; 0 unless listening.
    /// What the creature hops to (2026-12-16).
    public private(set) var beat: Float = 0
    @ObservationIgnored private var follower = BeatFollower()
    @ObservationIgnored private var lastBandsAt: Date?

    public func set(bands: [Float], at now: Date = Date()) {
        self.bands = bands
        guard state == .listening, let low = bands.first else {
            resetBeat()
            return
        }
        let bass = max(low, bands.count > 1 ? bands[1] : 0)
        let dt = lastBandsAt.map { min(max(now.timeIntervalSince($0), 0), 0.2) } ?? 1.0 / 30
        lastBandsAt = now
        beat = follower.step(level: bass, dt: dt)
    }

    public func set(state: State) {
        self.state = state
        if state != .listening { resetBeat() }
    }

    private func resetBeat() {
        follower = BeatFollower()
        lastBandsAt = nil
        beat = 0
    }

    /// `bands` stretched or squeezed to `count` bars by linear interpolation,
    /// so the first and last bars keep the first and last bands. Nothing to
    /// stretch, or a count that is not positive, gives zeros or nothing.
    nonisolated public static func resample(_ bands: [Float], to count: Int) -> [Float] {
        guard count > 0 else { return [] }
        guard !bands.isEmpty else { return [Float](repeating: 0, count: count) }
        guard count > 1 else { return [bands.max() ?? 0] }
        guard bands.count > 1 else { return [Float](repeating: bands[0], count: count) }
        let step = Double(bands.count - 1) / Double(count - 1)
        return (0..<count).map { index in
            let position = Double(index) * step
            let low = min(Int(position), bands.count - 2)
            let fraction = Float(position - Double(low))
            return bands[low] + (bands[low + 1] - bands[low]) * fraction
        }
    }
}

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

    public func set(bands: [Float]) { self.bands = bands }
    public func set(state: State) { self.state = state }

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

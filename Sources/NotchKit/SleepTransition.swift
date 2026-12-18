import Foundation

/// An eased move of the creature's sleepiness between 0 (awake) and 1 (asleep)
/// (2026-12-16), so it drifts off or wakes up over `duration` seconds and never
/// snaps. Stateless per frame: `value(at:)` answers for any time, and turning
/// round halfway starts from wherever it is now, so there is no jump.
struct SleepTransition: Equatable {
    static let duration = 0.9

    var from: CGFloat
    var target: CGFloat
    var start: Date

    func value(at now: Date) -> CGFloat {
        let elapsed = now.timeIntervalSince(start)
        // A date this far from zero cannot tell a microsecond, so "the whole
        // duration later" can arrive a hair short; count that as done.
        if elapsed >= Self.duration - 1e-6 { return target }
        let progress = max(elapsed / Self.duration, 0)
        let eased = progress * progress * (3 - 2 * progress)   // smoothstep: slow at both ends
        return from + (target - from) * CGFloat(eased)
    }

    func retargeted(to newTarget: CGFloat, at now: Date) -> SleepTransition {
        SleepTransition(from: value(at: now), target: newTarget, start: now)
    }
}

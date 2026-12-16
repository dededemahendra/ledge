import Foundation

/// How the little creature in the ear holds itself at one instant (2026-12-16),
/// worked out from whether music plays, the bass if the audio visualizer is
/// listening, and the time. Pure, so its behaviour is tested without drawing.
///
/// Playing: it stretches and lifts with the bass, or bobs gently on its own
/// when nothing is listening, and blinks briefly every four seconds. Paused: it
/// is asleep with its eyes shut, breathing slowly.
struct CreaturePose: Equatable {
    /// Vertical scale of the body: 1 at rest, above 1 stretched, below squashed.
    var squash: CGFloat
    /// Points the body rises off the ground.
    var lift: CGFloat
    /// 0 eyes open, 1 shut.
    var eyesClosed: Float
    var asleep: Bool

    static let blinkEvery = 4.0
    static let blinkLasts = 0.15

    static func make(isPlaying: Bool, bass: Float?, time: Double) -> CreaturePose {
        guard isPlaying else {
            let breath = sin(time * 2 * .pi / 3.5)
            return CreaturePose(squash: 1 + 0.03 * CGFloat(breath), lift: 0, eyesClosed: 1, asleep: true)
        }
        let blink: Float = time.truncatingRemainder(dividingBy: blinkEvery) < blinkLasts ? 1 : 0
        if let bass {
            let level = bass.isFinite ? CGFloat(min(max(bass, 0), 1)) : 0
            return CreaturePose(squash: 1 + 0.15 * level, lift: 3 * level, eyesClosed: blink, asleep: false)
        }
        let bob = sin(time * 2 * .pi / 0.9)
        return CreaturePose(squash: 1 + 0.06 * CGFloat(bob), lift: 0.75 + 0.75 * CGFloat(bob), eyesClosed: blink, asleep: false)
    }
}

extension CreaturePose {
    /// The pose under Reduce Motion: no bounce, no breathing, no blinking. Awake
    /// with open eyes while music plays, asleep with shut ones when it does not.
    static func still(isPlaying: Bool) -> CreaturePose {
        CreaturePose(squash: 1, lift: 0, eyesClosed: isPlaying ? 0 : 1, asleep: !isPlaying)
    }
}

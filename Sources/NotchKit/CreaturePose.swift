import Foundation

/// What the creature makes of the news (2027-01-02): checks or a long command
/// that passed, or that failed.
public enum CreatureMood: Sendable, Equatable { case happy, panic }

/// How the little creature in the ear holds itself at one instant (2026-12-16),
/// worked out from whether music plays, the beat (`bass`, 0...1) if the audio
/// visualizer is listening, and the time. Pure, so its behaviour is tested without drawing.
///
/// Playing: it stretches and lifts with the bass, or bobs gently on its own
/// when nothing is listening; it blinks, glances side to side, twitches an ear,
/// wags its tail (faster with the beat), tilts to the rhythm, and opens its
/// mouth as if singing on strong bass. Paused: it is asleep with its eyes shut,
/// breathing slowly, and nothing else moves.
struct CreaturePose: Equatable {
    /// Vertical scale of the body: 1 at rest, above 1 stretched, below squashed.
    var squash: CGFloat
    /// Points the body rises off the ground.
    var lift: CGFloat
    /// 0 eyes open, 1 shut.
    var eyesClosed: Float
    var asleep: Bool
    /// Where the eyes look, -1 left to 1 right.
    var lookX: CGFloat = 0
    /// 0 to 1, a quick flick of the right ear.
    var earTwitch: CGFloat = 0
    /// -1 to 1, the tail's swing.
    var handWave: CGFloat = 0
    /// 0 closed to 1 wide open.
    var mouthOpen: CGFloat = 0
    /// Degrees the whole body leans, about its feet.
    var tilt: CGFloat = 0
    /// 0 to 1, eyes squeezed into happy arches.
    var eyesHappy: CGFloat = 0
    /// 0 to 1, eyes wide with alarm.
    var eyesWide: CGFloat = 0

    static let blinkEvery = 4.0
    static let blinkLasts = 0.15
    static let twitchEvery = 5.7
    static let twitchLasts = 0.2

    /// How sleepy it is, 0 awake to 1 asleep; in between it is drifting off or
    /// waking. `asleep` is true only at 1.
    var sleep: CGFloat = 0

    /// `sleep` blends the awake and asleep poses: nil means the end that
    /// `isPlaying` says (0 playing, 1 paused), a number in 0...1 a moment on the
    /// way between, so the view can ease from one to the other.
    static func make(isPlaying: Bool, bass: Float?, time: Double, sleep: CGFloat? = nil,
                     mood: CreatureMood? = nil, moodAmount: CGFloat = 1) -> CreaturePose {
        let raw = sleep ?? (isPlaying ? 0 : 1)
        let amount: CGFloat = raw.isFinite ? min(max(raw, 0), 1) : 0
        if amount >= 1 { return asleepPose(time: time) }
        var awake = awakePose(bass: bass, time: time)
        if let mood, moodAmount > 0 { awake = awake.mixed(with: moodPose(mood, time: time), amount: min(moodAmount, 1)) }
        if amount <= 0 { return awake }
        // Between: everything lively fades out and the eyes close together.
        let rest = 1 - amount
        let asleep = asleepPose(time: time)
        var pose = CreaturePose(
            squash: awake.squash + (asleep.squash - awake.squash) * amount,
            lift: awake.lift * rest,
            eyesClosed: awake.eyesClosed + (1 - awake.eyesClosed) * Float(amount),
            asleep: false
        )
        pose.lookX = awake.lookX * rest
        pose.earTwitch = awake.earTwitch * rest
        pose.handWave = awake.handWave * rest
        pose.mouthOpen = awake.mouthOpen * rest
        pose.tilt = awake.tilt * rest
        pose.eyesHappy = awake.eyesHappy * rest
        pose.eyesWide = awake.eyesWide * rest
        pose.sleep = amount
        return pose
    }

    /// Happy: a hop with both hands up and its eyes squeezed shut. Panic: low to
    /// the ground, eyes wide and darting, mouth open, hands flapping.
    private static func moodPose(_ mood: CreatureMood, time: Double) -> CreaturePose {
        switch mood {
        case .happy:
            let hop = CGFloat(abs(sin(time * .pi / 0.55)))
            var pose = CreaturePose(squash: 0.95 + 0.17 * hop, lift: 3 * hop, eyesClosed: 0, asleep: false)
            pose.handWave = CGFloat(sin(time * 2 * .pi / 0.55))
            pose.mouthOpen = 0.45
            pose.eyesHappy = 1
            return pose
        case .panic:
            var pose = CreaturePose(squash: 0.93 + 0.02 * CGFloat(sin(time * 2 * .pi / 0.3)), lift: 0, eyesClosed: 0, asleep: false)
            pose.handWave = CGFloat(sin(time * 2 * .pi / 0.35))
            pose.lookX = CGFloat(sin(time * 2 * .pi / 0.9))
            pose.tilt = 2 * CGFloat(sin(time * 2 * .pi / 0.45))
            pose.mouthOpen = 0.9
            pose.eyesWide = 1
            return pose
        }
    }

    /// Part of the way from this pose to another.
    private func mixed(with other: CreaturePose, amount: CGFloat) -> CreaturePose {
        func mix(_ key: KeyPath<CreaturePose, CGFloat>) -> CGFloat { self[keyPath: key] + (other[keyPath: key] - self[keyPath: key]) * amount }
        var pose = CreaturePose(squash: mix(\.squash), lift: mix(\.lift),
                                eyesClosed: eyesClosed + (other.eyesClosed - eyesClosed) * Float(amount), asleep: false)
        pose.lookX = mix(\.lookX)
        pose.earTwitch = mix(\.earTwitch)
        pose.handWave = mix(\.handWave)
        pose.mouthOpen = mix(\.mouthOpen)
        pose.tilt = mix(\.tilt)
        pose.eyesHappy = mix(\.eyesHappy)
        pose.eyesWide = mix(\.eyesWide)
        return pose
    }

    private static func asleepPose(time: Double) -> CreaturePose {
        let breath = sin(time * 2 * .pi / 3.5)
        var pose = CreaturePose(squash: 1 + 0.03 * CGFloat(breath), lift: 0, eyesClosed: 1, asleep: true)
        pose.sleep = 1
        return pose
    }

    private static func awakePose(bass: Float?, time: Double) -> CreaturePose {
        let blink: Float = time.truncatingRemainder(dividingBy: blinkEvery) < blinkLasts ? 1 : 0
        let twitchPhase = time.truncatingRemainder(dividingBy: twitchEvery)
        let twitch = twitchPhase < twitchLasts ? CGFloat(sin(twitchPhase / twitchLasts * .pi)) : 0
        let look = 0.9 * CGFloat(sin(time * 2 * .pi / 5.3))

        var pose: CreaturePose
        if let bass {
            let level = bass.isFinite ? CGFloat(min(max(bass, 0), 1)) : 0
            pose = CreaturePose(squash: 1 + 0.15 * level, lift: 3 * level, eyesClosed: blink, asleep: false)
            // A fixed period: changing it with the level would make the phase jump.
            pose.handWave = CGFloat(sin(time * 2 * .pi / 0.8)) * (0.6 + 0.4 * level)
            pose.mouthOpen = min(max((level - 0.55) / 0.45, 0), 1)
            pose.tilt = (2 + 4 * level) * CGFloat(sin(time * 2 * .pi / 0.9))
        } else {
            let bob = sin(time * 2 * .pi / 0.9)
            pose = CreaturePose(squash: 1 + 0.06 * CGFloat(bob), lift: 0.75 + 0.75 * CGFloat(bob), eyesClosed: blink, asleep: false)
            pose.handWave = 0.6 * CGFloat(sin(time * 2 * .pi / 1.1))
            pose.tilt = 4 * CGFloat(sin(time * 2 * .pi / 1.8))
        }
        pose.lookX = look
        pose.earTwitch = twitch
        return pose
    }


    /// The pose under Reduce Motion: no bounce, no breathing, no blinking, no
    /// glancing. Awake with open eyes while music plays, asleep with shut ones
    /// when it does not.
    static func still(isPlaying: Bool, mood: CreatureMood? = nil) -> CreaturePose {
        var pose = CreaturePose(squash: 1, lift: 0, eyesClosed: isPlaying ? 0 : 1, asleep: !isPlaying)
        pose.sleep = isPlaying ? 0 : 1
        if isPlaying, let mood {
            pose.eyesHappy = mood == .happy ? 1 : 0
            pose.eyesWide = mood == .panic ? 1 : 0
            pose.mouthOpen = mood == .panic ? 0.9 : 0
        }
        return pose
    }
}

/// The geometry of the creature's two little hands (2026-12-16).
enum CreatureHand {
    /// Where a hand's tip sits relative to where it grows from the body: up
    /// and out, further out when waved out (`wave` +1) and closer in when waved
    /// back (-1), never folding into the body. `side` is -1 for the left hand
    /// and 1 for the right, so one hand mirrors the other.
    static func tipOffset(side: CGFloat, wave: CGFloat) -> CGPoint {
        CGPoint(x: side * (3.5 + wave * 1.5), y: -6 - abs(wave) * 0.8)
    }
}

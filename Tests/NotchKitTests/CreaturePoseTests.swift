import Testing
import Foundation
@testable import NotchKit

@Test func pausedMeansAsleepAndBreathingSlowly() {
    for time in stride(from: 0.0, through: 10.0, by: 0.7) {
        let pose = CreaturePose.make(isPlaying: false, bass: 1, time: time)
        #expect(pose.asleep)
        #expect(pose.eyesClosed == 1)
        #expect(pose.lift == 0)
        #expect((0.97...1.03).contains(pose.squash), "breathing at \(time)s: \(pose.squash)")
    }
}

@Test func aLoudBassStretchesAndLiftsIt() {
    let quiet = CreaturePose.make(isPlaying: true, bass: 0, time: 1)
    let loud = CreaturePose.make(isPlaying: true, bass: 1, time: 1)
    #expect(loud.squash > quiet.squash)
    #expect(loud.lift > quiet.lift)
    #expect(!loud.asleep)
}

@Test func bassOutsideZeroToOneIsClamped() {
    #expect(CreaturePose.make(isPlaying: true, bass: 5, time: 1) == CreaturePose.make(isPlaying: true, bass: 1, time: 1))
    #expect(CreaturePose.make(isPlaying: true, bass: -1, time: 1) == CreaturePose.make(isPlaying: true, bass: 0, time: 1))
    #expect(CreaturePose.make(isPlaying: true, bass: .nan, time: 1) == CreaturePose.make(isPlaying: true, bass: 0, time: 1))
}

@Test func withoutAudioItBobsGentlyOnItsOwn() {
    let lifts = stride(from: 0.2, through: 3.0, by: 0.1).map {
        CreaturePose.make(isPlaying: true, bass: nil, time: $0).lift
    }
    #expect(lifts.allSatisfy { (0...1.5).contains($0) })
    #expect((lifts.max() ?? 0) - (lifts.min() ?? 0) > 0.5, "it should move, not stand still")
}

@Test func itBlinksBrieflyEveryFourSeconds() {
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 0.05).eyesClosed == 1)
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 0.5).eyesClosed == 0)
    #expect(CreaturePose.make(isPlaying: true, bass: 0.5, time: 4.05).eyesClosed == 1)
    #expect(CreaturePose.make(isPlaying: true, bass: 0.5, time: 3.9).eyesClosed == 0)
}

@Test func underReduceMotionItHoldsStill() {
    let awake = CreaturePose.still(isPlaying: true)
    #expect(!awake.asleep && awake.eyesClosed == 0 && awake.lift == 0 && awake.squash == 1)
    let asleep = CreaturePose.still(isPlaying: false)
    #expect(asleep.asleep && asleep.eyesClosed == 1 && asleep.lift == 0 && asleep.squash == 1)
}

// MARK: - More life (2026-12-16)

@Test func awakeItLooksAroundWithinRange() {
    let looks = stride(from: 0.0, through: 12.0, by: 0.2).map { CreaturePose.make(isPlaying: true, bass: nil, time: $0).lookX }
    #expect(looks.allSatisfy { (-1...1).contains($0) })
    #expect((looks.max() ?? 0) - (looks.min() ?? 0) > 0.8, "it should glance both ways")
}

@Test func theHandsWaveBothWaysAndStayInRange() {
    for bass in [nil, 0.2, 1.0] as [Float?] {
        let wags = stride(from: 0.0, through: 6.0, by: 0.05).map { CreaturePose.make(isPlaying: true, bass: bass, time: $0).handWave }
        #expect(wags.allSatisfy { (-1...1).contains($0) })
        #expect((wags.min() ?? 0) < -0.3 && (wags.max() ?? 0) > 0.3, "the hands should swing both ways at bass \(String(describing: bass))")
    }
}

@Test func theMouthOpensOnlyOnStrongBass() {
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 1).mouthOpen == 0)
    #expect(CreaturePose.make(isPlaying: true, bass: 0.3, time: 1).mouthOpen == 0)
    #expect(abs(CreaturePose.make(isPlaying: true, bass: 1, time: 1).mouthOpen - 1) < 1e-9)
    let half = CreaturePose.make(isPlaying: true, bass: 0.775, time: 1).mouthOpen
    #expect(half > 0.4 && half < 0.6)
}

@Test func anEarTwitchesBrieflyNowAndThen() {
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 0.1).earTwitch > 0.5)
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 1.0).earTwitch == 0)
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 5.8).earTwitch > 0.5)
}

@Test func itSwaysToTheBeatWithinAFewDegrees() {
    let tilts = stride(from: 0.0, through: 4.0, by: 0.05).map { CreaturePose.make(isPlaying: true, bass: 1, time: $0).tilt }
    #expect(tilts.allSatisfy { abs($0) <= 6.001 })
    #expect((tilts.max() ?? 0) > 3 && (tilts.min() ?? 0) < -3)
}

@Test func asleepEverythingElseIsStill() {
    for time in stride(from: 0.0, through: 8.0, by: 0.5) {
        let pose = CreaturePose.make(isPlaying: false, bass: 1, time: time)
        #expect(pose.lookX == 0 && pose.earTwitch == 0 && pose.handWave == 0 && pose.mouthOpen == 0 && pose.tilt == 0)
    }
    let still = CreaturePose.still(isPlaying: true)
    #expect(still.lookX == 0 && still.earTwitch == 0 && still.handWave == 0 && still.mouthOpen == 0 && still.tilt == 0)
}

// MARK: - Two hands (2026-12-16)

@Test func theLeftHandMirrorsTheRightAcrossTheBody() {
    for wave in stride(from: -1.0, through: 1.0, by: 0.25) {
        let right = CreatureHand.tipOffset(side: 1, wave: CGFloat(wave))
        let left = CreatureHand.tipOffset(side: -1, wave: CGFloat(wave))
        #expect(left.x == -right.x)
        #expect(left.y == right.y)
    }
}

@Test func aHandReachesUpAndOutAndSwingsFurtherOutWhenWavedOut() {
    for side in [-1.0, 1.0] {
        let calm = CreatureHand.tipOffset(side: CGFloat(side), wave: 0)
        let out = CreatureHand.tipOffset(side: CGFloat(side), wave: 1)
        let back = CreatureHand.tipOffset(side: CGFloat(side), wave: -1)
        #expect(calm.y <= -5.9, "the hand reaches up")
        #expect(abs(out.x) > abs(calm.x) && abs(calm.x) > abs(back.x), "side \(side): waving out reaches further out")
        #expect(abs(back.x) > 1, "a hand never folds into the body")
    }
}

// MARK: - Drifting off (2026-12-16)

@Test func halfAsleepIsHalfwayBetweenAwakeAndAsleep() {
    let awake = CreaturePose.make(isPlaying: true, bass: 1, time: 1.3, sleep: 0)
    let asleep = CreaturePose.make(isPlaying: true, bass: 1, time: 1.3, sleep: 1)
    let half = CreaturePose.make(isPlaying: true, bass: 1, time: 1.3, sleep: 0.5)
    #expect(abs(half.lift - awake.lift / 2) < 1e-9, "it settles down")
    #expect(abs(half.eyesClosed - 0.5 * (awake.eyesClosed + 1)) < 1e-6, "its eyes are half shut")
    #expect(abs(half.mouthOpen - awake.mouthOpen / 2) < 1e-9)
    #expect(abs(half.tilt - awake.tilt / 2) < 1e-9)
    #expect(half.sleep == 0.5 && !half.asleep)
    #expect(asleep.asleep && asleep.sleep == 1)
}

@Test func theEndsOfTheBlendAreTheAwakeAndAsleepPoses() {
    #expect(CreaturePose.make(isPlaying: true, bass: 0.7, time: 2, sleep: 0) == CreaturePose.make(isPlaying: true, bass: 0.7, time: 2))
    #expect(CreaturePose.make(isPlaying: true, bass: 0.7, time: 2, sleep: 1) == CreaturePose.make(isPlaying: false, bass: 0.7, time: 2))
}

@Test func sleepOutsideZeroToOneIsClamped() {
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 2, sleep: 7) == CreaturePose.make(isPlaying: true, bass: nil, time: 2, sleep: 1))
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 2, sleep: -3) == CreaturePose.make(isPlaying: true, bass: nil, time: 2, sleep: 0))
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 2, sleep: .nan) == CreaturePose.make(isPlaying: true, bass: nil, time: 2, sleep: 0))
}

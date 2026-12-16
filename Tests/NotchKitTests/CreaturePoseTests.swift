import Testing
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

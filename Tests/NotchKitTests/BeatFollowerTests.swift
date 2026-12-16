import Testing
import Foundation
@testable import NotchKit

private let frame = 1.0 / 30

@Test func aSteadyLoudSoundStopsPulsing() {
    var follower = BeatFollower()
    var pulse: Float = 1
    for _ in 0..<150 { pulse = follower.step(level: 0.8, dt: frame) }
    #expect(pulse < 0.05, "five seconds of the same level is not a beat: \(pulse)")
}

@Test func aSuddenHitAfterQuietPulsesHard() {
    var follower = BeatFollower()
    for _ in 0..<30 { _ = follower.step(level: 0, dt: frame) }
    #expect(follower.step(level: 0.9, dt: frame) > 0.8)
}

@Test func thePulseDiesAwayFastOnceTheHitIsOver() {
    var follower = BeatFollower()
    _ = follower.step(level: 0.9, dt: frame)
    var pulse: Float = 1
    for _ in 0..<15 { pulse = follower.step(level: 0, dt: frame) }   // half a second
    #expect(pulse < 0.1)
}

@Test func aRegularBeatKeepsPulsingAfterTheAverageSettles() {
    var follower = BeatFollower()
    var strongest: Float = 0
    for index in 0..<300 {   // ten seconds: 0.1 s hit, 0.3 s gap
        let hit = index % 12 < 3
        let pulse = follower.step(level: hit ? 0.9 : 0.1, dt: frame)
        if index > 180 { strongest = max(strongest, pulse) }
    }
    #expect(strongest > 0.5)
}

@Test func nonFiniteLevelsAndTimesAreHarmless() {
    var follower = BeatFollower()
    #expect(follower.step(level: .nan, dt: frame) == 0)
    #expect(follower.step(level: .infinity, dt: frame).isFinite)
    #expect(follower.step(level: 0.5, dt: 0).isFinite)
    #expect(follower.step(level: 0.5, dt: -1).isFinite)
}

@MainActor
@Test func audioLevelsReportsABeatOnAHit() {
    let levels = AudioLevels()
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    levels.set(state: .listening)
    levels.set(bands: [0, 0, 0], at: t0)
    levels.set(bands: [0.9, 0.9, 0.2], at: t0.addingTimeInterval(frame))
    #expect(levels.beat > 0.8)
    levels.set(state: .off)
    #expect(levels.beat == 0)
}

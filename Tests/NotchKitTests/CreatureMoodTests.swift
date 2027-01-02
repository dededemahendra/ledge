import Testing
@testable import NotchKit

@Test func goodNewsMakesItHopAndBadNewsMakesItStare() {
    let times = stride(from: 0.0, through: 2.0, by: 0.05)
    let happy = times.map { CreaturePose.make(isPlaying: true, bass: nil, time: $0, mood: .happy) }
    #expect(happy.allSatisfy { $0.eyesHappy == 1 && (0...3).contains($0.lift) })
    #expect((happy.map(\.lift).max() ?? 0) > 2.5)
    let panic = times.map { CreaturePose.make(isPlaying: true, bass: nil, time: $0, mood: .panic) }
    #expect(panic.allSatisfy { $0.eyesWide == 1 && $0.lift == 0 && $0.mouthOpen > 0.8 })
}

@Test func aMoodComesInGraduallyAndNeverWakesASleeper() {
    let calm = CreaturePose.make(isPlaying: true, bass: nil, time: 1.3)
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 1.3, mood: .panic, moodAmount: 0) == calm)
    #expect(CreaturePose.make(isPlaying: true, bass: nil, time: 1.3, mood: .panic, moodAmount: 0.5).eyesWide == 0.5)
    #expect(CreaturePose.make(isPlaying: false, bass: nil, time: 1.3, mood: .happy) == CreaturePose.make(isPlaying: false, bass: nil, time: 1.3))
    #expect(CreaturePose.still(isPlaying: true, mood: .happy).eyesHappy == 1)
    #expect(CreaturePose.still(isPlaying: false, mood: .happy).eyesHappy == 0)
}

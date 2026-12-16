import Testing
import Foundation
@testable import NotchKit

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@Test func aTransitionStartsAtFromAndEndsAtTarget() {
    let transition = SleepTransition(from: 0, target: 1, start: t0)
    #expect(transition.value(at: t0) == 0)
    #expect(transition.value(at: t0.addingTimeInterval(SleepTransition.duration)) == 1)
    #expect(transition.value(at: t0.addingTimeInterval(60)) == 1)
    #expect(transition.value(at: t0.addingTimeInterval(-5)) == 0)
}

@Test func itEasesInBetweenWithoutEverGoingBackwards() {
    let transition = SleepTransition(from: 0, target: 1, start: t0)
    var previous: CGFloat = -1
    for step in 0...30 {
        let value = transition.value(at: t0.addingTimeInterval(Double(step) / 30))
        #expect(value >= previous && (0...1).contains(value))
        previous = value
    }
    let middle = transition.value(at: t0.addingTimeInterval(SleepTransition.duration / 2))
    #expect(abs(middle - 0.5) < 0.01)
    // Slow at the ends: the first tenth of the time moves it by well under a tenth.
    #expect(transition.value(at: t0.addingTimeInterval(SleepTransition.duration / 10)) < 0.05)
}

@Test func changingYourMindMidwayContinuesFromWhereItIs() {
    let falling = SleepTransition(from: 0, target: 1, start: t0)
    let half = t0.addingTimeInterval(SleepTransition.duration * 0.4)
    let before = falling.value(at: half)
    let waking = falling.retargeted(to: 0, at: half)
    #expect(waking.value(at: half) == before, "no jump at the moment it turns round")
    #expect(waking.value(at: half.addingTimeInterval(SleepTransition.duration)) == 0)
    #expect(waking.value(at: half.addingTimeInterval(0.1)) < before)
}

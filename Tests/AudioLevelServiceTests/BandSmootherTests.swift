import Testing
@testable import AudioLevelService

@Test func attackIsFasterThanDecay() {
    var rising = BandSmoother()
    let up = rising.step([1], dt: 0.05)
    #expect(up[0] >= 0.6)

    var falling = BandSmoother()
    _ = falling.step([1], dt: 5)
    let down = falling.step([0], dt: 0.05)
    #expect(down[0] > 0.8)
}

@Test func decaysToNothing() {
    var smoother = BandSmoother()
    _ = smoother.step([1, 1], dt: 5)
    let later = smoother.step([0, 0], dt: 3)
    #expect(later.allSatisfy { $0 < 0.01 })
}

@Test func outputLengthFollowsTarget() {
    var smoother = BandSmoother()
    let three = smoother.step([0.5, 0.5, 0.5], dt: 0.03)
    let five = smoother.step([0.5, 0.5, 0.5, 0.5, 0.5], dt: 0.03)
    let none = smoother.step([], dt: 0.03)
    #expect(three.count == 3)
    #expect(five.count == 5)
    #expect(none.isEmpty)
}

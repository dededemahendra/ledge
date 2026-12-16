import Testing
import Foundation
@testable import NotchKit

@Test func theZsAppearOnlyOnceItIsMostlyAsleep() {
    #expect(CreatureSnore.marks(time: 1, sleep: 0).isEmpty)
    #expect(CreatureSnore.marks(time: 1, sleep: 0.5).isEmpty)
    #expect(CreatureSnore.marks(time: 1, sleep: 1).count == CreatureSnore.count)
    #expect(CreatureSnore.marks(time: .nan, sleep: 1).isEmpty)
    #expect(CreatureSnore.marks(time: 1, sleep: .nan).isEmpty)
}

@Test func eachZRisesGrowsAndFadesInAndOutOverItsLife() {
    // The first mark's whole life is one period; sample inside it.
    let life = stride(from: 0.05, to: CreatureSnore.period - 0.05, by: 0.05).map { CreatureSnore.marks(time: $0, sleep: 1)[0] }
    for (earlier, later) in zip(life, life.dropFirst()) {
        #expect(later.y < earlier.y, "it floats up")
        #expect(later.size > earlier.size, "it grows as it goes")
    }
    let peak = life.map(\.opacity).max() ?? 0
    #expect(peak > 0.5 && peak <= 1)
    #expect((life.first?.opacity ?? 1) < 0.2 && (life.last?.opacity ?? 1) < 0.2, "it fades in and out at the ends")
}

@Test func theThreeZsAreStaggeredSoTheyReadAsAStream() {
    for time in stride(from: 0.0, through: 6.0, by: 0.4) {
        let ys = Set(CreatureSnore.marks(time: time, sleep: 1).map { ($0.y * 100).rounded() })
        #expect(ys.count == CreatureSnore.count, "at \(time)s the marks are at different heights")
    }
}

@Test func theyFadeInWithTheSleepAndStayInsideTheFrame() {
    let drowsy = CreatureSnore.marks(time: 1.1, sleep: 0.8)
    let deep = CreatureSnore.marks(time: 1.1, sleep: 1)
    for (a, b) in zip(drowsy, deep) { #expect(a.opacity < b.opacity) }
    for time in stride(from: 0.0, through: 6.0, by: 0.1) {
        for mark in CreatureSnore.marks(time: time, sleep: 1) {
            #expect(mark.x >= 0 && mark.x <= 12, "x offset \(mark.x) must stay in the ear's frame")
            #expect(mark.y >= 0 && mark.y <= 20)
        }
    }
}

@Test func underReduceMotionOneZSitsStill() {
    #expect(CreatureSnore.stillMarks(sleep: 0).isEmpty)
    let one = CreatureSnore.stillMarks(sleep: 1)
    #expect(one.count == 1 && one[0].opacity > 0.3)
}

import Testing
import Foundation
@testable import AudioLevelService

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@Test func exactZerosForThreeSecondsReportSilent() {
    var detector = SilenceDetector()
    #expect(SilenceDetector.window == 3)
    let first = detector.feed(peak: 0, at: t0)
    let almost = detector.feed(peak: 0, at: t0.addingTimeInterval(2.9))
    let there = detector.feed(peak: 0, at: t0.addingTimeInterval(3))
    #expect(!first)
    #expect(!almost)
    #expect(there)
}

@Test func anySoundClearsItAtOnce() {
    var detector = SilenceDetector()
    _ = detector.feed(peak: 0, at: t0)
    let silent = detector.feed(peak: 0, at: t0.addingTimeInterval(5))
    let sound = detector.feed(peak: 0.001, at: t0.addingTimeInterval(5.1))
    // The three seconds start over from the next zero.
    let restart = detector.feed(peak: 0, at: t0.addingTimeInterval(5.2))
    let almost = detector.feed(peak: 0, at: t0.addingTimeInterval(8.1))
    let again = detector.feed(peak: 0, at: t0.addingTimeInterval(8.2))
    #expect(silent)
    #expect(!sound)
    #expect(!restart)
    #expect(!almost)
    #expect(again)
}

@Test func quietButNonZeroIsNotSilent() {
    var detector = SilenceDetector()
    var everSilent = false
    for second in 0..<10 {
        everSilent = detector.feed(peak: 1e-6, at: t0.addingTimeInterval(Double(second))) || everSilent
    }
    #expect(!everSilent)
}

@Test func resetForgetsTheRunOfZeros() {
    var detector = SilenceDetector()
    _ = detector.feed(peak: 0, at: t0)
    detector.reset()
    let after = detector.feed(peak: 0, at: t0.addingTimeInterval(4))
    #expect(!after)
}

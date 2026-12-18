import Testing
import Foundation
@testable import AudioLevelService

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func inputs(enabled: Bool = true, playing: Bool = true, mediaShown: Bool = true,
                    locked: Bool = false, onCall: Bool = false) -> AudioLevelGate.Inputs {
    .init(enabled: enabled, playing: playing, mediaShown: mediaShown, locked: locked, onCall: onCall)
}

@Test func wantsTapOnlyWhenEverythingHolds() {
    #expect(inputs().wantsTap)
    #expect(!inputs(enabled: false).wantsTap)
    #expect(!inputs(playing: false).wantsTap)
    #expect(!inputs(mediaShown: false).wantsTap)
    #expect(!inputs(locked: true).wantsTap)
    #expect(!inputs(onCall: true).wantsTap)
}

@Test func startsWhenWantedAndNotRunning() {
    #expect(AudioLevelGate.action(inputs(), running: false, unwantedSince: nil, now: t0) == .start)
}

@Test func doesNothingWhenNotWantedAndNotRunning() {
    #expect(AudioLevelGate.action(inputs(playing: false), running: false, unwantedSince: t0, now: t0.addingTimeInterval(60)) == .keep)
}

@Test func keepsRunningThroughATrackChange() {
    // Unwanted a second ago, wanted again now: the tap is never torn down.
    #expect(AudioLevelGate.action(inputs(), running: true, unwantedSince: t0, now: t0.addingTimeInterval(1)) == .keep)
}

@Test func stopsTwoSecondsAfterItStopsHolding() {
    #expect(AudioLevelGate.stopDelay == 2)
    let paused = inputs(playing: false)
    #expect(AudioLevelGate.action(paused, running: true, unwantedSince: t0, now: t0.addingTimeInterval(1.9)) == .keep)
    #expect(AudioLevelGate.action(paused, running: true, unwantedSince: t0, now: t0.addingTimeInterval(2)) == .stop)
}

@Test func unwantedWithNoStartTimeYetKeeps() {
    #expect(AudioLevelGate.action(inputs(playing: false), running: true, unwantedSince: nil, now: t0) == .keep)
}

@Test func stopsAtOnceWhenDisabled() {
    #expect(AudioLevelGate.action(inputs(enabled: false), running: true, unwantedSince: t0, now: t0) == .stop)
    #expect(AudioLevelGate.action(inputs(enabled: false), running: true, unwantedSince: nil, now: t0) == .stop)
}

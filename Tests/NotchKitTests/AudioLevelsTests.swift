import Testing
@testable import NotchKit

@Test func resampleKeepsLengthAndEnds() {
    let bands: [Float] = (0..<12).map { Float($0) / 11 }
    for count in [5, 20] {
        let out = AudioLevels.resample(bands, to: count)
        #expect(out.count == count)
        #expect(out.first == bands.first)
        #expect(out.last == bands.last)
    }
}

@Test func resampleOfNothingIsZeros() {
    #expect(AudioLevels.resample([], to: 5) == [0, 0, 0, 0, 0])
    #expect(AudioLevels.resample([0.5, 0.5], to: 0).isEmpty)
    #expect(AudioLevels.resample([0.5, 0.5], to: -1).isEmpty)
}

@Test func resampleToOneBarIsTheLoudestBand() {
    #expect(AudioLevels.resample([0.1, 0.9, 0.3], to: 1) == [0.9])
}

@Test func breathingStaysInRange() {
    for count in [1, 5, 20] {
        for phase in stride(from: 0.0, through: 3.0, by: 0.37) {
            let heights = LevelBars.breathingHeights(count: count, phase: phase)
            #expect(heights.count == count)
            #expect(heights.allSatisfy { $0 >= 0.1 && $0 <= 0.3 })
        }
    }
}

@MainActor
@Test func audioLevelsStartsOffAndKeepsWhatItIsGiven() {
    let levels = AudioLevels()
    #expect(levels.state == .off)
    #expect(levels.bands.isEmpty)
    levels.set(state: .listening)
    levels.set(bands: [0.2, 0.4])
    #expect(levels.state == .listening)
    #expect(levels.bands == [0.2, 0.4])
}

@Test func mirroredBarsPutTheLowestBandInTheMiddle() {
    let heights = LevelBars.mirroredHeights([0.9, 0.6, 0.4, 0.2, 0.1], count: 9)
    #expect(heights == [0.1, 0.2, 0.4, 0.6, 0.9, 0.6, 0.4, 0.2, 0.1])
}

@Test func mirroredBarsAreSymmetricForAnyCount() {
    for count in 0...12 {
        let heights = LevelBars.mirroredHeights([0.9, 0.6, 0.4, 0.2, 0.1, 0.05, 0], count: count)
        #expect(heights.count == count)
        #expect(heights == heights.reversed())
    }
}

@Test func mirroredBarsOfNothingAreZeros() {
    #expect(LevelBars.mirroredHeights([], count: 4) == [0, 0, 0, 0])
}

import Testing
import Foundation
@testable import AudioLevelService

private func sine(hz: Double, rate: Double = 48_000, count: Int = 1024, amplitude: Float = 0.1) -> [Float] {
    (0..<count).map { amplitude * Float(sin(2 * Double.pi * hz * Double($0) / rate)) }
}

@Test func aSineLandsInItsOwnBand() {
    var analyzer = SpectrumAnalyzer(sampleRate: 48_000)
    let levels = analyzer.levels(for: sine(hz: 1000))
    let own = analyzer.bandIndex(forFrequency: 1000)
    #expect(levels.count == 12)
    #expect(levels.indices.max(by: { levels[$0] < levels[$1] }) == own)
    for (index, value) in levels.enumerated() where index != own {
        #expect(levels[own] - value >= 0.2, "band \(index) is too close to the sine's own band")
    }
}

@Test func silenceGivesZeros() {
    var analyzer = SpectrumAnalyzer(sampleRate: 48_000)
    #expect(analyzer.levels(for: [Float](repeating: 0, count: 1024)) == [Float](repeating: 0, count: 12))
}

@Test func aLoudSineNeverExceedsOne() {
    var analyzer = SpectrumAnalyzer(sampleRate: 48_000)
    let levels = analyzer.levels(for: sine(hz: 440, amplitude: 1.0))
    #expect(levels.allSatisfy { (0...1).contains($0) })
    #expect(levels.max() == 1)
}

@Test func aShortOrEmptyBufferGivesZeros() {
    var analyzer = SpectrumAnalyzer(sampleRate: 48_000)
    for count in [0, 1, 500] {
        #expect(analyzer.levels(for: sine(hz: 1000, count: count)) == [Float](repeating: 0, count: 12), "\(count) samples")
    }
}

@Test func nonFiniteSamplesGiveZerosNotACrash() {
    var analyzer = SpectrumAnalyzer(sampleRate: 48_000)
    var samples = sine(hz: 1000)
    samples[10] = .nan
    samples[20] = .infinity
    #expect(analyzer.levels(for: samples) == [Float](repeating: 0, count: 12))
}

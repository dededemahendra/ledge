import Accelerate
import Foundation

/// Turns a short run of mono samples into band levels for the bars
/// (2026-12-16): a Hann-windowed FFT, `bandCount` log-spaced bands from
/// 60 Hz up to 12 kHz (kept under the Nyquist), each band's loudest bin on a
/// dB scale from -70 (0) to -10 (1). Anything it cannot read, such as too few
/// samples or a NaN, gives zeros rather than a guess.
///
/// Not thread-safe by itself; the meter feeds it from one queue.
public struct SpectrumAnalyzer: @unchecked Sendable {
    public let sampleRate: Double
    public let fftSize: Int
    public let bandCount: Int

    private static let lowestHz = 60.0
    private static let highestHz = 12_000.0
    private static let floorDB: Float = -70
    private static let ceilingDB: Float = -10

    private let setup: FFTSetupBox
    private let log2n: vDSP_Length
    private let window: [Float]
    private let windowSum: Float
    private let edges: [Double]
    private let bandBins: [ClosedRange<Int>]

    public init(sampleRate: Double, fftSize: Int = 1024, bandCount: Int = 12) {
        precondition(fftSize >= 16 && fftSize & (fftSize - 1) == 0, "fftSize must be a power of two")
        precondition(bandCount > 0)
        self.sampleRate = sampleRate
        self.fftSize = fftSize
        self.bandCount = bandCount
        log2n = vDSP_Length(fftSize.trailingZeroBitCount)
        setup = FFTSetupBox(log2n: log2n)
        var hann = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&hann, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        window = hann
        windowSum = hann.reduce(0, +)

        let top = min(Self.highestHz, sampleRate / 2 * 0.95)
        let ratio = pow(top / Self.lowestHz, 1 / Double(bandCount))
        let edges = (0...bandCount).map { Self.lowestHz * pow(ratio, Double($0)) }
        self.edges = edges

        let binWidth = sampleRate / Double(fftSize)
        let lastBin = fftSize / 2 - 1
        bandBins = (0..<bandCount).map { band in
            var low = Int((edges[band] / binWidth).rounded(.up))
            var high = Int((edges[band + 1] / binWidth).rounded(.down))
            if high < low {
                // A band narrower than one bin borrows the bin nearest its middle.
                low = Int(((edges[band] + edges[band + 1]) / 2 / binWidth).rounded())
                high = low
            }
            low = min(max(low, 1), lastBin)
            return low...min(max(high, low), lastBin)
        }
    }

    /// The band a frequency falls in; below the first or above the last
    /// edge gives the first or the last band.
    public func bandIndex(forFrequency hz: Double) -> Int {
        guard let above = edges.firstIndex(where: { $0 > hz }) else { return bandCount - 1 }
        return max(above - 1, 0)
    }

    public mutating func levels(for samples: [Float]) -> [Float] {
        let zeros = [Float](repeating: 0, count: bandCount)
        guard samples.count >= fftSize else { return zeros }
        let frame = samples.prefix(fftSize)
        guard frame.allSatisfy(\.isFinite) else { return zeros }

        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP.multiply(frame, window, result: &windowed)

        let half = fftSize / 2
        var real = [Float](repeating: 0, count: half)
        var imaginary = [Float](repeating: 0, count: half)
        var magnitudes = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { realBuffer in
            imaginary.withUnsafeMutableBufferPointer { imaginaryBuffer in
                var split = DSPSplitComplex(realp: realBuffer.baseAddress!, imagp: imaginaryBuffer.baseAddress!)
                windowed.withUnsafeBufferPointer { buffer in
                    buffer.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(setup.value, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
                // The packed real FFT is twice the plain one, so this reads as amplitude.
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(half))
            }
        }

        let range = Self.ceilingDB - Self.floorDB
        return bandBins.map { bins in
            let peak = magnitudes[bins].max() ?? 0
            guard peak.isFinite else { return 0 }
            let decibels = 20 * log10(max(peak / windowSum, 1e-9))
            return min(max((decibels - Self.floorDB) / range, 0), 1)
        }
    }
}

/// Frees the FFT setup when the last copy of an analyser goes.
private final class FFTSetupBox: @unchecked Sendable {
    let value: FFTSetup

    init(log2n: vDSP_Length) {
        guard let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            fatalError("vDSP_create_fftsetup failed for 2^\(log2n)")
        }
        value = setup
    }

    deinit { vDSP_destroy_fftsetup(value) }
}

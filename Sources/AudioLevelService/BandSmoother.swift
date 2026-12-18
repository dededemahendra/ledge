import Foundation

/// Makes the bars rise at once and fall gently (2026-12-16). Each band
/// approaches its target exponentially with the attack time constant when
/// rising and the decay one when falling, measured in real elapsed time so
/// a slow frame does not change how it looks.
public struct BandSmoother: Sendable {
    public var attack: Double
    public var decay: Double
    private var values: [Float] = []

    public init(attack: Double = 0.05, decay: Double = 0.35) {
        self.attack = attack
        self.decay = decay
    }

    public mutating func step(_ target: [Float], dt: Double) -> [Float] {
        if values.count != target.count {
            values = Array((values + [Float](repeating: 0, count: target.count)).prefix(target.count))
        }
        let dt = max(dt, 0)
        for index in target.indices {
            let seconds = target[index] > values[index] ? attack : decay
            let fraction = seconds > 0 ? Float(1 - exp(-dt / seconds)) : 1
            values[index] += (target[index] - values[index]) * fraction
        }
        return values
    }
}

import Foundation

/// One peripheral's charge now (2027-01-02): of a pair of buds, the lower one.
public struct PeripheralReading: Sendable, Equatable {
    public let name: String
    public let level: Int
    /// What Bluetooth says it is: "Mouse", "Keyboard", "Headphones"…
    public let kind: String?

    public init(name: String, level: Int, kind: String? = nil) {
        self.name = name
        self.level = level
        self.kind = kind
    }

    public var symbolName: String {
        let words = "\(name) \(kind ?? "")".lowercased()
        if words.contains("mouse") { return "magicmouse.fill" }
        if words.contains("keyboard") { return "keyboard.fill" }
        if words.contains("trackpad") { return "rectangle.and.hand.point.up.left.fill" }
        if words.contains("gamepad") || words.contains("controller") { return "gamecontroller.fill" }
        return DeviceEvent.glyph(name: name, transport: .bluetooth)
    }

    /// Bluetooth's list and the HID service's, each device once. A charging
    /// case doesn't count: it is not what stops the music.
    static func merged(bluetooth: [BluetoothPeripheral], hid: [PeripheralBattery.Candidate]) -> [PeripheralReading] {
        func lowest(_ levels: PeripheralLevels) -> Int? { [levels.main, levels.left, levels.right].compactMap(\.self).min() }
        var readings = bluetooth.filter(\.isConnected).compactMap { device in
            device.levels.flatMap(lowest).map { PeripheralReading(name: device.name, level: $0, kind: device.minorType) }
        }
        for candidate in hid {
            let product = candidate.product.lowercased()
            guard !readings.contains(where: { PeripheralBattery.matches(candidate: product, wanted: $0.name.lowercased()) }),
                  let level = lowest(candidate.levels) else { continue }
            readings.append(PeripheralReading(name: candidate.product, level: level))
        }
        return readings
    }
}

/// When a low peripheral is worth a word (2027-01-02): once at 20 %, once more
/// at 10 %, and not again until it has been charged. One device a round, the
/// lowest first, so two never talk over each other.
struct LowBatteryWatch: Sendable {
    static let marks = [10, 20]
    static let charged = 30
    private var told: [String: Int] = [:]

    mutating func update(_ readings: [PeripheralReading]) -> PeripheralReading? {
        for reading in readings where reading.level >= Self.charged { told[reading.name] = nil }
        let due = readings.compactMap { reading -> (reading: PeripheralReading, mark: Int)? in
            guard let mark = Self.marks.first(where: { reading.level <= $0 }), mark < told[reading.name] ?? .max else { return nil }
            return (reading, mark)
        }
        guard let next = due.min(by: { ($0.reading.level, $0.reading.name) < ($1.reading.level, $1.reading.name) }) else { return nil }
        told[next.reading.name] = next.mark
        return next.reading
    }
}

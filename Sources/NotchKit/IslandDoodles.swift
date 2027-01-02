import SwiftUI

/// An icon on the island, drawn by hand like the settings' (2027-01-02, user's
/// call). `size` is the point size an SF Symbol would have here; the drawing
/// takes the same room. A symbol with no drawing, which a Focus of the user's
/// own can name, shows itself. Takes the foreground style around it.
struct IslandIcon: View {
    let symbol: String
    let size: CGFloat
    /// For a symbol shown itself; a drawing has its one marker.
    var weight: Font.Weight = .medium
    /// 0...1: lights a drawing's waves or rays up to here. Nil lights them all.
    var level: Double?

    init(_ symbol: String, size: CGFloat, weight: Font.Weight = .medium, level: Double? = nil) {
        self.symbol = symbol
        self.size = size
        self.weight = weight
        self.level = level
    }

    /// A symbol stands taller than its point size; its square is this much larger.
    static let box: CGFloat = 1.35
    /// The marker never thins below this, or a small icon fades on black; on
    /// the tiniest, a badge's, it may, or the drawing closes up.
    static func thinnest(_ size: CGFloat) -> CGFloat { min(1.35, size * 0.2) }

    var body: some View {
        if let doodle = Doodle.shown(symbol) {
            DoodleView(doodle: doodle, size: size * Self.box, style: AnyShapeStyle(.foreground),
                       thinnest: Self.thinnest(size), level: level)
        } else {
            Image(systemName: symbol, variableValue: level)
                .font(.system(size: size, weight: weight))
        }
    }
}

/// The drawings only the island uses; it shares the rest with the settings.
extension Doodle {
    private static func mirrored(_ flat: [CGFloat]) -> [CGFloat] {
        flat.enumerated().map { $0.offset.isMultiple(of: 2) ? side - $0.element : $0.element }
    }

    private static func shifted(_ flat: [CGFloat], by dx: CGFloat) -> [CGFloat] {
        flat.enumerated().map { $0.offset.isMultiple(of: 2) ? $0.element + dx : $0.element }
    }

    private static let star: Path = {
        var flat: [CGFloat] = []
        let nudge: [CGFloat] = [0, 0.3, -0.3, 0.2, -0.1]
        for i in 0..<5 {
            let tip = CGFloat(i) * 2 * .pi / 5 - .pi / 2, dip = tip + .pi / 5
            flat += [12 + cos(tip) * (9.6 + nudge[i]), 12.7 + sin(tip) * (9.6 + nudge[i]),
                     12 + cos(dip) * 4.5, 12.7 + sin(dip) * 4.5]
        }
        return line(flat, closed: true)
    }()

    /// From the top, clockwise: the order a level lights them in.
    private static let rays: [Path] = (0..<8).map { i in
        let angle = CGFloat(i) * .pi / 4 - .pi / 2 + (i.isMultiple(of: 2) ? 0.04 : -0.04)
        return line([12 + cos(angle) * 7.5, 12 + sin(angle) * 7.5, 12 + cos(angle) * 10.3, 12 + sin(angle) * 10.3])
    }

    private static let speaker = line([1.7, 9.4, 4.8, 9.2, 9.2, 5, 9.4, 19, 4.9, 14.9, 1.8, 14.8], closed: true)
    private static let capsArrow = line([12, 2.9, 20.8, 11.7, 16.2, 11.9, 16.1, 15.9, 7.9, 16.1, 7.8, 11.8, 3.1, 11.9], closed: true)
    private static let crescent = curve([10.2, 3.2, 8.5, 7.4, 9.6, 12.4, 14, 15.6, 20.6, 14.9, 18, 19, 12.8, 21, 7, 19.4,
                                         3.4, 14.8, 3.8, 8.6, 6.6, 5], closed: true)

    private static let bud: [CGFloat] = [10, 6.4, 8.4, 4.4, 5.4, 4, 2.8, 5.8, 2.4, 8.8, 4, 11.2, 6.7, 11.8, 7, 19.2, 8.4, 20.4, 9.8, 19.2, 10.2, 11]
    private static let buds = Doodle(filled: [curve(bud, closed: true), curve(mirrored(bud), closed: true)])
    private static let leftBud = Doodle(filled: [curve(shifted(bud, by: 5.7), closed: true)])
    private static let rightBud = Doodle(filled: [curve(shifted(mirrored(bud), by: -5.7), closed: true)])
    private static let budCase = Doodle(
        filled: [box(3, 6, 21, 19, corner: 4.6)], [line([3.1, 11.2, 20.9, 11]), line([12, 14.8, 12.1, 15])])

    static let island: [String: Doodle] = [
        // Keys
        "speaker.wave.3.fill": Doodle(
            filled: [speaker],
            levels: [curve([12.4, 9.6, 13.4, 12, 12.3, 14.5]), curve([15.5, 7, 17.4, 12, 15.3, 17]), curve([18.6, 4.5, 21.6, 12, 18.4, 19.6])]),
        "speaker.slash.fill": Doodle(filled: [speaker], [line([14, 9, 20.4, 15.2]), line([20.3, 8.9, 14.1, 15.3])]),
        "sun.max.fill": Doodle(filled: [ring(12, 12, 4.4)], levels: rays),
        "capslock": Doodle([capsArrow, line([7.8, 20.5, 16.3, 20.3])]),

        // Time and calls
        "stopwatch": Doodle([ring(12, 13.4, 8, turn: 1), line([12, 13.6, 12.1, 9]), line([9.6, 2.5, 14.4, 2.4]),
                             line([12, 2.6, 12.1, 5.2]), line([18.8, 5.6, 20.2, 6.9])]),
        "circle": Doodle([ring(12, 12, 8.8, turn: 2)]),
        "circle.fill": Doodle(filled: [ring(12, 12, 7, turn: 2)]),
        "phone.down.fill": Doodle(
            filled: [curve([2.2, 13.4, 5, 9.6, 12, 7.8, 19, 9.5, 21.8, 13.3, 21.2, 15.8, 17.6, 15.6, 16, 14.9, 15.6, 12.4,
                            12, 11.8, 8.4, 12.5, 8, 15, 6.4, 15.7, 2.8, 15.9], closed: true)]),
        "mic.fill": Doodle(
            filled: [box(8.8, 2.8, 15.2, 13.8, corner: 3)],
            [curve([5.2, 11.2, 6.8, 15.6, 12, 17.6, 17.2, 15.6, 18.8, 11]), line([12, 17.7, 12.1, 21.2])]),
        "video.fill": Doodle(
            filled: [box(2.2, 6.2, 15.4, 17.8, corner: 2.4)],
            [line([15.6, 10.6, 21.5, 7.2, 21.6, 16.8, 15.6, 13.4])]),

        // Results
        "checkmark": Doodle([line([3.8, 12.8, 9.4, 18.8, 20.4, 5.4])]),
        "xmark": Doodle([line([4.8, 5, 19.2, 19.1]), line([19, 4.8, 5, 19.2])]),
        "exclamationmark": Doodle([line([12.1, 3, 11.9, 14.6]), line([12, 20, 12.1, 20.4])]),
        "xmark.circle.fill": Doodle(
            filled: [ring(12, 12, 9.2, turn: 4)], [line([8.6, 8.7, 15.4, 15.4]), line([15.3, 8.6, 8.7, 15.5])]),
        // Solid, alone of them all: it lies over the battery's own fill.
        "bolt.fill": Doodle(filled: [line([13.6, 2.6, 5, 13.4, 11.2, 13.6, 9.8, 21.4, 19, 10, 12.6, 9.8], closed: true)], wash: 1),

        // Music. Line and wash like every other icon (2027-01-02, user's call).
        "play.fill": Doodle(filled: [line([5.8, 3.4, 20.6, 11.8, 6, 20.7], closed: true)]),
        "pause.fill": Doodle(filled: [box(5, 4, 9.4, 20, corner: 1.3), box(14.4, 4.1, 18.8, 19.9, corner: 1.3)]),
        "forward.fill": Doodle(
            filled: [line([2, 5.6, 11.2, 11.9, 2.1, 18.4], closed: true), line([12.4, 5.5, 21.9, 12, 12.5, 18.5], closed: true)]),
        "backward.fill": Doodle(
            filled: [line([22, 5.6, 12.8, 11.9, 21.9, 18.4], closed: true), line([11.6, 5.5, 2.1, 12, 11.5, 18.5], closed: true)]),
        "shuffle": Doodle([
            curve([2.8, 6.8, 6.6, 7.2, 9.6, 10, 14, 15.8, 17.2, 17.2, 20.6, 17.2]), curve([2.8, 17.2, 6.4, 16.9, 9, 14.6]),
            curve([13.4, 9.2, 15.4, 7.5, 18, 6.8, 20.6, 6.8]),
            line([18.1, 4.1, 21, 6.8, 18.2, 9.5]), line([18.1, 14.5, 21, 17.2, 18.1, 19.9])]),
        "repeat": Doodle(loop),
        "repeat.1": Doodle(loop + [line([10.8, 10.7, 12.3, 9.7, 12.2, 14.5])]),
        "star": Doodle([star]),
        "star.fill": Doodle(filled: [star]),

        // Days
        "star.circle.fill": Doodle(filled: [star]),
        "calendar.circle.fill": all["calendar"]!,
        "gift.circle.fill": Doodle(
            filled: [line([4.2, 11.4, 19.8, 11.3, 19.5, 20.7, 4.5, 20.8], closed: true)],
            [box(2.7, 7.2, 21.3, 11.3, corner: 1), line([12, 7.3, 12.1, 20.7]),
             curve([12, 7, 8.2, 6.5, 7.2, 4, 9.4, 3, 12, 7]), curve([12, 7, 15.8, 6.4, 16.8, 3.9, 14.6, 3, 12, 7])]),

        // Devices
        "airpods.max": all["headphones"]!, "beats.headphones": all["headphones"]!,
        "airpods": buds, "airpods.pro": buds, "earbuds": buds,
        "beats.fitpro": buds, "beats.studiobuds": buds, "beats.powerbeatspro": buds,
        "airpodpro.left": leftBud, "airpod.gen3.left": leftBud,
        "airpodpro.right": rightBud, "airpod.gen3.right": rightBud,
        "airpodspro.chargingcase.wireless": budCase, "airpods.gen3.chargingcase.wireless": budCase,
        "speaker.wave.2": all["speaker.wave.2.fill"]!,
        "airplay.audio": Doodle(
            filled: [line([12, 14.4, 17.6, 20.8, 6.4, 20.9], closed: true)],
            [curve([5.4, 16.6, 3.2, 12, 4.8, 7, 12, 3.2, 19.2, 7, 20.8, 12, 18.6, 16.6]),
             curve([8.3, 13.6, 7.6, 10.6, 9.4, 8.2, 12, 7.5, 14.6, 8.2, 16.4, 10.6, 15.7, 13.6])]),
        "laptopcomputer": Doodle(filled: [box(4.2, 4.6, 19.8, 15.6, corner: 1.6)], [line([1.9, 19.3, 22.1, 19.1])]),
        "magicmouse.fill": Doodle(filled: [box(6.4, 2.5, 17.6, 21.5, corner: 5)], [line([12, 6, 12.1, 9.4])]),
        "keyboard.fill": Doodle(
            filled: [box(1.8, 5.6, 22.2, 18.4, corner: 2.2)],
            [line([5.8, 9.8, 6, 9.8]), line([9.9, 9.8, 10.1, 9.8]), line([14, 9.8, 14.2, 9.8]), line([18.1, 9.8, 18.3, 9.8]),
             line([7.8, 14.4, 16.3, 14.3])]),
        "rectangle.and.hand.point.up.left.fill": Doodle(
            filled: [box(2.4, 4.6, 21.6, 19.4, corner: 2.6)], [line([2.6, 15, 21.4, 14.8]), line([12, 15, 12.1, 19.2])]),
        "gamecontroller.fill": Doodle(
            filled: [curve([7, 6.8, 12, 7.6, 17, 6.7, 20.4, 9.4, 21.8, 15.6, 20.4, 18.6, 17.6, 17.8, 15.4, 14.9, 8.6, 15,
                            6.4, 17.9, 3.6, 18.6, 2.2, 15.6, 3.6, 9.4], closed: true)],
            [line([6.3, 11.1, 9.5, 11]), line([7.9, 9.5, 7.9, 12.6]), line([15.4, 12.2, 15.6, 12.3]), line([17.7, 10, 17.9, 10.1])]),

        // The Focus modes macOS starts with
        "moon": Doodle([crescent]),
        "person.fill": Doodle(
            filled: [ring(12, 7.3, 4.2), curve([3.8, 20.6, 4.6, 16.6, 8, 14.3, 12, 13.8, 16, 14.3, 19.4, 16.6, 20.2, 20.6, 12, 21], closed: true)]),
        "bed.double.fill": Doodle(
            filled: [line([2.6, 13, 21.4, 12.9, 21.5, 17.6, 2.5, 17.7], closed: true)],
            [line([2.6, 5.4, 2.5, 20.4]), line([21.4, 17.6, 21.5, 20.4]), box(5.2, 8.8, 11.4, 12.9, corner: 1.4)]),
        "car.fill": Doodle(
            filled: [line([2.4, 12.2, 5, 11.4, 7.2, 6.4, 16.8, 6.2, 19, 11.3, 21.6, 12.4, 21.5, 17.2, 2.5, 17.3], closed: true)],
            [line([5, 11.4, 19, 11.3]), ring(7, 17.8, 2), ring(17, 17.8, 2, turn: 3)]),
        "book.closed.fill": Doodle(filled: [box(4.4, 2.8, 19.6, 21.2, corner: 1.6)], [line([8.4, 3, 8.3, 21])]),
        "lanyardcard.fill": Doodle(
            filled: [box(4.2, 7.6, 19.8, 21.4, corner: 2)],
            [ring(12, 12.6, 2), line([8.4, 17.9, 15.6, 17.8]), line([8.6, 2.6, 12, 7.4, 15.4, 2.7])]),
    ]

    private static let loop: [Path] = [
        curve([3.2, 11.6, 3.8, 8.4, 6.8, 6.6, 12, 6.4, 20.2, 6.5]), line([17.4, 3.6, 20.5, 6.4, 17.5, 9.3]),
        curve([20.8, 12.4, 20.2, 15.6, 17.2, 17.4, 12, 17.6, 3.8, 17.5]), line([6.6, 14.7, 3.5, 17.6, 6.5, 20.4])]
}

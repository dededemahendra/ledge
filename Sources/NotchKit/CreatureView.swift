import SwiftUI

/// The little creature in the right ear (2026-12-16): a round, cat-eared blob
/// with two eyes and a touch of blush, drawn in one `Canvas` so there are no
/// assets. It stretches and hops with the bass when the audio visualizer is
/// listening, bobs gently on its own when it is not, blinks now and then, and
/// sleeps (eyes shut, a small "z") when the music pauses. `CreaturePose` decides
/// how it stands; this only draws it. Under Reduce Motion it holds still.
struct CreatureView: View {
    let levels: AudioLevels
    let isPlaying: Bool
    /// Good or bad news, for a few seconds (2027-01-02).
    let mood: CreatureMood?
    let color: Color
    let reduceMotion: Bool

    static let size = CGSize(width: 26, height: 20)

    // Spelled-out `State`, like every other in this module (no macro plugin).
    private var _transition: State<SleepTransition>
    private var transition: SleepTransition {
        get { _transition.wrappedValue }
        nonmutating set { _transition.wrappedValue = newValue }
    }

    /// How far into its mood it is, and which: the last one stays while it fades.
    private var _moodTransition = State(initialValue: SleepTransition(from: 0, target: 0, start: .distantPast))
    private var _lastMood = State<CreatureMood?>(initialValue: nil)

    init(levels: AudioLevels, isPlaying: Bool, mood: CreatureMood? = nil, color: Color, reduceMotion: Bool) {
        self.levels = levels
        self.isPlaying = isPlaying
        self.mood = mood
        self.color = color
        self.reduceMotion = reduceMotion
        let end: CGFloat = isPlaying ? 0 : 1
        _transition = State(initialValue: SleepTransition(from: end, target: end, start: .distantPast))
    }

    var body: some View {
        // Read here, not inside the timeline, so a new level redraws this view.
        // The beat, not the raw level: a level that stays high would hold it in the air.
        let bass: Float? = levels.state == .listening ? levels.beat : nil
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let pose = reduceMotion
                ? CreaturePose.still(isPlaying: isPlaying, mood: mood)
                : CreaturePose.make(
                    isPlaying: isPlaying, bass: bass, time: context.date.timeIntervalSinceReferenceDate,
                    sleep: transition.value(at: context.date),
                    mood: mood ?? _lastMood.wrappedValue, moodAmount: _moodTransition.wrappedValue.value(at: context.date)
                )
            let snoreTime: Double? = reduceMotion ? nil : context.date.timeIntervalSinceReferenceDate
            Canvas { canvas, size in draw(pose, in: &canvas, size: size, snoreTime: snoreTime) }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityHidden(true)
        // Drifting off or waking takes a moment, and turning round halfway
        // starts from wherever it has got to.
        .onChange(of: isPlaying) { _, playing in
            transition = transition.retargeted(to: playing ? 0 : 1, at: Date())
        }
        .onChange(of: mood, initial: true) { _, mood in
            if let mood { _lastMood.wrappedValue = mood }
            guard (mood == nil ? 0 : 1) != _moodTransition.wrappedValue.target else { return }
            _moodTransition.wrappedValue = _moodTransition.wrappedValue.retargeted(to: mood == nil ? 0 : 1, at: Date())
        }
    }

    /// `snoreTime` drives the floating "z"s; `nil` (Reduce Motion) draws one that holds still.
    func draw(_ pose: CreaturePose, in canvas: inout GraphicsContext, size: CGSize, snoreTime: Double? = nil) {
        let bodyWidth: CGFloat = 16
        let bodyHeight = 11 * pose.squash
        let bottom = size.height - pose.lift
        let top = bottom - bodyHeight
        // Centred, with room each side for a hand.
        let left = (size.width - bodyWidth) / 2
        let centre = left + bodyWidth / 2
        let fill = color.opacity(0.85)

        // Lean about the feet.
        canvas.translateBy(x: centre, y: bottom)
        canvas.rotate(by: .degrees(Double(pose.tilt)))
        canvas.translateBy(x: -centre, y: -bottom)

        // Two little hands wave from the lower sides, one out while the other
        // is back, so the cat looks like it is cheering the music on.
        var hands = Path()
        for side: CGFloat in [-1, 1] {
            let root = CGPoint(x: centre + side * (bodyWidth / 2 - 1.5), y: bottom - 2.5)
            let tip = CGPoint(
                x: root.x + CreatureHand.tipOffset(side: side, wave: side * pose.handWave).x,
                y: root.y + CreatureHand.tipOffset(side: side, wave: side * pose.handWave).y
            )
            hands.move(to: root)
            hands.addQuadCurve(to: tip, control: CGPoint(x: root.x + side * 4.5, y: root.y - 1))
        }
        let handsShape = hands.strokedPath(StrokeStyle(lineWidth: 2.2, lineCap: .round))

        // Body, ears and hands are one unioned path, filled once: translucent
        // fills laid over each other would show a lighter band where they overlap.
        var shape = Path(roundedRect: CGRect(x: left, y: top, width: bodyWidth, height: bodyHeight), cornerRadius: bodyHeight / 2.2)
        for side: CGFloat in [-1, 1] {
            let base = centre + side * 5.5
            // A twitch flicks the right ear's tip down and inward.
            let flick = side > 0 ? pose.earTwitch : 0
            var ear = Path()
            ear.move(to: CGPoint(x: base - side * 3, y: top + 3))
            ear.addLine(to: CGPoint(x: base + side * 0.5 - flick * 0.9, y: top - 3.5 + flick * 2))
            ear.addLine(to: CGPoint(x: base + side * 2.5, y: top + 3))
            ear.closeSubpath()
            shape = shape.union(ear)
        }
        shape = shape.union(handsShape)
        canvas.fill(shape, with: .color(fill))

        // Blush, then eyes (shut ones are a short happy curve).
        let eyeY = top + bodyHeight * 0.45
        for side: CGFloat in [-1, 1] {
            let x = centre + side * 3.4 + pose.lookX * 0.8
            canvas.fill(
                Path(ellipseIn: CGRect(x: centre + side * 5 - 1.2, y: eyeY + 2.6, width: 2.4, height: 1.6)),
                with: .color(Color(red: 1, green: 0.55, blue: 0.65).opacity(0.8))
            )
            // Eyes squint as they close and turn into a happy curve at the end, so
            // a drowsy cat is half-shut for a moment instead of switching.
            let shut = CGFloat(pose.eyesClosed)
            let curveAmount = min(max((shut - 0.5) / 0.5, 0), 1) * (1 - pose.eyesHappy)
            if pose.eyesHappy > 0 {
                var arch = Path()
                arch.move(to: CGPoint(x: x - 1.4, y: eyeY + 0.9))
                arch.addQuadCurve(to: CGPoint(x: x + 1.4, y: eyeY + 0.9), control: CGPoint(x: x, y: eyeY - 1.6))
                canvas.stroke(arch, with: .color(.black.opacity(pose.eyesHappy)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            }
            if curveAmount > 0 {
                var curve = Path()
                curve.move(to: CGPoint(x: x - 1.2, y: eyeY + 0.4))
                curve.addQuadCurve(to: CGPoint(x: x + 1.2, y: eyeY + 0.4), control: CGPoint(x: x, y: eyeY + 1.8))
                canvas.stroke(curve, with: .color(.black.opacity(curveAmount)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            }
            if curveAmount < 1 {
                let height = max(0.5, 3 * (1 - shut * 0.85)) + pose.eyesWide
                let width = 2.4 + 0.6 * pose.eyesWide
                canvas.fill(
                    Path(ellipseIn: CGRect(x: x - width / 2, y: eyeY + 0.1 - height / 2, width: width, height: height)),
                    with: .color(.black.opacity((1 - curveAmount) * (1 - pose.eyesHappy)))
                )
            }
        }

        // A small smile that gives way to a round open mouth as the beat hits,
        // blended so neither pops.
        if pose.sleep < 0.99 {
            let mouthY = eyeY + 3.2
            var smile = Path()
            smile.move(to: CGPoint(x: centre - 1.2, y: mouthY))
            smile.addQuadCurve(to: CGPoint(x: centre + 1.2, y: mouthY), control: CGPoint(x: centre, y: mouthY + 1.4))
            canvas.stroke(smile, with: .color(.black.opacity(0.7 * (1 - pose.mouthOpen) * (1 - pose.sleep))), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
            if pose.mouthOpen > 0.02 {
                let open = 0.6 + 2.4 * pose.mouthOpen
                canvas.fill(
                    Path(ellipseIn: CGRect(x: centre - 1.1, y: mouthY - 0.4, width: 2.2, height: open)),
                    with: .color(.black.opacity(min(1, pose.mouthOpen * 3)))
                )
            }
        }

        // "z z z": a stream of marks floating up from the ear while it sleeps.
        let marks = snoreTime.map { CreatureSnore.marks(time: $0, sleep: pose.sleep) } ?? CreatureSnore.stillMarks(sleep: pose.sleep)
        for mark in marks where mark.opacity > 0.01 {
            canvas.draw(
                Text("z").font(.system(size: mark.size, weight: .bold, design: .rounded)).foregroundStyle(color.opacity(mark.opacity)),
                at: CGPoint(x: centre + mark.x, y: mark.y)
            )
        }
    }
}

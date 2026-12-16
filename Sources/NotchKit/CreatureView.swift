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
    let color: Color
    let reduceMotion: Bool

    static let size = CGSize(width: 22, height: 20)

    var body: some View {
        // Read here, not inside the timeline, so a new level redraws this view.
        let bands = levels.bands
        let bass: Float? = levels.state == .listening && !bands.isEmpty ? max(bands[0], bands.count > 1 ? bands[1] : 0) : nil
        TimelineView(.animation(paused: reduceMotion)) { context in
            let pose = reduceMotion
                ? CreaturePose.still(isPlaying: isPlaying)
                : CreaturePose.make(isPlaying: isPlaying, bass: bass, time: context.date.timeIntervalSinceReferenceDate)
            Canvas { canvas, size in draw(pose, in: &canvas, size: size) }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityHidden(true)
    }

    private func draw(_ pose: CreaturePose, in canvas: inout GraphicsContext, size: CGSize) {
        let bodyWidth: CGFloat = 16
        let bodyHeight = 11 * pose.squash
        let bottom = size.height - pose.lift
        let top = bottom - bodyHeight
        let left = (size.width - bodyWidth) / 2
        let fill = color.opacity(0.85)

        // Body and ears are one unioned path, filled once: two translucent fills
        // would show a lighter band where the ears overlap the body.
        var shape = Path(roundedRect: CGRect(x: left, y: top, width: bodyWidth, height: bodyHeight), cornerRadius: bodyHeight / 2.2)
        for side: CGFloat in [-1, 1] {
            let base = size.width / 2 + side * 5.5
            var ear = Path()
            ear.move(to: CGPoint(x: base - side * 3, y: top + 3))
            ear.addLine(to: CGPoint(x: base + side * 0.5, y: top - 3.5))
            ear.addLine(to: CGPoint(x: base + side * 2.5, y: top + 3))
            ear.closeSubpath()
            shape = shape.union(ear)
        }
        canvas.fill(shape, with: .color(fill))

        // Blush, then eyes (shut ones are a short happy curve).
        let eyeY = top + bodyHeight * 0.45
        for side: CGFloat in [-1, 1] {
            let x = size.width / 2 + side * 3.4
            canvas.fill(
                Path(ellipseIn: CGRect(x: x + side * 1.6 - 1.2, y: eyeY + 2.6, width: 2.4, height: 1.6)),
                with: .color(Color(red: 1, green: 0.55, blue: 0.65).opacity(0.8))
            )
            if pose.eyesClosed >= 0.5 {
                var curve = Path()
                curve.move(to: CGPoint(x: x - 1.2, y: eyeY + 0.4))
                curve.addQuadCurve(to: CGPoint(x: x + 1.2, y: eyeY + 0.4), control: CGPoint(x: x, y: eyeY + 1.8))
                canvas.stroke(curve, with: .color(.black), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            } else {
                canvas.fill(Path(ellipseIn: CGRect(x: x - 1.2, y: eyeY - 1.4, width: 2.4, height: 3)), with: .color(.black))
            }
        }

        if pose.asleep {
            canvas.draw(
                Text("z").font(.system(size: 7, weight: .bold, design: .rounded)).foregroundStyle(color.opacity(0.6)),
                at: CGPoint(x: size.width - 1.5, y: 2.5)
            )
        }
    }
}

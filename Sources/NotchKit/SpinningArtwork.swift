import AppKit
import SwiftUI

/// Album art as a disc (2026-09-29, user's call: "make the cover spin like
/// a DVD"): the cover is clipped to a circle and turns slowly while music
/// plays, holds its angle the moment playback pauses, and resumes from
/// there. Used for both the ear's 20pt sleeve and the card's 56pt one.
///
/// Core Animation turns it (2027-01-02): turning it from here, thirty times a
/// second, redrew the whole island each time. The still cover lies under it,
/// for a picture of the island taken without a screen; `placeholder`, for a
/// song without a cover, does not turn. Still under Reduce Motion, always.
struct SpinningArtwork<Placeholder: View>: View {
    let image: NSImage?
    let size: CGFloat
    let isPlaying: Bool
    let reduceMotion: Bool
    @ViewBuilder let placeholder: Placeholder

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
                    .frame(width: size, height: size)
                    // Within the turning one's edge, or the two would fringe.
                    .clipShape(Circle().inset(by: 0.5))
                    .overlay { TurningDisc(image: image, isTurning: isPlaying && !reduceMotion) }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

private struct TurningDisc: NSViewRepresentable {
    let image: NSImage
    let isTurning: Bool

    func makeNSView(context: Context) -> TurningDiscView { TurningDiscView() }

    func updateNSView(_ view: TurningDiscView, context: Context) {
        view.show(image)
        view.turn(isTurning)
    }
}

final class TurningDiscView: NSView {
    /// One full turn every 12 s: a slow, deliberate spin that reads as a
    /// disc at rest-ish, not a vinyl at 33 rpm.
    static let secondsPerRevolution: Double = 12
    private static let key = "turn"

    private let disc = CALayer()
    private var image: NSImage?
    private(set) var isTurning = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        disc.contentsGravity = .resizeAspectFill
        disc.masksToBounds = true
        disc.minificationFilter = .trilinear
        layer?.addSublayer(disc)
    }

    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let side = min(bounds.width, bounds.height)
        disc.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
        disc.cornerRadius = side / 2
        CATransaction.commit()
    }

    func show(_ image: NSImage) {
        guard image !== self.image else { return }
        self.image = image
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.contents = image.cgImage(forProposedRect: nil, context: nil, hints: nil) ?? image
        CATransaction.commit()
    }

    func turn(_ on: Bool) {
        guard on != isTurning else { return }
        isTurning = on
        let angle = (disc.presentation() ?? disc).value(forKeyPath: "transform.rotation.z") as? Double ?? 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.setValue(angle, forKeyPath: "transform.rotation.z")
        disc.removeAnimation(forKey: Self.key)
        if on {
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = angle
            // Clockwise, in a layer whose y goes up.
            turn.toValue = angle - 2 * .pi
            turn.duration = Self.secondsPerRevolution
            turn.repeatCount = .infinity
            turn.isRemovedOnCompletion = false
            turn.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            disc.add(turn, forKey: Self.key)
        }
        CATransaction.commit()
    }
}

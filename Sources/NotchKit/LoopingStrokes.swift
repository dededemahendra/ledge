import AppKit
import SwiftUI

/// Strokes that move for as long as something works: the agents' spinner and a
/// GitHub run's ring (2027-01-02). Core Animation repeats the movement, so the
/// island is not drawn again for each step of it.
struct LoopingStrokes: NSViewRepresentable {
    enum Shape: Equatable {
        /// The agents' strokes, lit one after the other.
        case spokes
        /// An arc of this much of the ring, running round it.
        case arc(length: Double)
    }

    let shape: Shape
    let color: Color
    let lineWidth: CGFloat
    let period: Double
    let isPlain: Bool

    func makeNSView(context: Context) -> LoopingStrokesView { LoopingStrokesView() }
    func updateNSView(_ view: LoopingStrokesView, context: Context) { view.look = self }

    /// A picture of the island taken by the tests has no layers of its own.
    static var isAvailable: Bool {
        #if DEBUG
        NotchRenderTestHook.contentColor == nil
        #else
        true
        #endif
    }
}

final class LoopingStrokesView: NSView {
    var look: LoopingStrokes? {
        didSet {
            guard let look, oldValue.map({ $0.shape != look.shape || $0.color != look.color || $0.lineWidth != look.lineWidth
                || $0.period != look.period || $0.isPlain != look.isPlain }) ?? true else { return }
            build()
        }
    }
    private var builtFor: CGSize = .zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        if bounds.size != builtFor { build() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { build() }
    }

    private func build() {
        guard let look, let layer, bounds.width > 0 else { return }
        builtFor = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        // In step with the clock, so one drawn anew goes on where it was.
        let phase = Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: look.period)
        let begin = layer.convertTime(CACurrentMediaTime(), from: nil) - phase
        func stroke(_ path: Path) -> CAShapeLayer {
            let stroke = CAShapeLayer()
            // Drawn with y going down, as everywhere in SwiftUI.
            var flip = CGAffineTransform(translationX: 0, y: bounds.height).scaledBy(x: 1, y: -1)
            stroke.path = layer.contentsAreFlipped() ? path.cgPath : path.cgPath.copy(using: &flip)
            stroke.fillColor = nil
            stroke.strokeColor = NSColor(look.color).cgColor
            stroke.lineWidth = look.lineWidth
            stroke.lineCap = .round
            stroke.contentsScale = window?.backingScaleFactor ?? 2
            return stroke
        }
        func loop(_ animation: CAPropertyAnimation) {
            animation.duration = look.period
            animation.beginTime = begin
            animation.repeatCount = .infinity
            animation.isRemovedOnCompletion = false
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        }
        switch look.shape {
        case .spokes:
            layer.sublayers = (0..<AgentSpinner.strokes).map { index in
                let spoke = stroke(AgentSpinner.stroke(index, side: bounds.width, isPlain: look.isPlain))
                let fade = CAKeyframeAnimation(keyPath: "opacity")
                let steps = 16
                fade.values = (0...steps).map { AgentSpinner.brightness(index, turn: Double($0) / Double(steps)) }
                // From step to step, as a light does, not a glide.
                fade.calculationMode = .discrete
                fade.keyTimes = (0...(steps + 1)).map { NSNumber(value: Double($0) / Double(steps + 1)) }
                loop(fade)
                spoke.add(fade, forKey: "loop")
                return spoke
            }
        case .arc(let length):
            // Twice round, so the arc crosses the seam like any other place.
            let once = HandArc(isPlain: look.isPlain).path(in: bounds)
            var twice = once
            twice.addPath(once)
            let arc = stroke(twice)
            arc.strokeStart = 0
            arc.strokeEnd = length / 2
            for (key, from) in [("strokeStart", 0.0), ("strokeEnd", length / 2)] {
                let run = CABasicAnimation(keyPath: key)
                run.fromValue = from
                run.toValue = from + 0.5
                loop(run)
                arc.add(run, forKey: key)
            }
            layer.sublayers = [arc]
        }
    }
}

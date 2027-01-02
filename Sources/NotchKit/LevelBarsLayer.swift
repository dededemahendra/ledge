import AppKit
import Observation
import SwiftUI

/// The bars on layers of their own (2027-01-02): they follow the levels without
/// the views around them. As a SwiftUI drawing, each of thirty changes a second
/// had the whole island looked over again.
struct LevelBarsLayer: NSViewRepresentable {
    struct Look: Equatable {
        let count: Int
        let barWidth: CGFloat
        let gap: CGFloat
        let color: Color
        let isPlain: Bool
        let isMirrored: Bool
        let breathes: Bool
        let reduceMotion: Bool
    }

    let levels: AudioLevels
    let look: Look

    func makeNSView(context: Context) -> LevelBarsView { LevelBarsView(levels: levels) }
    func updateNSView(_ view: LevelBarsView, context: Context) { view.look = look }
}

final class LevelBarsView: NSView {
    private let levels: AudioLevels
    private var bars: [CAShapeLayer] = []
    private var breath: Timer?
    /// A change since is not of this watch: moved off screen, or begun again.
    private var watch = 0

    var look: LevelBarsLayer.Look? {
        didSet { if look != oldValue { restyle() } }
    }

    init(levels: AudioLevels) {
        self.levels = levels
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        draw()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        begin()
    }

    private func begin() {
        watch += 1
        if window == nil { breathe(false) } else { follow(watch) }
    }

    private func restyle() {
        guard let look else { return }
        if bars.count != look.count {
            bars.forEach { $0.removeFromSuperlayer() }
            bars = (0..<look.count).map { _ in
                let bar = CAShapeLayer()
                bar.fillColor = nil
                bar.lineCap = .round
                layer?.addSublayer(bar)
                return bar
            }
        }
        let color = NSColor(look.color).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for bar in bars {
            bar.strokeColor = color
            bar.lineWidth = look.barWidth
            bar.contentsScale = window?.backingScaleFactor ?? 2
        }
        CATransaction.commit()
        // Whether it breathes is the look's to say too.
        begin()
        draw()
    }

    /// Draws now and at every change of the levels, while on a screen.
    private func follow(_ mine: Int) {
        guard mine == watch else { return }
        withObservationTracking {
            _ = levels.bands
            let state = levels.state
            breathe(state == .silent || state == .unavailable)
            draw()
        } onChange: { [weak self] in
            // Told before the change is made: look after it.
            DispatchQueue.main.async { self?.follow(mine) }
        }
    }

    /// The slow rise and fall of a silence moves under two points in a second:
    /// twelve steps are plenty.
    private func breathe(_ on: Bool) {
        let on = on && look?.breathes == true && look?.reduceMotion == false
        guard on != (breath != nil) else { return }
        breath?.invalidate()
        breath = nil
        guard on else { return }
        let timer = Timer(timeInterval: 1.0 / 12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.draw() }
        }
        timer.tolerance = 0.02
        RunLoop.main.add(timer, forMode: .common)
        breath = timer
    }

    private func draw() {
        guard let look, bounds.height > 0 else { return }
        let heights = LevelBars.heights(state: levels.state, bands: levels.bands, count: look.count, mirrored: look.isMirrored,
                                        breathes: look.breathes, reduceMotion: look.reduceMotion, at: Date())
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.path = heights.map {
                LevelBars.stroke(index, level: $0[index], barWidth: look.barWidth, gap: look.gap, height: bounds.height, isPlain: look.isPlain).cgPath
            }
        }
        CATransaction.commit()
    }
}

import CoreAudio
import Foundation

/// Listens to what the Mac is playing and reports band levels for the bars
/// (2026-12-16). Owns the tap, the analyser, the smoother and the silence
/// check; `AppModel` starts and stops it by `AudioLevelGate` and carries what
/// it reports to the island.
///
/// Analysis runs on the main actor from a timer: a 1024-point FFT is tens of
/// microseconds, so a queue of its own would only add hops. If Activity
/// Monitor ever says otherwise, move `tick()` to a utility queue.
@MainActor
public final class AudioLevelMeter {
    public enum State: Sendable, Equatable { case off, listening, silent, unavailable }

    public var onBands: (@MainActor ([Float]) -> Void)?
    public var onState: (@MainActor (State) -> Void)?
    /// 30 by default; the caller drops it to 5 under Reduce Motion.
    public var updatesPerSecond: Double = 30 {
        // `didSet` fires on every assignment, and the app assigns each tick.
        didSet { if timer != nil, updatesPerSecond != oldValue { scheduleTimer() } }
    }
    public private(set) var state: State = .off

    private let bandCount: Int
    private let fftSize = 1024
    private var tap: SystemAudioTap?
    private var analyzer: SpectrumAnalyzer?
    private var smoother = BandSmoother()
    private var silence = SilenceDetector()
    private var timer: Timer?
    private var lastTick = Date()
    private var outputListener: AudioObjectPropertyListenerBlock?

    public init(bandCount: Int = 12) {
        self.bandCount = bandCount
    }

    public var isRunning: Bool { tap != nil }

    public func start() {
        guard tap == nil else { return }
        let tap = SystemAudioTap()
        do {
            try tap.start()
        } catch {
            set(.unavailable)
            return
        }
        self.tap = tap
        analyzer = SpectrumAnalyzer(sampleRate: tap.sampleRate, fftSize: fftSize, bandCount: bandCount)
        smoother = BandSmoother()
        silence.reset()
        lastTick = Date()
        set(.listening)
        scheduleTimer()
        listenForOutputChanges()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        removeOutputListener()
        tap?.stop()
        tap = nil
        analyzer = nil
        silence.reset()
        set(.off)
        onBands?([Float](repeating: 0, count: bandCount))
    }

    // MARK: - The timer

    private func scheduleTimer() {
        timer?.invalidate()
        // `.common`, not `scheduledTimer`: the bars keep moving while a menu is open.
        let timer = Timer(timeInterval: 1 / max(updatesPerSecond, 1), repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard let tap, var analyzer else { return }
        let now = Date()
        let samples = tap.ring.latest(fftSize)
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        let bands = analyzer.levels(for: samples)
        self.analyzer = analyzer
        onBands?(smoother.step(bands, dt: now.timeIntervalSince(lastTick)))
        lastTick = now
        // Until the ring has filled once there is nothing to judge.
        if !samples.isEmpty {
            set(silence.feed(peak: peak, at: now) ? .silent : .listening)
        }
    }

    private func set(_ new: State) {
        guard new != state else { return }
        state = new
        onState?(new)
    }

    // MARK: - Following the output device

    /// AirPods connecting or the speakers changing: the aggregate device was
    /// built on the old output, so tear it down and build it again.
    private func listenForOutputChanges() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.restart() }
        }
        outputListener = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block)
    }

    private func removeOutputListener() {
        guard let outputListener else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, outputListener)
        self.outputListener = nil
    }

    private func restart() {
        guard isRunning else { return }
        stop()
        start()
    }
}

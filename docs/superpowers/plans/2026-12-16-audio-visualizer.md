# Audio Visualizer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Live audio-reactive bars on the music island: in the trailing ear in place of the output glyph, and as a faint field behind the open media card.

**Architecture:** A new dependency-free `AudioLevelService` target taps system output (Core Audio process tap), runs an FFT, smooths 12 band levels and reports them with a state. `AppModel` decides when the tap runs (a pure gate) and bridges levels into an `@Observable AudioLevels` that lives in `NotchKit`, so only the bar views redraw at 30 Hz and `NotchKit` stays dependency-free.

**Tech Stack:** Swift 6 language mode, Core Audio taps (`CATapDescription`, `AudioHardwareCreateProcessTap`, aggregate device, IOProc), Accelerate `vDSP`, SwiftUI `Canvas`, Swift Testing (`@Test`, `#expect`).

**Spec:** `docs/superpowers/specs/2026-12-16-audio-visualizer-design.md`

## Global Constraints

- macOS 27, Apple silicon, Swift 6 mode, targets as in `Package.swift`; no new third-party dependency, no private API.
- Setting `showsAudioVisualizer`, **off by default**; the system prompt appears only when the user switches it on.
- `NSAudioCaptureUsageDescription` in `Info.plist.in`. Not sandboxed, no entitlement.
- 12 bands in code; 5 bars in the ear (20 pt slot), 20 bars on the card; card field about 40 pt tall at 25% opacity, `allowsHitTesting(false)`.
- Update rate 30 Hz; 5 Hz and no spring under Reduce Motion.
- The card's ideal height is unchanged: `NotchRenderTests.mediaPanelIdealHeightFitsTheExpandedBudget` must still pass.
- Tap excludes Ledge's own process; system-wide, not per-app.
- Gate: run only when setting on, source playing, island showing media, not locked, no call. Stop 2 s after it stops holding; stop at once when the setting turns off.
- Silence: all samples exactly zero for 3 s while playing means state `.silent`.
- Only band levels leave the audio thread. Never store or send audio. No logging of audio content.
- Existing tests call `make test FILTER=<name>`; full run is `make test`.

## Review Focus

- Track change inside the 2 s hold must not stop and restart the tap (Task 3 gate test).
- Switching the setting off while music plays stops the tap immediately, not after 2 s (Task 3).
- Silence then sound again: `.silent` clears the moment samples are non-zero (Task 4).
- Fewer samples than the FFT size, or an empty or NaN-containing buffer, never crashes and gives zeros (Task 2); `resample` with empty bands or count 0 gives an empty or zero array, not a crash (Task 5).
- Output device changes mid-playback (AirPods connect): the tap follows the new default output (live check in Task 8; the restart trigger is in Task 4).

---

### Task 1: The setting

**Files:**
- Modify: `Sources/LedgeSettings/AppSettings.swift` (Key enum near `showsLongCommands`, property near line 126, init near line 164)
- Test: `Tests/LedgeSettingsTests/AppSettingsTests.swift`

**Interfaces:**
- Produces: `AppSettings.Key.showsAudioVisualizer = "showsAudioVisualizer"`; `public var showsAudioVisualizer: Bool` (default `false`, persisted like `showsLongCommands`).

- [ ] **Step 1: Write the failing test** `audioVisualizerIsOffByDefaultAndPersists` next to the long-commands test (`AppSettingsTests.swift:123`): fresh `AppSettings(defaults:)` has `!showsAudioVisualizer`; set it to `true`; a second `AppSettings(defaults:)` on the same defaults reads `true`.
- [ ] **Step 2: Run** `make test FILTER=audioVisualizerIsOffByDefaultAndPersists`. Expected: compile failure, no member `showsAudioVisualizer`.
- [ ] **Step 3: Implement** the key, the property with `didSet { save(...) }`, and the init line `defaults.object(forKey:) as? Bool ?? false`, mirroring `showsLongCommands`.
- [ ] **Step 4: Run** the same filter. Expected: PASS.
- [ ] **Step 5: Commit** `add the audio visualizer setting, off until switched on`.

### Task 2: SpectrumAnalyzer

**Files:**
- Modify: `Package.swift` (add `.target(name: "AudioLevelService")` and `.testTarget(name: "AudioLevelServiceTests", dependencies: ["AudioLevelService"])`; add `"AudioLevelService"` to the `Ledge` executable's dependencies)
- Create: `Sources/AudioLevelService/SpectrumAnalyzer.swift`
- Test: `Tests/AudioLevelServiceTests/SpectrumAnalyzerTests.swift`

**Interfaces:**
- Produces: `public struct SpectrumAnalyzer: Sendable` with `init(sampleRate: Double, fftSize: Int = 1024, bandCount: Int = 12)`, `func bandIndex(forFrequency hz: Double) -> Int`, and `mutating func levels(for samples: [Float]) -> [Float]` (mono samples in, `bandCount` values in 0...1 out).

- [ ] **Step 1: Write failing tests** (a helper `sine(hz:, rate: 48_000, count: 1024, amplitude:)`): `aSineLandsInItsOwnBand` (1 kHz: the largest of `levels` is at `bandIndex(forFrequency: 1000)` and exceeds every other by at least 0.2); `silenceGivesZeros`; `aLoudSineNeverExceedsOne` (amplitude 1.0, all values in 0...1); `aShortOrEmptyBufferGivesZeros` (0, 1 and 500 samples return `bandCount` zeros); `nonFiniteSamplesGiveZerosNotACrash` (a buffer containing `.nan` and `.infinity`).
- [ ] **Step 2: Run** `make test FILTER=SpectrumAnalyzerTests`. Expected: the target does not build yet.
- [ ] **Step 3: Implement** `SpectrumAnalyzer` in `SpectrumAnalyzer.swift`. Use a vDSP FFT with a Hann window on the first `fftSize` samples; 12 log-spaced bands from 60 Hz to 12 kHz (clamped below Nyquist); map each band's peak magnitude to dB and then linearly from −70 dB (0) to −10 dB (1); a buffer shorter than `fftSize`, or one containing any non-finite value, returns zeros.
- [ ] **Step 4: Run** the filter. Expected: all PASS.
- [ ] **Step 5: Commit** `add the spectrum analyser: samples to twelve band levels`.

### Task 3: BandSmoother, AudioLevelGate, SilenceDetector

**Files:**
- Create: `Sources/AudioLevelService/BandSmoother.swift`, `Sources/AudioLevelService/AudioLevelGate.swift`, `Sources/AudioLevelService/SilenceDetector.swift`
- Test: `Tests/AudioLevelServiceTests/BandSmootherTests.swift`, `AudioLevelGateTests.swift`, `SilenceDetectorTests.swift`

**Interfaces:**
- Produces:
  - `public struct BandSmoother: Sendable` — `init(attack: Double = 0.05, decay: Double = 0.35)` (time constants in seconds); `mutating func step(_ target: [Float], dt: Double) -> [Float]` (exponential approach, attack when rising, decay when falling; output length follows `target`).
  - `public enum AudioLevelGate` — `static let stopDelay: TimeInterval = 2`; `struct Inputs { enabled, playing, mediaShown, locked, onCall: Bool }` with `var wantsTap: Bool` (enabled && playing && mediaShown && !locked && !onCall); `enum Action { case start, stop, keep }`; `static func action(_ inputs: Inputs, running: Bool, unwantedSince: Date?, now: Date) -> Action`.
  - `public struct SilenceDetector: Sendable` — `static let window: TimeInterval = 3`; `mutating func feed(peak: Float, at: Date) -> Bool` (true once every sample has been exactly zero, `peak == 0`, for `window` seconds; any non-zero peak resets it and returns false); `mutating func reset()`.

- [ ] **Step 1: Write failing tests.** Smoother: `attackIsFasterThanDecay` (after 0.05 s a 0→1 step is at least 0.6; after 0.05 s of 1→0 it is still above 0.8); `decaysToNothing` (below 0.01 after 3 s); `outputLengthFollowsTarget`. Gate: `wantsTapOnlyWhenEverythingHolds` (each input flipped alone makes it false); `startsWhenWantedAndNotRunning`; `keepsRunningThroughATrackChange` (running, unwanted 1 s ago, `Inputs` wanted again → `.keep`, and `unwantedSince` is the caller's to clear); `stopsTwoSecondsAfterItStopsHolding` (1.9 s → `.keep`, 2.0 s → `.stop`); `stopsAtOnceWhenDisabled` (enabled false, running, unwanted 0 s ago → `.stop`). Silence: `exactZerosForThreeSecondsReportSilent`; `anySoundClearsItAtOnce`; `quietButNonZeroIsNotSilent` (peak 1e-6 for 10 s).
- [ ] **Step 2: Run** `make test FILTER=AudioLevelServiceTests`. Expected: FAIL, types not defined.
- [ ] **Step 3: Implement** the three types in their files. The gate stays pure: no timers, no clock.
- [ ] **Step 4: Run** the filter. Expected: PASS.
- [ ] **Step 5: Commit** `add the smoother, the run gate and the silence detector`.

### Task 4: SystemAudioTap and AudioLevelMeter

**Files:**
- Create: `Sources/AudioLevelService/SystemAudioTap.swift`, `Sources/AudioLevelService/AudioLevelMeter.swift`
- Modify: `Info.plist.in` (add `NSAudioCaptureUsageDescription`: "Ledge listens to what is playing so the island's bars can move with it. It never records or sends audio.")
- Test: none can drive real hardware; the pure parts are covered in Tasks 2 and 3. Verified by the live checks in Task 8.

**Interfaces:**
- Consumes: `SpectrumAnalyzer`, `BandSmoother`, `SilenceDetector`.
- Produces: `@MainActor public final class AudioLevelMeter` with `public enum State: Sendable, Equatable { case off, listening, silent, unavailable }`, `init(bandCount: Int = 12)`, `var onBands: (@MainActor ([Float]) -> Void)?`, `var onState: (@MainActor (State) -> Void)?`, `var updatesPerSecond: Double` (default 30; the caller sets 5 under Reduce Motion), `func start()`, `func stop()`.

- [ ] **Step 1: Implement `SystemAudioTap`** (internal): create a global stereo mixdown `CATapDescription` excluding Ledge's own process object, wrap it in a private aggregate device, read the stream's sample rate, and install an IOProc that only copies mono-mixed frames into a fixed ring buffer (no allocation and no Swift runtime locks on the real-time thread; use `Synchronization.Atomic` indices). `start() throws`, `stop()` tears down in reverse order and is safe to call twice.
- [ ] **Step 2: Implement `AudioLevelMeter`**: on `start()`, build the tap (a throw sets `.unavailable`, delivers no bands); otherwise set `.listening`. A repeating timer at `updatesPerSecond` reads the latest `fftSize` samples, feeds the analyser, steps the smoother with the real elapsed time, and calls `onBands`. It also feeds `SilenceDetector` with the buffer's peak magnitude and moves `.listening` ⇄ `.silent`. Register a `kAudioHardwarePropertyDefaultOutputDevice` listener that stops and restarts the tap when the default output changes. `stop()` cancels the timer, tears the tap down, sets `.off`, and calls `onBands(zeros)`.
- [ ] **Step 3: Build** with `swift build`. Expected: succeeds with no Swift 6 concurrency errors.
- [ ] **Step 4: Commit** `add the system audio tap and the level meter`.

### Task 5: AudioLevels and LevelBars in NotchKit

**Files:**
- Create: `Sources/NotchKit/AudioLevels.swift`, `Sources/NotchKit/LevelBars.swift`
- Modify: `Sources/NotchKit/NotchController.swift` (add `public let audioLevels = AudioLevels()` near `media`, line 310)
- Test: `Tests/NotchKitTests/AudioLevelsTests.swift`, `Tests/NotchRenderTests/NotchRootViewRenderTests.swift`

**Interfaces:**
- Produces:
  - `@MainActor @Observable public final class AudioLevels` — `public enum State: Sendable, Equatable { case off, listening, silent, unavailable }`; `public private(set) var bands: [Float]`; `public private(set) var state: State`; `func set(bands: [Float])`; `func set(state: State)`; `nonisolated public static func resample(_ bands: [Float], to count: Int) -> [Float]` (linear interpolation; empty bands or `count <= 0` → `[Float](repeating: 0, count: max(count, 0))`).
  - `struct LevelBars: View` — `init(levels: AudioLevels, count: Int, barWidth: CGFloat, gap: CGFloat, height: CGFloat, color: Color, reduceMotion: Bool, showsFallback: Bool)`; draws rounded bars in one `Canvas`. When `levels.state` is `.silent` or `.unavailable` and `showsFallback` is true it draws a slow breathing instead; when `.off`, or the fallback is not wanted, it draws nothing. `static func breathingHeights(count: Int, phase: Double) -> [Float]` stays within 0.1...0.3.

- [ ] **Step 1: Write failing tests** `resampleKeepsLengthAndEnds` (12 bands to 5 and to 20: length right; first and last values equal the inputs' first and last), `resampleOfNothingIsZeros` (empty input; `count` 0 and −1), `breathingStaysInRange` (several phases and counts), `audioLevelsStartsOff` (state `.off`, empty bands). Render test `ledgeCardHeightUnchangedWithBarsOn` is added in Task 6.
- [ ] **Step 2: Run** `make test FILTER=AudioLevelsTests`. Expected: FAIL, types not defined.
- [ ] **Step 3: Implement** both files and the controller property. Bars are rounded capsules, minimum height 2 pt so a silent bar still reads as a dot; no spring when `reduceMotion`.
- [ ] **Step 4: Run** the filter. Expected: PASS.
- [ ] **Step 5: Commit** `add the level model and the bars view`.

### Task 6: Ear and card use the bars

**Files:**
- Modify: `Sources/NotchKit/NotchRootView.swift` (`currentOutputGlyph`, line 1249; its use at line 1338), `Sources/NotchKit/MediaPanelView.swift` (body at line 143; the call site at `NotchRootView.swift:1462`)
- Test: `Tests/NotchRenderTests/NotchRootViewRenderTests.swift`

**Interfaces:**
- Consumes: `AudioLevels`, `LevelBars`, `controller.audioLevels`.
- Produces: `MediaPanelView` gains `levels: AudioLevels? = nil` (default keeps every other call site as is).

- [ ] **Step 1: Write failing render tests** `earShowsBarsWhilePlayingAndTheGlyphWhenPaused` (controller with `audioLevels.set(state: .listening)` and media playing: the trailing ear contains the bars and not the output glyph; paused: the dim glyph is back) and `cardWithBarsOnKeepsItsIdealHeight` (same measurement as `mediaPanelIdealHeightFitsTheExpandedBudget` with `levels` set to `.listening`: ideal height still fits `expanded.height - notchRect.height`).
- [ ] **Step 2: Run** `make test FILTER=NotchRootViewRenderTests`. Expected: the two new tests FAIL.
- [ ] **Step 3: Implement the ear**: in `currentOutputGlyph`, when `playing` and `controller.audioLevels.state != .off`, show `LevelBars(count: 5, barWidth: 2, gap: 2, height: 14, showsFallback: true)`; otherwise today's glyph. Keep the existing `.blurReplace` crossfade keyed on which of the two is showing.
- [ ] **Step 4: Implement the card**: in `MediaPanelView.body` add `.background(alignment: .bottom)` containing `LevelBars(count: 20, …, height: 40, showsFallback: false)` at 25% opacity with a top fade mask and `.allowsHitTesting(false)`, shown only while `levels?.state == .listening` and `media.isPlaying`. Pass `controller.audioLevels` at the call site.
- [ ] **Step 5: Run** `make test FILTER=NotchRootViewRenderTests`, then `make test`. Expected: PASS, including `mediaPanelIdealHeightFitsTheExpandedBudget`.
- [ ] **Step 6: Commit** `show the bars in the ear and behind the card while music plays`.

### Task 7: AppModel wiring and the Settings row

**Files:**
- Modify: `Sources/Ledge/AppModel.swift` (new `reconsiderAudioLevels()`; calls from `handle(_ payload:)` ~1304, `refreshMediaPresentation()` ~2093, `applySettings()` ~1125 and the 0.25 s timer's `prune()` so a lock change is noticed), `Sources/Ledge/SettingsPanes.swift` (`MediaSettings.body`, line 206)
- Test: `Tests/SettingsKitTests` is untouched; the logic under test is in Tasks 3 and 5.

**Interfaces:**
- Consumes: `AudioLevelGate`, `AudioLevelMeter`, `AudioLevels`, `settings.showsAudioVisualizer`.
- Produces: `var audioVisualizerStatus: String` on `AppModel` for the Settings row.

- [ ] **Step 1: Wire the meter.** `AppModel` owns an `AudioLevelMeter`; its `onBands` calls `presenter.controller.audioLevels.set(bands:)` and its `onState` maps to `AudioLevels.State` (`.off` also zeroes the bands). Set `meter.updatesPerSecond` to 5 when `presenter.controller.reduceMotion`, else 30.
- [ ] **Step 2: Implement `reconsiderAudioLevels()`**: build `AudioLevelGate.Inputs(enabled: settings.showsAudioVisualizer, playing: isPlayingNow, mediaShown: presenter.controller.media != nil, locked: presenter.isLocked, onCall: callShown != nil)`; keep `audioUnwantedSince: Date?` (set when `wantsTap` first goes false, cleared when it is true again); act on `AudioLevelGate.action(...)` with `meter.start()` / `meter.stop()`. Call it from the four sites above.
- [ ] **Step 3: Implement `audioVisualizerStatus`**: setting off → "Off."; `.listening` → "Listening."; `.silent` → "Playing but hearing silence. If you declined, allow Ledge in System Settings › Privacy & Security › Screen & System Audio Recording."; `.unavailable` → "Could not start listening."; setting on and not playing → "Waiting for music."
- [ ] **Step 4: Add the row** at the top of `MediaSettings.body`'s `Form`, in its own `Section` with footer "Bars that move with the sound, in the island and on its card. macOS asks once to let Ledge hear system audio; Ledge never records or sends it.": `SettingsRow("Audio visualizer", detail: model.audioVisualizerStatus, symbol: "waveform", color: Color(nsColor: .systemPink), scene: .nowPlaying, director: director)` with a `Toggle` bound to `settings.showsAudioVisualizer` (on also calls `director.switchedOn(.nowPlaying)`).
- [ ] **Step 5: Build and run** `swift build`, then `make test`. Expected: PASS, no new warnings.
- [ ] **Step 6: Commit** `run the audio tap while music shows, and the switch for it in Settings`.

### Task 8: Docs and live checks

**Files:**
- Modify: `README.md` ("What it shows" music row and the permissions text), `docs/manual-checks.md` (new section "Audio visualizer (2026-12-16)")

- [ ] **Step 1: README.** Add the bars to the music row and a line stating that audio is never stored or sent, only band levels; mention the new permission and, only if Step 3 finds it true, the system's recording indicator.
- [ ] **Step 2: manual-checks.** Add the spec's live checks as a numbered list, plus: connect AirPods mid-song and the bars keep moving; switching the setting off stops the tap at once (CPU idle in Activity Monitor); a track change does not blink the bars.
- [ ] **Step 3: Install and judge live** with `make install`, relaunch from `/Applications`, switch the setting on, and run the checks. Record in `manual-checks.md` whether macOS shows a recording indicator and how the card's field looks.
- [ ] **Step 4: Commit** `document the audio visualizer and its live checks`.

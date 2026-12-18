# Audio visualizer on the music island

Status: approved and built (2026-12-16). Brainstormed in chat; approach A chosen.

**Revised after the first live look (2026-12-16):** the card's bar field is removed
("remove that from card"), and the ear's bars follow the user's reference: nine thin
rounded bars, mirrored so the lowest band is in the middle and the highest at both
edges (tall in the middle, short at the edges). Where the sections below say five
bars in the ear or describe a field behind the card, this note governs.

## Intent

While music (or a followed browser video) plays, the island shows live bars
that move with the sound. The user asked for "audio visual when music
playing", in both places the music shows: the compact ear and the open card.
The bars take the place of the output glyph in the trailing ear.

Why: the island already says what is playing; this makes it feel alive, the
way the spinning cover does for the left ear, but tied to the actual signal.

## Goals

- Real bars that follow the audio: about 12 bands in the code, 4 or 5 drawn in
  the ear, about 20 drawn on the card.
- Ear: bars replace `currentOutputGlyph` while playing. Paused: the glyph
  returns, dim, as today (the ear still says which output).
- Card: a low-opacity bar field rising from the card's bottom edge, behind the
  controls. No layout change.
- One switch in Settings › Media, with the permission state beside it.
- Costs nothing at rest: no tap, no timer, no thread while nothing plays.
- Respects Reduce Motion.

## Non-goals

- Per-app capture, recording, saving or sending audio. Only band levels leave
  the audio thread.
- Beat detection, artwork-tinted bars, other visualiser styles, a visualiser
  for calls or timers.
- Changing the card's height or the layout budget pinned by
  `NotchRenderTests.mediaPanelIdealHeightFitsTheExpandedBudget`.

## Anti-goals (a failure even if it works)

- A permission prompt the user did not ask for (so: off until switched on).
- The bars moving with something the island is not showing (a call, the lock
  screen, a paused source).
- Steady CPU or battery cost visible in Activity Monitor while music plays.

## Constraints

- macOS 27, Apple silicon, Swift 6 language mode, SwiftPM targets as today.
- Public API only: Core Audio process taps (`CATapDescription`,
  `AudioHardwareCreateProcessTap`, an aggregate device, an IOProc) and
  Accelerate (`vDSP`). No new private API.
- Needs `NSAudioCaptureUsageDescription` in `Info.plist.in`. Ledge is not
  sandboxed, so there is no entitlement. The app's own stable certificate
  keeps the grant across updates, as for its other permissions.
- No public pre-flight check exists for this permission. When denied, the tap
  runs but delivers silence.

## Approaches considered

- **A. Core Audio tap + spectrum (chosen).** Real signal, one new prompt, no
  Screen Recording needed.
- B. ScreenCaptureKit audio stream. Reuses the Screen Recording grant but
  starts a screen capture just to hear sound and shows the system's capture
  indicator on every song. Rejected.
- C. Simulated bars. No permission, but they do not follow the music.
  Kept only as the fallback inside A.

## Design

### New target `AudioLevelService`

No dependency on the other services. Pure parts first, so they are testable
without hardware:

- `SpectrumAnalyzer`: interleaved or planar float frames in, N log-spaced band
  levels out, 0...1. Hann window, vDSP FFT, dB scaled to a fixed floor and
  ceiling. Silence gives all zeros.
- `BandSmoother`: per-band attack (fast) and decay (slow) so bars rise at once
  and fall gently. Takes the elapsed time, not a frame count.
- `AudioLevelGate`: a pure decision, like `BrowserVideoGate`: run only when the
  setting is on, a source is playing, the island is showing it (ear or card),
  the screen is awake and unlocked, and no call holds the island. Stop two
  seconds after any of these stops holding, so a track change does not tear the
  tap down and rebuild it.
- `SystemAudioTap`: a global stereo mixdown tap of the system output, excluding
  Ledge's own process, wrapped in a private aggregate device with an IOProc.
  Created on start, destroyed on stop. The IOProc only copies frames into a
  ring buffer; analysis runs on a utility-queue timer at 30 Hz.
- `AudioLevelService`: owns the tap, analyser and smoother. Publishes
  `AudioLevels` (band values plus a state: `.off`, `.listening`, `.silent`,
  `.unavailable`) as a small `@Observable` that only the bar views read, so the
  whole root view does not redraw at 30 Hz.

System-wide, not per-app (my call): browsers play through helper processes that
are hard to pin down, and the island only shows a source while it plays. A
notification sound can nudge the bars for a moment; accepted.

### Wiring

`AppModel` feeds the gate from state it already has (media payload,
`BrowserVideoGate` result, call state, lock observer, the new setting) and
starts or stops the service. `NotchController` exposes the `AudioLevels` object
to `NotchRootView`.

### Views

- `LevelBars` (NotchKit): one `Canvas` view, rounded bars, parameterised by bar
  count, height and opacity. Used twice.
- Ear: replaces `currentOutputGlyph` while playing, same 20 pt slot, crossfaded
  with the glyph by the existing `.blurReplace` transition.
- Card: about 40 pt tall, 25% opacity, rising from the bottom edge behind the
  rows, no hit testing, so the scrubber and buttons are unaffected. My call on
  look; the chat sketch showed a strip, and this keeps the layout budget. To be
  judged live.
- Reduce Motion: bar heights update about 5 times a second with no spring.

### Permission and failure states

- Tap creation fails: state `.unavailable`; ear and card show the fallback.
- Tap runs but every band stays zero for 3 s while the source reports playing:
  state `.silent`. This is indistinguishable from a denied permission, so
  Settings says "Playing but hearing silence. If you declined, allow Ledge in
  System Settings › Privacy & Security › Screen & System Audio Recording."
- Fallback (`.unavailable` or `.silent` at the 3 s mark): a slow, low-amplitude
  breathing of the same bars, so the ear never looks broken. The card shows
  nothing in that state.
- Settings › Media: "Audio visualizer" switch, off by default, a one-line status
  from the state above. Switching it on while music plays starts the tap, which
  is when the system prompt appears.

### Privacy and docs

README: a row in "What it shows", a line in the permissions text. Audio is
never stored or sent; only 12 band levels leave the audio thread. A section in
`docs/manual-checks.md` with the live checks below.

## Tests

- Analyser: a 1 kHz sine puts its energy in the expected band; silence gives
  zeros; a loud sine saturates at 1 and not above.
- Smoother: attack faster than decay; settles to zero; time-based.
- Gate: a table of cases (setting off, paused, call, locked, hold of two
  seconds, track change inside the hold).
- Render tests: the ear slot and card render bars while playing and the glyph
  while paused; the card's ideal height is unchanged.
- Settings: the switch persists and arrives on a fresh install as off.

## Live checks (cannot be unit-tested)

- First switch-on shows the system prompt; allowing it makes the bars move with
  Apple Music, Spotify, and a YouTube video in Safari.
- Does macOS show a recording indicator while the tap runs? Unknown until
  tried. If it does, say so in the Settings text and the README.
- Declining shows the silent-state hint and the breathing fallback.
- Pause: bars fall and the glyph returns. A call, the lock screen, or the card
  closing: the tap stops (check in Activity Monitor that the CPU is idle).
- Reduce Motion on: bars step, nothing springs.

## Left to the builder

Band edges, attack and decay times, bar width and gap, the card field's exact
height and fade, the ring buffer size, and the exact `NSAudioCaptureUsage`
wording.

> **Superseded — read this first.** A whole-branch review found the island
> did not actually render: content sat at opacity 0 in every state but
> `.expanded` (a progress-window mismatch), and separately rendered
> 100–145pt below the island over the desktop (`.overlay`'s default
> centre alignment against a `Shape` fill that occupies the whole canvas).
> **Both defects were present for every check recorded below** — so Task
> 8's "Revised expectation" (a visible dot + percentage at one-activity
> size) and Task 6 check 6 were not true as shipped, regardless of how they
> read. Both defects are now fixed; see **"Fix wave — corrected
> predictions and new checks"** at the end of this file for the current,
> accurate expectation and for what is still genuinely unverified. The
> sections below are kept as a historical record of what each session
> knew at the time, not as current guidance.

# Task 6 manual checks — `NotchRootView` on screen

Performed from an unattended CLI agent session: no interactive mouse/keyboard
input, no screenshot capability, and no Accessibility or Screen Recording
grant available to this process (those permissions require a human to click
"Allow" in System Settings; nothing can script around that). So **none of the
six checks below were verified by eye**, which is recorded honestly per each
item rather than claimed as passing.

What *could* be done, and was: a non-interactive smoke test (below), plus
tracing each check against the automated suite (49/49 green) and the source
as shipped in this task's diff.

## Smoke test performed

Ran the real debug binary directly (`.build/debug/Ledge`, not through `make
dev`, since no codesigning identity exists in this environment —
`security find-identity -v -p codesigning` returns zero identities here):

```
.build/debug/Ledge &          # pid 22544
```

- `lsappinfo list` showed it registered with the real WindowServer as
  `type="UIElement"` (matches `LSUIElement`/`.accessory`), alive and
  checked-in.
- `log show --info --debug --predicate 'subsystem == "com.dedemahendra.ledge"'`
  captured: `launched; notch <private>` — the last statement of
  `applicationDidFinishLaunching`, reached only after `NotchPresenter.init()`
  and `start()` both ran to completion: found `NSScreen.builtIn`, computed a
  real `NotchGeometry.notchRect` on this Mac's actual notched display,
  constructed the `NotchController`/`NotchWindow`/`NotchRootView`, registered
  the `didChangeScreenParametersNotification` observer, and installed the
  global `.mouseMoved` monitor — none of it threw or crashed.
- Process stayed alive (checked via `ps`) for the duration of the test, then
  was killed cleanly (`kill 22544`); confirmed no stray process remained
  afterward.

This confirms the app launches and wires up without crashing on real
notched hardware. It does **not** confirm anything about what appears on
screen or how it responds to input — that needs a human.

## The six checks

1. **Move the cursor onto the notch → island grows slightly (peek) with a
   spring.**
   Not eye-verified (no input injection, no screenshot). Supporting
   evidence: `NotchControllerTests.hoverPeeksAndUnhoverHides` pins
   `hidden → peek` on `setHovered(true)`; `NotchAnimationTests` pins the
   expand spring's constants and overshoot shape. Not sufficient on its own
   to claim the on-screen motion is correct.

2. **Move away → it collapses and disappears.**
   Not eye-verified, same constraints as (1). Supporting evidence:
   `NotchControllerTests.hoverPeeksAndUnhoverHides` (the unhover half) and
   `NotchWindowTests` covering `orderOut`-equivalent hit-testing (`nil` path
   claims nothing). `NotchPresenter.updateHover()` was rewritten in this task
   (see report) to only act when the hover boolean changes, and
   `syncWindowToVisibility()` orders the window out exactly when
   `controller.isVisible` is false — reasoned correct, not observed.

3. **Menu bar → Toggle Panel → island expands to the full panel size; again
   → collapses.**
   Not eye-verified. Note: this is the check where a real defect was found
   and fixed (see report) — the brief's `AppDelegate` called
   `presenter.controller.click()`/`.dismiss()` directly, which never
   reordered the window, so with the cursor away from the notch (the
   realistic position of the status item) nothing would have appeared on
   screen despite the model correctly reaching `.expanded`. Fixed by routing
   the menu action through a new `NotchPresenter.toggle()` that resyncs the
   window. `NotchControllerTests.clickExpandsAndDismissCollapses` covers the
   model transition; the window-resync half is untested by the automated
   suite (there is no window-observation test harness in this codebase) and
   was reasoned through, not observed running.

4. **Click the menu bar just left of the notch (e.g. Finder menu) → it opens
   normally.** Marked as the important, blocking check.
   Not eye-verified — flagging this plainly rather than inferring a pass.
   Supporting evidence, none of it a substitute for watching it happen:
   `NotchWindowTests.notchShapePathClaimsTheIslandAndNotTheMenuBarBesideIt`
   (pre-existing, passing, unmodified) asserts directly that a point beside
   the island's claimed path is not hit-tested. This task does not touch
   `NotchHostingView.hitTest` or `NotchWindow.setInteractiveShape` — the
   geometry that decides what is claimed is exactly Task 5's reviewed code.
   Task 6 only changes *when* `setInteractiveShape`/`interactivePath = nil`
   are invoked (on hover-change, on toggle, on rebuild), never the shape
   math itself. That is a reason for confidence, not a verification — a
   human must confirm this one before shipping.

5. **System Settings → Displays → change scaling → island repositions and
   still behaves.**
   Not eye-verified (requires System Settings interaction). Supporting
   evidence: `NotchGeometryTests.scaledModeYieldsDifferentButValidGeometry`,
   `NotchShapeTests.restingHeightsNeverShrinkAndAlwaysCoverTheCutout`,
   `NotchWindowTests.canvasIsAnchoredToTheTopCentreOfItsScreen` and
   `repositioningClearsTheStaleInteractivePath` cover the geometry and
   window-repositioning math in isolation.
   `didChangeScreenParametersNotification` → `rebuildForCurrentScreen()` →
   `window.reposition(for:)` was never exercised end-to-end with a real
   scaling change event in this session.

6. **Nothing is ever drawn inside the notch cutout itself.**
   Not eye-verified. Supporting evidence: `NotchRootView.islandContent`
   reserves `Color.clear.frame(width: notch.width, height: notch.height)`
   for the hole (unchanged from the brief; `Sources/NotchKit/NotchRootView.swift`),
   and nothing else is drawn at that position in the `HStack`. Source-level
   confirmable, not screen-confirmable from here.

## Bottom line

Automated coverage (49/49) plus the launch smoke test give reasonable
confidence the plumbing is sound, but **all six by-eye checks, including the
blocking check 4, still need a human to actually run `make dev` (after `make
cert` to create a local signing identity) and look at the screen** before
this is considered verified end to end.

---

# Task 8 manual checks — `PowerService` driving a live charging activity

Same environment as Task 6: no interactive mouse/keyboard input, no
screenshot capability, no Accessibility or Screen Recording grant, and (still)
no local codesigning identity (`security find-identity -v -p codesigning`
returns zero identities; `make cert` was not run — it is an interactive
step this session has no standing to perform unprompted). So `make dev`
itself cannot run (it signs before launching); the smoke test below again
runs the debug binary directly, as Task 6 did.

None of the six checks below were verified by eye. Recorded honestly per
item, not claimed as passing.

## Smoke test performed

The machine this session is running on happens to be on AC power and
charging, which made a genuinely useful live check possible for once (not
just source-level reasoning):

```
pmset -g batt
  Now drawing from 'AC Power'
  -InternalBattery-0 (id=35782755) 54%; charging; 4:22 remaining present: true
```

Launched `.build/debug/Ledge` directly (twice, pids 50643 and 50776), each
left running ~3–15s, then killed cleanly (confirmed via `ps` that neither pid
remained afterward):

- `lsappinfo list` showed the second run registered with the real
  WindowServer as `type="UIElement"`, checked in, alive.
- `log show --info --debug --predicate 'subsystem == "com.dedemahendra.ledge"'`
  (via `rtk proxy log show ...` — the direct invocation was mangled by this
  session's shell wrapper) captured, for **both** launches:
  `launched; notch <private>` — the last statement of
  `applicationDidFinishLaunching`, reached only after `NotchPresenter.start()`,
  `AppModel.start()` (which calls `PowerService.start()`, which calls
  `IOPSNotificationCreateRunLoopSource` and an initial `poll()` against the
  real IOKit power sources on this Mac), and both `StatusItemController`
  status rows completed without throwing or crashing.
- Filtering the same window to `category == "power"` (PowerService's own
  `OSLog` category) returned **zero lines at any level** — no error (so
  `IOPSNotificationCreateRunLoopSource` did not fail; `availability` stayed
  `.available`), no `"no power sources returned"` debug line (so it found and
  parsed the real battery), and critically no `"power event: ..."` line.

That last point is a real, live confirmation of **check 5 below**, not just
source-level reasoning: the machine was genuinely on AC power and charging at
launch, `PowerEventDeriver`'s first reading fired no event (by design — see
`PowerEventDeriverTests.firstReadingEmitsNothing`), so nothing was ever
inserted into `AppModel`'s queue, so no spurious charging activity was
announced. This is the one check in this document backed by something
stronger than "reasoned, not observed."

## Finding (fixed in fix round 1): a single activity showed no text at all

While implementing Step 11, tracing the actual geometry turned up something
worth flagging before, not after, a human sits down to run check 1 and 2.

`NotchMetrics.oneActivity.height` is pinned (Task 3, `NotchShapeTests
.specifiedTargetGeometryIsHonoured`) to exactly `notchRect.height` — per spec
§6, "One activity is minimal and notch-height." `NotchRootView.islandContent`
(Task 6, unmodified by Task 8) only renders `detailRow` when
`parameters.height > notch.height + 8`. Since `oneActivity.height` **equals**
`notch.height`, that condition is `x > x + 8`, which is false for any `x` —
not a near-miss depending on hardware measurements, a structural
impossibility, and true since Task 3 (confirmed: with the original hardcoded
`height: 32` it was equally `32 > 40`, false). `AppModel` only ever feeds one
`.power` record at a time, so `queue.visible.count == 1` for the common
lone-charging-event case, which drives `NotchController` to exactly the
`oneActivity` size — where, as originally shipped, `trailingEar` only ever
tested `overflowCount > 0` and `leadingEar` only ever drew an anonymous dot.
Net effect as originally shipped: the island sized and timed correctly but
showed **no text anywhere** for the single most common case.

**Fixed in fix round 1**, without touching `NotchMetrics` or
`NotchController`'s state→size mapping (both remain Tasks 2/3's reviewed,
pinned-by-test surface; spec §6's "1 activity = compact ears-only" is a
deliberate choice — layout C over layout B — not a bug, so growing the
island for one activity was rejected as the fix). Instead, `PowerEvent` now
exposes `compactText` (e.g. `"87%"` — a few characters, sized for the
trailing ear's ~38pt width, not the full title), threaded through
`ActivityRecord.compactText` → `NotchController.ActivityDisplay.compactText`
→ `NotchRootView.trailingEar`. The trailing ear now shows the overflow pip
when there's overflow, else the first activity's `compactText` when there is
one. See `Sources/PowerService/PowerEventDeriver.swift`,
`Sources/ActivityKit/ActivityRecord.swift`,
`Sources/NotchKit/NotchController.swift`, `Sources/NotchKit/NotchRootView.swift`.

Revised expectation for checks 1 and 2 below: a human running them today
should see the island widen to `oneActivity` size, the leading-ear dot, and
**the percentage in the trailing ear** (e.g. `"87%"`) — not the full
sentence (`"Charging · 87% · 24 min to full"`), which still only appears once
a second activity is concurrently queued (`twoActivities`, 62pt tall, has
room for `detailRow`). That remains a real, unaddressed product question for
a future task (what a lone HUD/notification/device activity — no
`compactText` producer of its own yet — should show), not something this fix
round expands scope to cover.

## The six checks

1. **Plug in the charger → island morphs out showing `Charging · NN% · NN min
   to full`, then collapses after ~3s.**
   Not eye-verified (no charger to physically toggle in this session, no
   screenshot). **Revised expectation per the finding above (now fixed):** a
   lone charging event shows the island at `oneActivity` size, the
   leading-ear dot, and `"NN%"` in the trailing ear — not the full sentence,
   which needs a second concurrent activity to have room. Supporting
   evidence: `PowerEventDeriverTests.plugInIsReported`,
   `.eventTitlesAreHumanReadable`, and the new
   `.compactTextIsAFewGlanceableCharacters` pin the event and both its full
   and compact text; `ActivityQueueTests` covers the 3s TTL
   (`ActivityKind.power.defaultTTL == 3`) and its expiry; `NotchControllerTests
   .activityShowsWithoutHoverAndRestsOnActivityState` pins hidden→activity on
   a nonzero count. None of this substitutes for watching it happen.

2. **Unplug → island shows `On battery · NN%`, then collapses.**
   Not eye-verified, same constraints as (1), same revised expectation (a
   lone unplug event shows `"NN%"` in the trailing ear, not the full
   sentence). Supporting evidence: `PowerEventDeriverTests.unplugIsReported`
   and `.compactTextIsAFewGlanceableCharacters`.

3. **Plug in, then hover the island as it is about to collapse → it stays
   until the cursor leaves.**
   Not eye-verified. This mechanism is orthogonal to the finding above (it
   governs *whether* the island stays open, not what text it shows, so it
   should hold even though check 1/2's text will not be visible for a solo
   activity). Supporting evidence: `ActivityQueueTests
   .hoverSuppressesExpiryAndUnhoverThenExpiresEverythingDue` pins that
   `prune(hovered: true)` drops nothing; `AppModel.prune()` passes
   `presenter.controller.isHovered` into that call every 0.25s. The
   hover-tracking mechanism itself (`NotchPresenter.updateHover`) predates
   Task 8 and is unmodified.

4. **Menu bar shows `Power — ready`.**
   Partially verified: the smoke test confirms the *code path* that computes
   and sets this string (`AppDelegate.applicationDidFinishLaunching` →
   `model.powerStatus` → `power.availability.statusText`) ran to completion
   without crashing on real hardware, with `availability` never observed
   moving to `.unavailable` (no error-level log). `ServiceAvailability
   .available.statusText == "ready"` is a fixed string, not dependent on
   runtime data. **Not visually confirmed** — reading the actual menu bar
   text needs a human; there is no Accessibility/screenshot path here to do
   it non-interactively.

5. **Launch the app while already plugged in → no spurious charging
   activity.**
   **Genuinely verified live**, not just reasoned — see "Smoke test
   performed" above. The real machine was on AC power and charging at both
   launches; the `power`-category log was empty at every level, meaning no
   `PowerEvent` was ever derived or yielded, meaning `AppModel.handle(_:)`
   was never called. This is the one check in this file (Task 6's or Task
   8's) backed by a live observation rather than by source-reasoning alone.

6. **Click the Finder menu while an activity is showing → the menu still
   opens.**
   Not eye-verified — flagging plainly rather than inferring a pass. Task 8
   does not touch `NotchWindow.swift`, `NotchHostingView.hitTest`, or the
   click-through geometry Task 6's check 4 already covers; it only changes
   *what is drawn* inside the already-reviewed interactive-region math, via
   `ContentFade`'s opacity and `detailRow`'s content — neither affects
   `setInteractiveShape`'s path. Reason for confidence, not a substitute for
   a human clicking it.

## Bottom line

Five of six checks remain by-eye-only and unverified in this session, same
structural reason as Task 6 (no input injection, no screenshot, no
Accessibility grant, no local signing identity). Check 5 is now backed by a
live log observation rather than pure reasoning — a step up from Task 6's
all-reasoned baseline. The geometry finding above (fix round 1) means a human
running check 1 or 2 today should expect the island to size and time
correctly **and** show a short percentage in the trailing ear for a lone
power activity — not the full sentence, which still needs a second
concurrent activity. That revised expectation is a traced, reasoned
prediction plus 19/19 `PowerServiceTests` green, not a guess, but it is still
not an eye-verified observation of pixels on a real screen.

---

# Fix wave — corrected predictions and new checks

Same environment constraints as every session above: no interactive
mouse/keyboard input, no screenshot capability, no Accessibility or Screen
Recording grant. This session went further than that baseline, though —
**it did not even run the launch smoke test** Task 6 and Task 8 did
(`.build/debug/Ledge` directly, or `make dev`), because `make cert`'s
keychain import needs an interactive "Allow" click this session has no
standing to trigger unprompted, and nothing about this fix wave changes
that constraint. So everything below is either (a) verified by an
automated test that actually runs, and said which, or (b) reasoned from
the diff, and said so — **nothing in this section is an eye-verified
observation, and none of it claims to be**.

## What was wrong, and what changed

A whole-branch review found two defects in `NotchRootView.swift` that made
island content invisible or misplaced in every state the six checks above
exercise:

1. **Content was opacity 0 outside `.expanded`.** The fade-in math compared
   the wrong two quantities (a height normalised against the global
   collapsed→expanded span, against a window defined over a transition's
   own 0→1 progress). Fixed by driving the fade from `controller.isVisible`
   and letting SwiftUI's `Animatable` interpolation supply the transition
   progress.
2. **Content rendered 100–145pt below the island**, over the desktop,
   unbacked, in every state but the tallest. `.overlay {}`'s default
   alignment is `.center`, applied to a `Shape` fill that occupies the
   whole 640×320 canvas, not the island's own drawn extent. Fixed with
   `.overlay(alignment: .top)`.
3. A third, smaller defect the new test below caught while verifying the
   first two: the detail row's height frame centred its content by
   default, so two stacked activity rows could overflow upward into the
   ear row/notch area instead of clipping safely below. Fixed by
   top-aligning that frame.

Full detail, including the exact arithmetic and the render test's
before/after pixel counts, is in
`.superpowers/sdd/2026-09-25-notch-shell-and-first-activity/final-fix-report.md`.

## New automated evidence (not eye-verification)

`Tests/NotchRenderTests` renders the real `NotchRootView` headlessly via
`ImageRenderer` (no window, no screen) for the one-activity, two-activity,
and expanded states, and checks the actual rendered pixels: at least one
content pixel lands inside the island's drawn bounds, none lands inside the
notch rect, and none lands outside the island's bounds. Confirmed this
fails against the pre-fix code (for the reasons above) and passes against
the fix, for all three states. This is real, automated, pixel-level
evidence that content is geometrically correct — but it is a synthetic
render, not a screenshot of the real app on real notched hardware, and it
says nothing about animation feel, timing, or input handling. Checks 1, 2,
and 6 below still need a human.

## Corrected expectation for checks already in this file

- **Task 8, checks 1–2** ("a human running check 1 or 2 today should expect
  ... a short percentage in the trailing ear"): that prediction assumed
  content was visible at one-activity size, which defect 1 made false for
  the entire time it was true on paper. With defect 1 fixed, the
  **original** fix-round-1 prediction is now actually deliverable: a lone
  charging/unplug event should show the island at `oneActivity` size, the
  leading-ear dot, and `"NN%"` in the trailing ear — not the full sentence.
  Still not eye-verified; now backed by the render test above in addition
  to the reasoning that was already there.
- **Task 6, check 6** ("nothing is ever drawn inside the notch cutout"):
  the previous supporting evidence only read the source structure, which
  never actually proved the hole stayed clear once defect 2 shifted
  everything downward (displaced content wouldn't have touched the hole
  either way — which is exactly why defect 2 needed a pixel-level check,
  not a source-level one, to be caught at all). The render test's second
  assertion now checks this directly, pixel by pixel, for all three states.

## New checks needed for this fix wave (none eye-verified)

Interaction and lifecycle changes with no prior manual-check coverage at
all, because the behaviour did not exist before this fix wave:

1. **Tap the island when it is showing (peek/activity) → it expands.**
   New: `NotchRootView` now has an `.onTapGesture` routed through
   `NotchPresenter.toggle()`. Reasoned correct (mirrors the menu bar's
   already-covered "Toggle Panel" path), not observed.
2. **Click anywhere outside the island while expanded → it dismisses.**
   New: a `.leftMouseDown` global monitor in `NotchPresenter`. Reasoned
   correct from Apple's documented global-monitor semantics (see the
   report), not observed.
3. **Press Escape while expanded → it dismisses.** New: a *local* keyDown
   monitor. Flagged plainly in the report as a real, unresolved tension:
   `NotchWindow.canBecomeKey` is hardwired `false`, so this window can
   never become key, and a local monitor structurally needs a key window
   to see keyDown — this is unlikely to fire while some other app has
   focus, which is the realistic case. A human should verify this
   specifically, and may find it simply does not work while focus is
   elsewhere; that would confirm the concern already on record rather than
   be a new finding.
4. **Turn Reduce Motion on/off in System Settings while Ledge is already
   running → springs switch to the crossfade (and back) without
   relaunching.** New: `NotchPresenter` now observes
   `accessibilityDisplayOptionsDidChangeNotification`. Not observed.
5. **Menu bar item's menu reads `power, app, ─, Quit Ledge` with Quit
   last**, regardless of how many status rows or action items exist.
   Previously read `power, app, ─, Quit Ledge, Toggle Panel` with Quit in
   the middle. Reasoned correct by tracing the exact call sequence against
   the new insertion logic (see the report); not observed.
6. **On a Mac with no battery (e.g. a desktop Mac), the menu bar reads
   `Power — unavailable — no internal battery`, not `Power — ready`.** New:
   `PowerService.poll()` now filters for the internal battery specifically
   and reports unavailability when none is found. Not observed on any
   battery-less Mac; this development session has no such hardware.
7. **Dismissing an open panel while an activity is live does not briefly
   flash the notch cutout uncovered**, and hovering from peek onto a
   one-activity island does not visibly dip before settling. Both are
   spring-selection fixes (item 4 in the report) with no automated
   coverage possible here — `NotchAnimationTests` still only pins the
   spring constants themselves, not which one a given transition picks.
   Needs a human watching the actual motion.

## Bottom line

Nothing in this fix wave has been eye-verified — this session did not even
attempt the launch smoke test earlier sessions ran. What's new is a
pixel-level automated test proving the two worst defects are actually
fixed in the rendered output, not just in the reasoning about the code,
plus seven new behaviours (above) that have no manual verification at all
yet and did not exist before this pass. Before shipping, a human needs to:
run `make cert` once (interactive), `make dev`, and go through Task 6's
six checks, Task 8's six checks (with the corrected expectation above),
and the seven new checks in this section.

# Task 4 manual checks — `OSDSuppressor`

Performed from the same unattended CLI agent session described throughout
this file: no interactive mouse/keyboard input, no screenshot capability,
and no Accessibility/Input Monitoring grant available to this process. That
matters more than usual for this specific task, because the thing being
checked — Apple's stock volume/brightness overlay — is driven by real
hardware media-key HID events, not by a value change, and Task 4's own
constraints forbid requesting Accessibility/Input Monitoring to synthesize
one. So the brief's literal Step 5 procedure (`make dev`, press volume
keys, watch for the overlay) could not be carried out here. Recorded
honestly below rather than claimed.

**Also relevant: `OSDSuppressor` is not wired into the running app yet.**
Tasks 2–4 build the three services; composing them into `Ledge`'s
`AppDelegate` (calling `recoverAtLaunch()`, `setSuppressing(true)`,
`shutdown()`) is Task 5's job. So even with key-press access, `make dev`
would not exercise suppression at all right now — there is nothing in the
running app yet that calls into `OSDSuppressor`. The checks below verify
what is checkable before that wiring exists; the brief's actual Step 5
procedure needs to be re-run by a human (or an agent with input/screenshot
access) after Task 5 lands.

## What was checked

1. **No codesigning identity exists in this environment**
   (`security find-identity -v -p codesigning` → "0 valid identities
   found"), matching the precedent already recorded elsewhere in this file.
   `make dev`/`make sign` cannot run here at all, independent of the
   composition-ordering point above.

2. **`OSDUIHelper` is confirmed not resident**, matching the task's
   verified environment facts: `pgrep -xl OSDUIHelper` found nothing at
   baseline.

3. **Tried a headless way to trigger it anyway, and confirmed it does not
   work**: changing system volume via `osascript -e "set volume output
   volume N"` several times in a row did not launch `OSDUIHelper`
   (`pgrep` still found nothing afterward). This confirms the overlay is
   tied specifically to the hardware media-key event path, not to CoreAudio
   volume changes — consistent with `VolumeObserver` (Task 2) and
   `OSDSuppressor` needing to be independent mechanisms, and confirms there
   is no scriptable, permission-free way to trigger the real overlay from
   this environment.

4. **Validated the actual `kill()`-based signal mechanics against a real
   process** (a spawned `sleep 300`, standing in for the helper, since the
   real one cannot be launched here): `kill -STOP` brought it to `ps`'s `T`
   state, `kill -CONT` brought it back out of `T`, and sending `SIGSTOP`
   twice in a row was confirmed idempotent (state stays `T`, no error) —
   this is exactly what `OSDSuppressionPolicy`'s sweep relies on needing no
   process-state inspection. This exercises the identical `kill(pid,
   SIGSTOP)` / `kill(pid, SIGCONT)` calls `OSDSuppressor.apply(_:)` makes,
   just against a stand-in pid rather than a real `OSDUIHelper` one.

5. **Validated `NSRunningApplication.runningApplications(withBundleIdentifier:)`**
   — the real API `helperPIDs()` wraps — actually runs cleanly from a plain
   command-line process (no crash, no hang), the same execution context
   `swift test` uses (not a signed `.app` bundle): returned an empty array
   both for `com.apple.OSDUIHelper` (not running) and for a bundle id that
   can never exist. This is the exact call `OSDSuppressor` makes on every
   sweep tick and at launch recovery; confirming it behaves under `swift
   test`'s process context (rather than only inside a full signed app)
   closes a gap the automated suite itself doesn't cover, since none of
   `OSDSuppressorTests.swift`'s 7 tests instantiate `OSDSuppressor` itself
   (by design — they test the pure `OSDSuppressionPolicy` decisions; the
   brief's own Step 1 tests don't exercise the shell either).

6. **Full package build succeeds** (`swift build`) and the full suite
   passes (122/122 at the time of this task) with `OSDSuppressor` compiled
   in as part of `HUDService`.

## What remains genuinely unverified

Everything that requires either (a) a real hardware media-key event, or
(b) `OSDSuppressor` actually wired into the running app (Task 5):

- That `setSuppressing(true)` actually keeps Apple's overlay from
  appearing when volume/brightness keys are pressed for real.
- That the repeating sweep (`sweepInterval` = 0.75s) actually catches a
  real on-demand `OSDUIHelper` launch before it draws, rather than after —
  timing against a real process launch was not observable here.
- The crash-recovery scenario exactly as the brief describes it end to end
  (`pkill -9 -x Ledge`, confirm a real `OSDUIHelper` is left in `T` state,
  relaunch, confirm `recoverAtLaunch()` resumes it, quit cleanly, confirm
  the stock overlay returns). The `SIGSTOP`/`SIGCONT` mechanics underneath
  this are verified (#4 above) and the unconditional-resume *decision* is
  proven by `launchRecoveryResumesUnconditionallyWhenNotSuppressing` and
  `launchRecoveryStillResumesFirstEvenWhenAboutToSuppress`, but the
  end-to-end real-process version of this — the one the brief calls "the
  one failure that damages the user's system rather than the app" — needs
  a human, or an agent with input and screenshot access, after Task 5.
- The `atexit` handler firing on real process termination paths (it cannot
  be triggered by a unit test, and this session never ran `Ledge` as a
  signed app to terminate).

**Recommendation for whoever picks this up after Task 5:** run the brief's
Step 5 procedure verbatim once composition exists, paying specific
attention to the crash-recovery half — that is the one path where a bug
degrades the user's system rather than just this app.

# Task 5 manual checks — `HUDService` and the HUD island view

Unlike Task 4, this session found a working, signed, running `Ledge.app`
already on the machine (`/Applications/Ledge.app`, self-signed with the
"Ledge Dev" identity). That let far more of this task's Step 9 be checked
directly than Task 4's note anticipated — including two corrections to
that note itself, below.

## Correction to the Task 4 entry above

Task 4's entry says `security find-identity -v -p codesigning` → "0 valid
identities found" means `make dev`/`make sign` "cannot run here at all."
That conclusion does not follow, and this session confirmed it: `-v` lists
only *trusted* identities, and `scripts/make-cert.sh`'s own comment says so
("a self-signed certificate is legitimately untrusted... `codesign` signs
happily with an untrusted identity"). The "Ledge Dev" identity is present
(`security find-certificate -a -c "Ledge Dev"` finds it) and both
`make dev` and `make install` ran successfully in this session, building,
signing, and launching the app with no prompts or errors. Recorded here so
the `-v` result isn't mistaken for a hard blocker again.

## What was checked

1. **Full package build, debug and release** (`swift build`, `swift build
   -c release`) — both clean, no warnings besides the known CLT linker
   search-path noise.

2. **Full suite passes: 126/126** (`make test`), up from the 122 this task
   started with — `NotchRenderTests` grew from 5 to 8 (three new tests
   pinning `symbolName`/`barFill` rendering, described in the task report),
   `HUDServiceTests` grew from 32 to 33 (net: -1 from consolidating the two
   `launchRecoveryActions` cases into
   `launchRecoveryAlwaysResumesUnconditionally` per a mid-task correction —
   see the task report — +2 for `composedAvailability`). Every other
   target's count is unchanged.

3. **`make dev` and `make install` both actually run here** (see the
   correction above) — built, signed, launched `/Applications/Ledge.app`
   for real, not simulated.

4. **Menu bar content verified live**, via `System Events` /
   Accessibility (`osascript` querying `menu bar items of menu bar 1` of
   the running `Ledge` process — no synthetic input, just reading what is
   actually on screen): the running app's status menu read exactly
   `HUD — ready, Power — ready, Ledge — running, Toggle Panel, Toggle
   Stock OSD Suppression, missing value, Quit Ledge` — the exact order
   `StatusItemController`'s insert-at-0 / insert-above-Quit rules predict
   for the order `AppDelegate.applicationDidFinishLaunching` calls
   `setStatus`/`addItem` in. Confirms Step 6/7's wiring end to end, not
   just in `NotchKitTests`.

5. **Startup log confirms `composedAvailability` for real**: `log show`
   against the running process shows `hud ready, brightness backend
   polling` — i.e. on this machine, at least one channel (here, brightness
   via the polling fallback) came back available, `composedAvailability`
   correctly folded that into `.available`, and the menu bar's "HUD —
   ready" (#4) matches.

6. **The full volume pipeline fires end to end against real CoreAudio**,
   not just in `HUDEventDeriverTests`. A temporary log line was added to
   `AppModel.handle(_ event: HUDEvent)` for this check only, exercised via
   `osascript -e "set volume output volume N"` (confirmed by Task 4's own
   finding to go through real CoreAudio, just not through the hardware
   media-key path `OSDUIHelper` watches), then reverted before committing
   (`git diff` confirmed clean). Observed in the log, in order, for a
   40 → 60 → 45 → 30 (+ mute) → unmute sequence:
   ```
   volume(level: 0.400..., muted: false)
   volume(level: 0.600..., muted: false)
   volume(level: 0.450..., muted: false)
   volume(level: 0.300..., muted: false)
   volume(level: 0.300..., muted: true)
   volume(level: 0.300..., muted: false)
   ```
   Every level change fired, the mute toggle fired separately at an
   unchanged level (proving mute is tracked independently of level, per
   `muteTogglingFiresEvenAtTheSameLevel`), and the values match what was
   actually set. This is real `VolumeObserver` → `HUDEventDeriver` →
   `HUDService`'s `AsyncStream` → `AppModel.handle` → queue, observed live.

7. **The brightness pipeline fired end to end too, unprompted** — while
   the same temporary logging was in place, something on the machine
   dimmed the display for real (not scripted; no headless brightness
   setter was found — `which brightness` came back empty), and the log
   shows eight `brightness(level: ...)` events tracking it smoothly down
   from 0.75 to 0.3125. Confirms the polling backend (`BrightnessObserver`
   backend reported "polling" in #5 above) is not just reading a value
   once at launch but genuinely observing change over time.

8. **`Toggle Stock OSD Suppression` clicked twice via Accessibility**
   (on, then off again, restoring the default) — the app stayed at the
   same PID throughout, i.e. did not crash either transition. With
   `OSDUIHelper` not resident (#9), there was nothing for
   `OSDSuppressionPolicy.actions` to actually signal, so this confirms the
   toggle is wired and safe, not that suppression itself does anything
   observable here.

9. **`OSDUIHelper` confirmed not resident throughout** every check above
   (`pgrep -xl OSDUIHelper` → exit 1 before, during, and after) — consistent
   with Task 4's finding that nothing short of a real hardware media-key
   event launches it.

## What remains genuinely unverified

Same fundamental limit as Task 4, now with composition in place to remove
the second reason: no hardware media-key event, no screenshot, no
Accessibility/Input Monitoring grant to synthesize one.

- That the running island actually shows the `symbolName` glyph and the
  filling `barFill` bar on screen, styled and positioned as intended.
  `NotchRenderTests` proves this at the pixel level (headless
  `ImageRenderer`, colour-tagged content, exact bounds/budget checks) for
  every state this task added coverage for, which is strong evidence — but
  it is not the same as a human (or a screenshot-capable agent) actually
  looking at the notch.
- Apple's stock overlay actually being suppressed/restored by
  `setSuppressing`/the toggle, against a *real* `OSDUIHelper` triggered by
  a real key press — `OSDUIHelper` still cannot be launched headlessly
  here (#9), so this is exactly the gap Task 4's entry already flagged,
  now with the wiring in place to actually test it.
- Connecting a real Bluetooth audio device mid-session (spec's "Review
  Focus 1", AirPods scenario) — no such device is available to this
  session. See the task report's concerns section for a related design
  gap this surfaced: `HUDEventDeriver.reset()` exists and is unit-tested
  (`resetForcesTheNextReadingToBeTreatedAsFresh`) for exactly this
  scenario, but nothing in `VolumeObserver`'s current public surface gives
  `HUDService` a signal to call it from, so a device rebind's first
  reading is not distinguished from a real user change.
- The `atexit` restoration path on a real signal-kill (same gap Task 4
  noted; still untestable without actually killing a running signed app
  with `OSDUIHelper` resident under it).

## Bottom line

Everything checkable without hardware key-press/screenshot access was
checked, including two things Task 4 assumed were unreachable here
(codesigning, and therefore `make dev`/`make install`) and two full,
real, end-to-end pipeline firings (volume via `osascript`, brightness
unprompted). What remains is exactly the on-screen/real-overlay
confirmation every prior task in this file has also deferred to a human
or a screenshot-capable agent.

# Task 8 manual checks — now-playing in the island

Same environment constraints as every check above: unattended CLI agent, no
synthetic mouse/keyboard input, no screenshot capability. No codesigning
identity in the keychain this session (`security find-identity -v
-p codesigning` → 0 identities), so `make install`/`make dev` could not be
used as written. Substituted: `make bundle` (unsigned build) followed by
`codesign --force --sign - --identifier com.dedemahendra.ledge dist/Ledge.app`
(ad-hoc signing, no identity required), then `open dist/Ledge.app` — this
produces a real, properly bundled `.app` with the vendored adapter under
`Contents/Resources`, launched the normal way (not the raw debug binary),
which matters here specifically because `AdapterLocator.inMainBundle()`
resolves paths relative to `Bundle.main.resourceURL`.

## What was checked

1. **The app launches clean with the new media wiring in place.**
   `/usr/bin/log show --info --debug --predicate 'subsystem ==
   "com.dedemahendra.ledge"'` against the ad-hoc-signed bundle showed, in
   order: `hud ready, brightness backend polling`, then `launched; notch
   <private>` — the same final statement every prior task's smoke test
   confirmed reaches only after `AppDelegate.applicationDidFinishLaunching`
   runs to completion. Critically, **no `media unavailable` line appeared**
   this time (contrast with the raw-debug-binary run below) — see #2.

2. **The vendored adapter actually launches and stays up on real
   hardware.** `ps` after launch showed a second process beside `Ledge`
   itself: `/usr/bin/perl .../Contents/Resources/mediaremote-adapter/
   mediaremote-adapter.pl .../MediaRemoteAdapter.framework stream` — the
   exact command `MediaRemoteSource.run()` builds. This proves
   `AdapterLocator.inMainBundle()` resolved real paths, `locator.validate()`
   passed, `MediaRemoteSource.probe(locator:)` passed (a failed probe logs
   and never calls `launch()`), and the real `stream` subprocess is running
   under `/usr/bin/perl` (entitled, per the design doc). Both processes
   (`Ledge`, the adapter) were still alive and not crash-looping 49s later
   (`ps -p ... -o pid,etime,command`).

3. **Graceful degradation, confirmed the OTHER way too.** Running
   `.build/debug/Ledge` directly (bypassing `make bundle`, so
   `Bundle.main.resourceURL` does not contain `mediaremote-adapter`)
   logged `media unavailable: unavailable — adapter script missing from
   bundle` and then still reached `launched; notch <private>` — i.e. the
   app completes startup and HUD/power keep working with media entirely
   absent, no crash, no modal alert. This is the closest this environment
   can get to Step 9's "delete the adapter and relaunch" check without a
   codesigned install to delete a resource from.

4. **Menu bar status row — reasoned, not eye-verified, and here is
   exactly why not.** `AppDelegate.applicationDidFinishLaunching` calls
   `item.setStatus(key: "media", text: "Media — \(model.mediaStatus)")`
   unconditionally, immediately before the final `Self.log.info("launched;
   ...")` line — since #1/#2 confirm that final log line was reached, the
   call before it structurally must have executed without throwing
   (`StatusItemController.setStatus` has no failure path). Attempted to
   confirm this on screen via the same Accessibility technique the Task 6
   fix-wave check used (`osascript` querying `System Events`): it failed
   for a different reason than "no permission was ever granted" — `every
   process whose name is "Ledge"` only ever returned the **pre-existing,
   already-running, separately-installed** `/Applications/Ledge.app`
   (pid 88107, an older build with no Media row, launched before this
   session), never the freshly ad-hoc-signed `dist/Ledge.app` instance
   (confirmed alive and correctly PID'd via `ps`/`lsappinfo` throughout).
   Whatever Accessibility trust exists in this environment appears scoped
   to that specific earlier bundle/signature, not to a fresh ad-hoc
   signature from this session, and granting new Accessibility trust is
   the same "requires a human to click Allow" wall every check above has
   already hit. Reasoned correct from the log evidence in #1, not observed
   on screen.

5. **Clean shutdown attempt.** Tried the same Accessibility-driven "click
   Quit Ledge" approach used successfully in the Task 6 fix-wave check;
   it silently targeted nothing (same root cause as #4 — the query cannot
   see the new instance), so this did not actually exercise
   `applicationWillTerminate` → `model.stop()` → `media.stop()`. Not
   claimed as verified; the processes were instead cleaned up directly
   (`kill -9`) once the checks above were complete.

## What remains genuinely unverified

- Artwork/title/artist/scrubber/controls actually appearing and working on
  screen, styled as intended. `NotchRenderTests` (11 assertions across 4
  new tests this task added, all green) proves the pixel-level geometry —
  content inside the island, clear of the notch, the panel's ideal height
  under its 86pt budget — for every state Task 8 touches, using the same
  headless `ImageRenderer` technique as every prior task's coverage. That
  is strong evidence the layout is correct; it is not the same as a human
  looking at the notch.
- Play/pause/next/previous and drag-to-seek against a real playing track —
  no music was played during this session (nothing was actively playing
  against the real adapter, so `hasMedia` stayed false throughout and no
  activity was ever inserted) — combined with no synthetic input capability
  to press the panel's buttons or drag its scrubber even if something were
  playing.
- Switching source apps (Music → Spotify → a browser tab) and the 1Hz tick
  visibly advancing/freezing on play/pause — same root blocker (nothing was
  playing).
- The HUD-preempts-media-then-returns sequence (spec's priority
  interaction) on screen — `ActivityQueue`/`NotchController` are unit-tested
  for this precisely (`ActivityQueueTests`, `NotchControllerTests`), and the
  render tests prove both surfaces are geometrically safe independently, but
  the live *sequence* — volume HUD taking the leading ear, then handing it
  back to media's artwork after 1.5s — was not watched happen.

## Bottom line

Went further than a plain smoke test where the environment allowed it: a
real ad-hoc-signed bundle, a real spawned adapter subprocess, confirmed
stable over time, plus the deliberate negative check (raw debug binary,
adapter genuinely absent) proving graceful degradation on both sides of
that boundary. What is not verified is on-screen appearance/interaction —
the same category every task in this file has deferred to a human or a
screenshot-capable agent, for the same reason each time.

# HUD polish — reference-style volume/brightness island

**Date:** 2026-09-28. Branch `code-check` on top of `notch-shell-and-services`.

## What changed

A lone volume/brightness activity now gets its own island size
(`NotchMetrics.hud`: notch width + 2 × 90 pt, still notch-height) and its own
ear layout: glyph + "Sound"/"Display" label leading-aligned on the left, a 5 pt
× 68 pt bar with a 10 pt trailing inset on the right. Content also blurs in/out
with the fade (`ContentFade.blurRadius`, 0 at rest). Every other one-activity
island keeps 255 pt; a HUD with company keeps the two-slot size.

## Where the numbers came from

A 20 s, 1060 × 192 px screen recording of the reference app's HUD (2× scale,
so 2 px per point), frames extracted at 2 fps and scanned pixel by pixel:

| Measured | Reference | Ledge (rendered at 2×) |
| --- | --- | --- |
| Pill width | 720 px | 718 px |
| Glyph, from pill's left edge | 21–45 px | 18–46 px |
| "Sound" label | 68–137 px | 67–138 px |
| "Display" label | 68–149 px | 68–151 px |
| Bar starts | 564 px | 562 px |
| Track length / right inset | 136 px / 20 px | 136 px / 20 px |
| Bar height | ~9.4 px | 10 px |
| Track brightness | ~23 % white | 22 % white |

## Verified

- `make test`: 193 tests across 7 targets pass, including new
  `hudSizeGivesEachEarTheMeasuredWidth`,
  `aLoneHUDActivityGetsTheHUDSizeAndNothingElseDoes`, and the two render tests
  re-pinned to `metrics.hud`.
- Headless `ImageRenderer` snapshots of Sound 40 %, Sound 90 %, Display 70 %,
  muted, and a lone power activity, measured against the reference frames as
  above (temporary test, deleted after use).

## Not verified

- The live morph on the real notch — the spring and the blur-in were not
  watched on screen; only the resting frame was compared.

# Hover-to-expand (2026-09-28)

## What changed

`NotchController.recomputeState()` now derives `.expanded` from hover: cursor
over the island + `media != nil` opens the panel, cursor leaving closes it,
`setMedia` re-derives so media arriving/leaving under a parked cursor
opens/closes it too. `click()` (tap, or "Toggle Panel") now sets
`isPinnedOpen`, which hover cannot close; `dismiss()` clears it. Hover with
nothing playing is still peek; hover over a lone HUD/battery activity stays
at activity size.

## Verified

- `make test`: all targets pass, including four new `NotchControllerTests`
  covering open-on-hover/close-on-leave, no-media hover, media arriving under a
  parked cursor, and pinned-vs-hover-opened.
- Launched via `make dev`.

## Not verified

- On-screen feel of the hover open/close on the real notch (no hover-intent
  delay was added; opening is immediate on entering the island's region).

# HUD owns the island while live (2026-09-28)

## What changed

Screenshot from the user: with music playing, a volume press landed in the
two-activity layout (HUD + sticky media) — a 342 × 62 island with the glyph
stranded top-left, a 38 pt ear bar, "Sound" as a detail-row title and a second
bar under it. `NotchController.isHUDLeading` (was `isSoloHUD`) now makes a
LEADING HUD take `NotchMetrics.hud` regardless of what is queued behind it, and
the trailing ear's bar beats the overflow pip. One row, one bar, same shape as
the reference; the artwork returns when the HUD expires 1.5 s later.

## Verified

- `make test` passes; `aLeadingHUDActivityGetsTheHUDSizeWhateverIsBehindIt`
  and the re-pinned `hudSymbolAndBarAlongsideAnotherActivity…` render test
  cover HUD + media, HUD + overflow, and non-HUD pairs.
- Headless snapshot of HUD + media at rest (temporary test, deleted after use).

# System HUD replacement via media-key interception (2026-09-28)

## Why

The user's screenshot showed the stock pill ("MacBook Air Speakers" slider under
the Sound menu bar item) next to Ledge's own HUD. `OSDSuppressor` was already
on and did nothing: on this macOS the pill is `MenuBarAgent`'s, not
`OSDUIHelper`'s — see `docs/private-api-notes.md`.

## What was checked

- Window-list diff during a real volume key press identifies `MenuBarAgent` as
  the pill's owner, and shows it also owns the menu bar window (so it is not a
  SIGSTOP candidate).
- A scripted `set volume` (osascript) opens no new window — the pill is
  key-driven, so consuming the key is sufficient.
- `make test`: 202 tests pass; `MediaKeysTests` pins the `data1` decoding for
  all five keys (down/up/repeat), pass-through of other keys, sixteenth and
  sixty-fourth steps, grid snapping and clamping.
- `make dev` launches; on first launch without the grant the interceptor
  prompts for Accessibility and the menu row reads "System HUD — needs
  Accessibility …".

## Not verified here

- That the pill actually stays hidden once Accessibility is granted (needs the
  grant, which only the user can give, then a real key press). If it still
  shows, the next suspects are: the tap not being created (check the menu row),
  or the pill also listening to a value-change path for keys in particular.
- Fine steps (Shift+Option) and key auto-repeat on real hardware.
- The system's "play feedback when volume is changed" pop is NOT reproduced
  when Ledge handles the key.

# DeviceService (2026-09-28)

## What was checked

- `make test`: 211 tests pass; `DeviceServiceTests` pins baseline/duplicate
  suppression, the built-in route being announced by name, glyph/battery
  presentation, transport mapping, and battery name matching.
- `make dev` launches and stays up. The first attempt, with `IOBluetooth`,
  aborted under TCC ("attempted to access privacy-sensitive data without a
  usage description … NSBluetoothAlwaysUsageDescription") — three crash
  reports at 19:37–19:38; the Bluetooth observer was removed rather than
  taking on the prompt.

## Not verified

- A real route change on this machine: only the built-in output was present
  during the session, so no `outputChanged` event could be produced. Connect
  AirPods and expect their name + battery in the island for 3 s, then their
  glyph in the leading ear while the activity is live.

# Click-through fix (2026-09-28)

User report: "click notch, after that can't click anything". Cause and fix in
spec §5 (Hit testing, "Corrected 2026-09-28") and `NotchWindow.init`. Also
changed: a tap on a hover-opened panel no longer pins it
(`NotchController.tap()`).

## Verified

- `make test`: window default is mouse-transparent; `setAcceptsMouse` is
  reversible; `shouldAcceptMouse` truth table; `tap()` semantics.

## Not verified

- On screen: with the panel open, clicking a Superset tab under the canvas
  (screen x 415–1055, y 0–320) must land on Superset AND close a pinned panel.
  Hover, then click a panel button, must still work.

# Lock-screen presence (2026-09-28)

## Verified

- `make test`: lock → expanded with media (not pinned), unlock → back; lock
  with nothing playing → hidden, with a power activity → activity size; a
  pinned panel survives lock/unlock; the observer maps exactly the two
  `loginwindow` notifications; the display-only card renders inside the
  island and clear of the notch.

## Not verified

- On the real lock screen (⌃⌘Q with music playing): the card should appear
  hanging from the notch above the lock UI, without the five control
  buttons, with the scrubber still ticking; unlocking should collapse it to
  the compact island. Whether the display-only card is worth keeping at all
  is a judgement to make there — the spec sequenced this last so it can be
  cut without touching anything else.

## Lock-screen result (2026-09-28, later the same evening): not visible

Checked with a detached diagnostic polling `CGWindowListCopyWindowInfo` at 2 Hz
across four lock/unlock cycles, plus two throwaway apps showing labelled
panels, and the user looking at the real lock screen:

- The `com.apple.screenIsLocked` / `screenIsUnlocked` notifications fire;
  Ledge's window went to layer 2147483629 on every lock and back to 26 on
  unlock, and stayed `onscreen=true` throughout.
- `loginwindow`'s lock UI is two windows at layers 2001 (30000×30000 backdrop)
  and 2004 (1470×956 UI); `coreautha` at 1000. `CGShieldingWindowLevel()` is
  2147483628 here.
- During the lock transition every user window, Ledge's included, is scaled
  by ~0.91 about the screen centre for ~0.5 s; the lock windows are not. The
  lock screen is a separate composited layer, not a window level.
- Test panels at levels 1000, 2005, 3000 and shield+1, opaque and labelled,
  created BEFORE the lock: none visible on the lock screen (user report:
  "no one"). A second variant creating them 1.5 s AFTER the lock notification
  was armed but not run — the user parked the feature.
- Screenshots are not evidence here: Ledge's window reports
  `kCGWindowSharingState = 0` (excluded from capture) although nothing in
  the code sets `sharingType`; presumably a side effect of the non-activating
  panel configuration. Worth understanding before relying on screenshots for
  anything else.

Conclusion: parked. See spec §7.

# Device blip over music (2026-09-28)

User screenshot: "External Headphones" plugged in with music playing landed
in the two-slot layout (laptop glyph top-left, name under the hole, empty
slab). Now: `NotchController.isDeviceLeading` keeps the one-activity island;
with media present the artwork stays left and the device icon replaces the
visualizer/progress sliver on the right (`NotchRootView.deviceIcon`). The
jack's "External Headphones" gets the headphones glyph (name beats transport).

## Verified

- `make test`: controller size rule, glyph mapping, render test for the
  over-music case, headless snapshot of both ears.

## Not verified

- Live: plug/unplug headphones while playing — expect the right ear to swap
  to the headphones glyph for 3 s and back to the visualizer.

# Paused media ear (2026-09-28)

User asked what to replace the paused-state accent progress sliver with.
Answer: nothing new — the same visualizer bars, held at their resting pose
and dimmed to 40 %, so playing→paused stills one element instead of swapping
two. Progress lives in the panel's scrubber. `compactMediaProgress` removed.

# Power blip polish (2026-09-28)

Plugging in over music used to land in the two-slot layout with a grey dot.
`PowerEvent` now carries `symbolName` + `earLabel`; `ActivityRecord`/
`ActivityDisplay` carry `label`; `NotchController.hasLabelledEars` (HUD or
power) selects the `hud` island; the trailing value is right-aligned at the
label's weight, 10pt in, so its end lines up with the HUD's bar.

## Verified

- `make test`; snapshots of charging alone and over music.

## Not verified

- Live plug/unplug with music playing.

# Brightness HUD on charger plug/unplug (2026-09-28)

User report: the "Display" HUD fired when the charger went in or out. macOS
dims the display slightly on battery and brightens it back on AC; the 10Hz
value poll saw that as a change.

Fix, two layers (`HUDService.handleObservedBrightness`):
- tap active: brightness HUDs come only from `MediaKeyInterceptor`'s own
  writes (`onBrightnessApplied`, instant); observed changes only re-baseline.
  Control Center's slider therefore shows no HUD — as in macOS itself.
- tap inactive: an observed change must land on the sixteenths key grid
  (`HUDEventDeriver.isOnKeyGrid`) and is held 300 ms so a power event within
  3 s before/after (`notePowerSourceChanged`, called from
  `AppModel.handle(PowerEvent)`) vetoes it.

Not verified live; auto-brightness drift that happens to land on the grid
without the tap can still show a HUD.

## Power blip, second pass: no words

User: "remove the text". The power blip is back to the one-activity island
with the new glyphs (bolt/plug/battery fill) left and the percentage right;
the `label` plumbing added for it is removed again. HUD words stay.

# HUD, second pass: glyph + percentage (2026-09-28)

User: remove the text, replace the bar with a percentage. The volume/
brightness HUD is now the one-activity island — glyph (waves/rays lit by
level) left, "50%" right; mute is the slashed speaker + "0%". The wide HUD
island (`NotchMetrics.hud`, `hudEarWidth`), the ear label and the bar are
removed. HUD, power and device blips now share one ear vocabulary.

# Output switching in the panel (2026-09-29)

## Verified

- `make test`: glyph vocabulary shared with the route blip; the catalog on
  this machine lists ≥1 output with exactly one default and unique UIDs;
  re-setting the current default succeeds and an unknown UID is refused;
  controller stores outputs and forwards `selectOutput`; the picker row
  measures the same height as the control row and within the budget.
- Headless snapshot of the card with the picker open.

## Not verified

- Live: hover with music playing, tap the output glyph (fifth control), pick
  a device, hear the route change and see the device blip in the ears. Only
  one output was present on this machine during the session, so the button
  was dimmed here.

# Cleanup (2026-09-29)

Removed: `ArtworkAccent` (nothing drew with it once the compact bars went
white) and the two-slot layout (`NotchMetrics.twoActivities`, the
non-expanded detail row) — unreachable once HUD, power and device blips each
own the island alone. Three render tests that pinned the two-slot budget went
with it. `make test` passes.

# Motion polish (2026-09-29)

See spec §5 "Motion polish". Verified: `make test` (resting layouts unchanged;
`springDirectionIsDecidedByArea` pins the new rule). Not verifiable headlessly:
the live morph — ears travelling with the shape, blip-to-blip crossfades, the
card's fade on collapse. Judge on the notch.

# Shuffle state (2026-09-29)

`MediaPayload` now decodes the adapter's `shuffleMode`/`repeatMode` (MediaRemote
now-playing info keys the framework passes through when the source reports
them — Music/Spotify do, browsers do not). The panel's shuffle button shows
on (full glyph + dot), off (dim) or unavailable (dimmer, disabled). Repeat is
decoded but has no control since the output picker took its slot.

Not verified live: only a browser was playing during the session, so the
button was in its "unavailable" state here. Play something in Music, toggle
shuffle there, and the dot should follow within a diff.

# Media clickable (2026-09-29)

Clicking the card's artwork or title brings the playing app to the front
(`NotchIntent.openSource` → `AppModel.openSourceApp`: LaunchServices
`openApplication(at:)` by bundle id, pid `activate()` as fallback). The
visualizer is not part of the button. Not verified live.

# Music apps only (2026-09-29)

`MediaSourcePolicy` allow-lists music players by bundle id;
`AppModel.handle(_ payload:)` treats anything else as nothing playing (no
artwork, no panel, no position tick). Tests cover the list, case-insensitivity,
browsers, QuickTime, Zoom and a missing id. Live check: a browser video should
no longer appear in the island; Music/Spotify still should.

# Review fixes (2026-09-29)

A medium-depth review of the whole branch (11 finder passes, 15 findings)
after the day's work. Fixed, each with a test where the scenario could be
pinned:
- media: adapter callbacks carry a generation and are ignored after
  `stop()`/relaunch (no relaunch-after-stop race); `terminate()` disarms the
  pipe readers; `reapOrphans` is async like `probe`; an enveloped `null`
  payload clears state.
- keys: key-ups are consumed only when their key-down was
  (`MediaKeyUpTracker`); the tap dies with the interceptor (`deinit`).
- brightness targets the built-in display, not `CGMainDisplayID()`.
- volume observer and interceptor now both prefer VirtualMainVolume.
- battery: best (exact, then longest) product match, not first.
- menu: status rows in the order added; rows follow ANY service's status via a
  per-tick fingerprint; no retain cycle through the refresh closure.
- lock screen: the artwork button is disabled in display-only mode.
- artwork decoded once per change (`NotchController.mediaArtworkImage`).
Deferred: a shared process-supervisor type (one subprocess exists).

# Launch at login (2026-09-29)

`LoginItem.ensureRegistered()` (`SMAppService.mainApp.register()`) on every
launch; a menu row with a fix appears if approval is pending or the app moved.
Verified: build + tests; the registration itself and the system notice need
the real launch (`make dev` did it — check System Settings › General › Login
Items for "Ledge").

# Caps Lock blip (2026-09-29)

`CapsLockObserver` polls `CGEventSource.flagsState(.combinedSessionState)` at
10 Hz (no permission); `HUDEventDeriver.capsLockChanged` baselines then fires;
`HUDEvent.capsLock` presents as `capslock`/`capslock.fill` + "On"/"Off".
Tests cover the deriver and presentation. Live: press Caps Lock — a 1.5 s
blip, at most 100 ms after the key.

# Output picker as a list (2026-09-29)

User: "can make this expand bottom?" The chips row is replaced by a list
below the controls; the island grows by `outputRowHeight` per output while
open (`NotchController.isOutputPickerOpen` → `expanded(outputRows:)`) and
shrinks back after a pick or when the panel closes. Tests: metrics, controller
state, and a render test that the list fits the grown budget and adds one row
per output. Snapshot below the card's controls verified headlessly.

# Song-change caption and swipe to skip (2026-09-29)

From the reference app's demo video. Caption: `AppModel` sets
`presenter.setCaption("Title · Artist")` on every new title, clears it after
`NotchController.captionDuration` (3 s); the island is `NotchMetrics.captioned`
(342 × notch+26) only while media leads at activity size. Swipe:
`SwipeToSkipTracker` (pure, tested: once per gesture at 50 pt, momentum
ignored, finger direction wins over the scrolling setting) fed by a local
scroll-wheel monitor in `NotchPresenter`; on commit an intent, a haptic, and a
0.7 s skip glyph in the leading ear.

Verified: tests + a headless snapshot of the captioned island. Not verified
live: the spring down/up on a real track change; the swipe on the trackpad.

# Battery colour and the favourite star (2026-09-29)

Power blip glyph: green (`.positive`) while charging or charged, red
(`.warning`) when low, white otherwise — `ActivityTint` on the record, never
applied under the render-test hook. Favourite: `MusicFavorites` (Ledge target)
drives Music via `NSAppleScript` (`favorited of current track`), off the main
actor; never queries until the star has been tapped once (`favorites.synced`
in UserDefaults), so the Automation prompt only ever appears in context.
`NSAppleEventsUsageDescription` added to Info.plist.in. Spotify and the rest:
star disabled.

Not verified live: the prompt and the toggle against Music (only a browser
was playing here); the green/red glyphs on a real plug/unplug.

# Disc artwork and output glyph (2026-09-29)

User: replace the visualizer with the output icon, and make the cover spin
like a DVD. `SpinningArtwork` (circle clip, 12 s per turn while playing,
angle frozen on pause, resumed from there; still under Reduce Motion) wraps
both the ear's and the card's artwork. The equalizer bars are gone
(`AudioVisualizerBars` deleted with its tests); the compact trailing ear and
the card's top-right show the current output's glyph, dim when paused.
Not verified live: the spin and its pause/resume.

# Controls like Apple Music (2026-09-29)

`MusicControlButton`: glyph on a rounded highlight under the pointer, filled
highlight with a dark glyph while on, dimmed/disabled when unsupported.
Row: shuffle · previous · play/pause (28pt heavy) · next · repeat (cycles via
the adapter's toggle; `repeat.1` when one). Star beside the title; the output
glyph top-right is the picker's button (filled while the list is open).
Verified headlessly (snapshot); hover highlights need the pointer.

# Pop on blips (2026-09-29)

`NotchAnimation.pop` for growth from hidden (tests pin overshoot 5–12 % and
that only that case gets it); ear content inserts with scale 0.6 + blurReplace
on the pop spring; `ValueBump` keyframes (1 → 1.2 → 1) on the compact value
and the HUD glyph per change. Not observable headlessly — judge on the
notch: plug the charger, tap volume repeatedly.

# Blip pulse (2026-09-29)

User: "not working on plug" — with music showing, the island was already at
the blip's size, so the pop spring never ran. `NotchController.blipPulse`
counts blips that land without a shape change (and blip-to-blip
replacements); the view keyframes the whole island 1 → 1.05 → 1 from its top
edge on each change. Tested; judge on the notch with music playing.

# More motion (2026-09-29)

Emerge-from-notch ear transitions, rolling digits, symbol replace + bounce,
cover flip on track change, card cascade on appear (`revealed` state; starts
revealed under Reduce Motion and the render-test hook so single-frame renders
are the resting frame), caption slide-up, 7 % pulse. Judge on the notch.

# Output list polish (2026-09-29)

Rows: hover highlight, press dip (`ListRowButtonStyle`, no shrink), the
highlight and tick glide to the picked row (`matchedGeometryEffect`, optimistic
`pendingOutput` until CoreAudio confirms), the list holds ~0.5 s then closes;
rows cascade in. The list sits outside the spaced stack so it costs nothing
while closed (the budget tests caught the 7 pt spacing slot). Judge on the notch.

## Output list, second pass (2026-09-29): Control Center idiom

User: "the list looks ugly". No slab: each glyph in a 22 pt circle, the
selected one filled white with a dark glyph, names 12.5 pt regular, a tick
on the right; rows 30 pt. The filled disc is what glides on a pick.

## Charging glyph (2026-09-29)

User: swap the plug-in icon. Charging now shows the menu bar's own charging
glyph (battery with a bolt, green), held on AC the plug, fully charged the
plain full battery (green), low the empty battery (red). Headless renders of
all four states checked; a test pins that every power glyph resolves in SF
Symbols. Judge live: plug in below 100% — green battery with a bolt on the
left, percentage on the right.

The same renders showed "100…" in the trailing ear; that was the 3x render
scale rounding the numeric-text label a third of a point short (2x displays
were fine). The label is now sized to its ideal width, so no scale can clip it.

## Control interactions, toned down (2026-09-29)

User: "animation interactions for control is too much, less it a little bit".
Press dip 0.88/0.65 -> 0.93/0.80 on a 0.2 s critically damped spring (every
`PressableButtonStyle` control: transport row, star, output glyph, title);
play <-> pause swaps on a plain 0.2 s crossfade instead of a blur. Hover
highlight and the one-time row cascade unchanged. Judge live: click play and
next a few times — the control should dip, not flinch.

## Volume/brightness blip, toned down (2026-09-29)

User: the volume and brightness control animations were too much. Per key
press the speaker/sun glyph no longer bounces (its waves/rays still light up
with the level); the percentage still rolls, with a 10% tick instead of 20%.
The blip's arrival (island pop, ear emerge) and the island pulse on a new
blip are unchanged. Judge live: hold volume up — one quiet motion per step.

## Hover intent (2026-09-29)

The cursor must rest on the island 0.2 s before the panel opens or the notch
peeks; leaving closes at once. `HoverIntentTracker` is pure and unit tested;
the presenter arms a one-shot timer for the exact dwell end so a still cursor
still opens on time. Mouse acceptance follows the raw pointer position, so a
click during the dwell still pins. Judge live: sweep the cursor up through the
notch to the menu bar — nothing should move; rest on it — the card opens after
a beat; click a blip straight away — it pins.

## Player quits (2026-09-29)

User asked what to show when the music app closes: nothing — back to idle.
Already the case for a hover-opened card; a PINNED card used to outlive the
player as an empty slab. `setMedia(nil)` now releases the pin when the card
departs (nil-to-nil leaves a blip's own pin alone). Judge live: play, click
the notch to pin, quit the player — the island collapses at once; with a
volume blip live it lands on the blip.

## Blip click (2026-09-29)

Clicking a volume/battery/device blip used to pin open the pre-card
title-and-bar layout at full card size. The expanded panel is now only ever the
now-playing card: `click()`/`tap()` need media, the legacy list is deleted.
Judge live: with nothing playing, press volume and click the blip — nothing
opens; with music playing, click the blip — the card pins as before.

## Calendar reminders (2026-09-29)

Meeting blip: calendar glyph + "5m"/"Now", "Title · 10:00" in the caption for
8 s, click joins the call or opens Calendar. Link detection and the reminder
policy are unit tested; EventKit is not. Judge live: allow Calendars at first
launch; create an event 6 min out with a Meet link in the location — at 5 min
the blip appears; click it — the browser opens the link; at the start, "Now".
With music playing the blip leads the ears and the cover returns after 8 s.
Decline the permission once to see the menu row "Calendar needs Calendars
access…".

## Next-event preview on hover (2026-09-29)

With nothing playing and no blip, rest the cursor on the notch: the island
grows to the captioned size with the calendar glyph, the countdown and
"Title · 14:00"; click joins. With music playing or a blip live the preview
yields. The reminder blip's caption now shows too (it was gated to media).
Headless render of the preview checked. Judge live with an event later today.

## "I can't see the preview" (2026-09-29)

Diagnosed from the persisted log: access granted (status 3), "0 event(s) in
the next day" — nothing to preview. The service now logs its access outcome
and each reload's event count at `.notice`, so this is answerable with
`/usr/bin/log show --predicate 'subsystem == "com.dedemahendra.ledge" AND
category == "calendar"'`. Note the full path: zsh's builtin `log` shadows it
and silently prints nothing.

## Reminders as items (2026-09-29)

User's screenshot: the calendar was full of timed Reminders, not events, so
"0 event(s)" was correct and useless. Timed, incomplete reminders now load
beside events (own permission prompt, checklist glyph, click opens Reminders).
Judge live: allow Reminders; hover with nothing playing — the next timed
reminder shows with its countdown; the log line now counts both kinds.

## Recurring reminders (2026-09-29)

Second log read: "1 event(s) and 0 timed reminder(s)" although the day is
daily reminders — EventKit's single-object model. Rules are now expanded into
the window. Judge live: the log line's reminder count is non-zero; hover with
nothing playing shows the next occurrence ("Wake Up!" 06:15 tomorrow, say).

## Crash on reminders fetch (2026-09-29 20:46)

`EXC_BREAKPOINT` on `com.apple.eventkit.reminders.search`: the fetch
completion, formed inside a `@MainActor` method, was inferred main-actor
isolated and Swift 6's runtime check trapped off-main. Now `@Sendable`. Any
EventKit/other-framework callback formed in an actor-isolated method needs
the same care. Judge: the app stays up after launch and the reload line logs.

## Calendar polish (2026-09-29)

Countdown: minutes under an hour, hours+minutes under three, hours alone
beyond ("9h"). Caption: "Tomorrow at 06:15" when the item is not today (relative
to the app's own clock, not the formatter's). A clickable island — the preview
or a link blip — dips on mouse-down like the panel's buttons and shows the link
pointer; nowhere else. Judge live: hover with nothing playing — pointer becomes
a hand, press — content dips, release — Reminders opens.

## Deep links and event spans (2026-09-29)

From the user's recording: the click opened Calendar at its last view, not the
event. Now `ical://ekevent/<id>` / `x-apple-reminderkit://REMCDReminder/<id>`,
falling back to the app if refused. Event captions show start–end. Judge live:
click the preview of an event — Calendar opens ON that event; of a reminder —
Reminders opens on it. Still unverified live: the link pointer and press dip.

## Unhover smoothness (2026-09-29)

User: "unhover is not smooth". On the first frame of a collapse to `.hidden`
the presenter ordered the window out and the root's opacity (placed after the
shape's animation modifier) snapped to 0 — the retract never played, for the
preview, the hover-opened card with nothing playing, and every blip expiry.
Now the window stays up `hideSettle` (0.5 s) while the shape retracts, with a
late 0.2 s fade; a returning hover cancels the order-out. Judge live: leave the
preview — it slides back into the notch; a volume blip melts away rather than
blinking off.

## Timer live activity (2026-09-29)

Menu → Timer → 5 minutes: the island shows a ring and "5:00" counting down;
click it — the pause glyph and a frozen clock; click again — it resumes; menu
→ Stop clears it. Stopwatch: its glyph and a rising clock. Let a 1-minute…
(use 5) run out: the alert sound, "Done" for 8 s, then idle. With music
playing the timer leads; hover still opens the card. Headless renders of the
four states checked.

## Timer "not working" (2026-09-29 22:55)

Driven from the shell — `open "ledge://timer/start?minutes=5"`, then
`/toggle` — the persisted log shows start → "in the island as 5:00" →
counting → paused at 4:16: engine, tick, display and click-to-pause all work.
The `ledge://` scheme is now registered (also handy for Shortcuts/Raycast) and
the timer logs its transitions at `.notice`; the menu logs each open. Next:
the user's menu path, read from the log.

## Clock app timers (2026-09-29)

Start a timer in Clock (or ask Siri): the island shows its ring and clock
within a second; pause it in Clock — pause glyph; let it ring — "Done" until
dismissed; stop it — the island clears. Start Clock's stopwatch: if the island
shows it counting, the layout guess held; if not, the log line "clock:
unparsed records" names the keys to read. Click either — the Clock opens on
that tab.

## Security review follow-up (2026-09-29)

Two findings on the `ledge://` scheme: the menu bar probe dumped the user's
menu bar contents into the shared system log on any app's say-so, and the
timer log printed the Clock timer's title. The probe is now debug-only and
writes to `~/Library/Logs/Ledge/menubar-probe.txt` (user-readable only); the
title is logged private; timer minutes are clamped to a day. The scheme itself
stays open on purpose — the worst it can do is start or stop this app's own
timer, browsers confirm custom schemes, and the Clock's timers are never
controlled from it.

## Own timer removed (2026-09-29)

User: "remove timer features that you create". Gone: `LiveTimer`, the Timer
submenu, `ledge://timer/*`. Kept: the Clock app mirror (ring, clock, pause,
Done, stopwatch), the debug-only `ledge://probe/menubar`. Judge live: the menu
is Quit (plus problem rows) again; a Clock timer still shows in the island.

## Focus blip (2026-09-29)

Turn a Focus on from Control Center: glyph + "On" + the name under the hole
for 3 s; off: outline moon + "Off". The log's "focus on/off" line confirms the
transition (name private). If nothing shows, the extra's identifier or text
differs from the guess — `ledge://probe/menubar` (debug) writes the tree to
~/Library/Logs/Ledge/menubar-probe.txt.

## Focus blip, second route (2026-09-30)

Menu bar route dead (no item, no notification). Calibrated with a watcher
while the user toggled: 1271 → 1902 → 1904 → 1267 → 1902 bytes. Now size-based:
moon + On/Off, no name. Judge live: toggle a Focus — "On" / "Off" blips; the
log line "focus on/off (assertions file N bytes)" confirms.

## Focus icon and colour (2026-09-30)

User wants the Focus's own icon and colour. Needs Full Disk Access: System
Settings › Privacy & Security › Full Disk Access › add dist/Ledge.app, then
relaunch. Judge live: toggle Do Not Disturb — indigo moon + "On" + "Do Not
Disturb" under the hole; a custom Focus — its symbol in its colour and its
name; switch Focuses — the new one blips on. Without the grant: the menu row
and the plain moon.

## Focus name in the ear (2026-09-30)

"On" → the Focus's name; the island widens to fit ("Reduce Interruptions"
needs ~110 pt ears). Judge live: Do Not Disturb — indigo moon + "Do Not
Disturb" in a wider island; Work — its symbol + "Work" at the usual width;
off — "Off". Render test covers the wide blip.

## Settings window (2026-09-30)

Menu → Settings…: sidebar tiles (grey General, blue Island, pink Media, red
Calendar, green Permissions, grey About), grouped forms. Captured every pane via
`ledge://probe/settings` (display cache): forms correct in dark mode; the
sidebar cannot be captured that way — judge live. Try: turn Battery off and
plug in — no blip; set hover to "Immediately" — the island opens on contact;
turn Volume and brightness off — the system's own overlay is back.

## Choosing calendars (2026-09-30)

Settings › Calendar lists the Mac's calendars by account with colour dots and
reminder lists below. Captured (display cache, tall window): a per-account
`Section` inside `ForEach` rendered merged/duplicated; one section per kind with
account label rows renders right. Judge live: switch a calendar off — its events
stop blipping and leave the hover preview within a second.

## Buds battery (2026-09-30)

Connect AirPods: their glyph left, left/right/case readings right with bud
and case glyphs, island widened; Beats/other buds: L/R/Case labels; a
one-battery headset: one figure. Renders of all four checked. Judge live with
AirPods (HID service, instant) and a non-Apple headset (profiler, ≤3 s).

## Playback timing (2026-09-30)

Card position drawn per frame from an anchor; play/pause/seek/skip optimistic
with a two-second override. Judge live: the bar moves continuously and the
times flip exactly on the second; press pause — the bar and the disc stop on
the click, not a beat later; drag the bar — it lands where released and stays
there while the player catches up; skip — the bar drops to 0 at once.

## Card modes (2026-09-30)

Two-finger swipe on the open music card → "Up next" list with dots; swipe
back → the card; at the last mode a swipe does nothing (never a skip). With
nothing playing, swipe on the preview → Up next. Leaving resets to now-playing.
Rendered the calendar mode headlessly: header, four rows, dots. Judge live for
the swipe feel and that a row click opens the item.

## Calendar mode as a month grid (2026-09-30)

Replaced the Up next list: month grid (today on a disc, dots on marked days)
plus today's items. Rendered headlessly and checked. Judge live: swipe to it —
this month with today marked; a day with an event has a dot; today's items on
the right open on click; at midnight and at month's end the grid follows.

## Calendar mode after the reference (2026-09-30)

Big date + tinted chips left, red-titled month grid right (weekends dimmed,
busy days red, today on a disc). Rendered headlessly and matched against the
user's screenshot. Judge live: chip colours match Calendar's; a chip click
opens the item.

## Mode swap animation (2026-09-30)

Swipe: the old panel slides out the way the finger went and softens, the new
one slides in from the other side on the expand spring; the calendar reveals
date → chips → grid rows with a 40 ms stagger. Dots removed. Judge live.

## Caption blip fits its line (2026-10-01)

User: "polish this blip" (song caption in a 342 pt island with the line at the
left). The captioned island now fits the line — floor 255 (the plain blip's
width), cap 430 (the card's) — for song captions, meeting captions and the
next-item preview alike. Rendered short/mid/long. Judge live on a song change.

## Calendar mode softened (2026-10-01)

User: "still looks too hard". Light 30 pt date, tracked small caps at a red
pulled toward white, regular-weight digits (weekend at 30%), today on a 92%
disc, chips rounder (7 pt) on a 16% tint with the label mixed toward white,
a touch more air. Rendered and checked.

## Lock screen (2026-10-01)

User's recording: after unlocking, the cover and glyph drew outside a
shrinking island, then the island vanished. Cause: the forced lock-screen card
(never visible on macOS 27) collapsing on unlock across a window-level change.
Now the island is hidden outright while locked, state untouched, and shown
again as it was. Judge live: lock with music playing, unlock — the compact
island is simply there, no animation, no gap.

## Live charging state (2026-10-01)

Plug in: the green blip for 3 s as before, then a white bolt battery with the
live percentage stays on the notch (priority 5, under everything); music takes
the island over it; hovering with nothing playing still shows the next-item
preview; full → plain full battery; unplug → gone. Judge live over a charge.

## iPhone Live Activity (2026-10-01)

With the iPhone paired and an activity running (a phone timer, a delivery,
a score), the menu bar shows a pill at the right. Grant Screen Recording when
asked (then relaunch): the island shows the phone glyph left and the pill's
own pixels right, updating as the phone's does. Click it — the system's
expanded view opens under the menu bar. End the activity on the phone — the
island clears within a second. With music playing the activity leads; hover
still opens the card. The capture is a 46×24 pt screenshot twice a second;
Activity Monitor should show nothing, and the menu bar must show only the
corner's privacy dot — not the purple recording capsule (the first build
streamed, and the capsule pushed the pill 85 pt left; seen live and fixed).
Checked live: the island showed the phone glyph and the pill's own pixels,
following the pill when it moved. Headless render checked with a captured
pill.

## Live score (2026-10-01)

With a match activity on the phone (pill blank on the Mac): the system card
flashes once under the menu bar as the activity arrives, then the island shows
the home crest with its score in the left ear and the away score with its
crest in the right, around the notch. The score and clock keep up by
themselves, a second at a time, with no further flash — watch a goal land.
Rest on the island: the crests fly down out of the ears into the card, which
then holds both crests, names and figures with the clock between them, and the
ears are empty — nothing is drawn twice. Watch that the middle shows the
period or nothing, never the away side's own figure. Click it: the system's own card appears under the pill
for eight seconds, then goes again. The menu bar pill shows its collapse
chevron while all this runs, which is the one visible sign. End the activity
on the phone — the island clears within a second and the card is closed and
put back. Headless renders of both states checked; the reader checked against
the real Accessibility tree of a football card and a golf card.

## The open card, narrowed (2026-10-01)

390 pt -> 356 pt at the user's call ("too wide"). Headless renders of all
three panels checked at the new width: the now-playing card keeps its air
around the artwork, title and control row; the calendar keeps its month grid
and chips; the scoreline keeps both sides and the clock. The panel's ideal
height still fits the 168 pt budget, which the render tests pin.

## The island pumping with two players open (2026-10-01)

From a recording: a music app playing and a browser on a video, the island
grew to the song caption, collapsed to nothing, and grew again, over and over
for the length of the clip. MediaRemote hands "now playing" back and forth
between the two a second at a time; every handover to the browser cleared the
card, and clearing forgets which title was announced, so the music app's next
report re-announced the song and the island pumped. A payload the island
cannot show now only takes the card away after 1.5 s, and any payload it can
show cancels that. To check: play something in a music app, then start a video
in a browser; the card should sit still, and should go once the music app
itself stops. The rejected source is logged at debug with its identifier
private.

## The card blinking near the menu bar (2026-10-03)

Reported as a glitch blip. The log showed the card being dismissed and opened
again every 1-3 seconds, each reopen showing it for a moment. The cause was
the attempt to hide the menu bar pill: `AXPosition` never moved it, but
writing it on every poll kept dismissing the card. The attempt and its setting
are gone. To check: with an activity running, `log show --predicate
'subsystem == "com.dedemahendra.ledge"' | grep 'card dismissed'` should be
quiet, and the island should sit still. The pill stays in the menu bar; that
is a macOS limitation, not a setting.

## Fitting the island to an F1 session (2026-10-03)

Asked to polish it, but the session had ended and its card only exists while
the activity runs, so there was nothing to read. What was visible from the
island beforehand: the trailing ear said "Leader: M. Verstappen," — the state
line cut at 22 characters, mid-sentence, comma and all. That cut is now made
at a word with no trailing punctuation and an ellipsis only where something
was dropped. Any card the island has no shape of its own for now writes its
parts to `~/Library/Logs/Ledge/card-shape.txt` the first time it is seen, so
the next session records itself and the island can be fitted to it properly:
positions, session, leader, whatever the card actually carries.

## The pill looking dead (2026-10-05)

Reported as a glitch on the menu bar pill. Two separate things. The pill is an
empty black capsule because macOS draws nothing in it for that activity's app:
a brightened capture shows an outline and nothing inside, the same capsule was
there before the island ever pressed it, and it stays empty with the app
stopped and no card open. Nothing the island can do about that.

The island's own fault was that pressing the pill did nothing: the system
opened its card and the island moved it off screen within the second. The card
is now left where the user put it for eight seconds. To check: with an
activity running, click the pill — the system's card should appear under it
and stay a few seconds, then go. Clicking the island should do the same.

## The charging battery, filled (2026-10-06)

The flat symbol tinted green read as a green outline rather than a battery
with charge in it (user, with the iOS 27 indicator as the reference). The cell
is now filled to the charge in the state's colour, the rim held back, and a
white bolt laid over it while charging. `battery.100percent` ignores a
variable value and always draws itself full, so the fill is clipped instead:
the cell runs from 0.156 to 0.733 of the symbol's width, measured off the
rendered symbol. Headless renders checked at 10, 37 and 90 per cent charging,
at 100 charged (full green, no bolt) and at 8 low (a red sliver). The figure
beside it stays white. The battery is drawn at 16 pt rather than the 13 pt the
ear's other glyphs use: it is a wide, low shape, and at 13 it sat under the
figure beside it instead of level with it (user's call).

## The pill on a screen without a notch (2026-10-21)

Checked live on the Mac mini's 1920 × 1080 display with the installed build. A
scripted volume change shows a black pill 120 × 32 pt with round ends, its
left and right edges at x = 900 and 1019 (centred on 960) and its top 4 pt
below the screen's edge, the speaker glyph left and the percentage right. Four
seconds later nothing is left at the top centre. `make test` passes apart from
the two brightness tests that need a built-in panel.

Checked by the user, since it means driving the pointer: the hover preview
from the top edge, the open card with no strip above its content, a volume
change with the card open (the strip grows to 32 pt, then goes), and the
now-playing pill taking over from a blip while music plays. All as designed.

## The island on the lock screen (2026-10-21)

Before the build, a throwaway probe (not in the repo) put a panel in a private
window-server space at absolute level 400: the user saw it on the Mac mini's lock
screen for as long as it was locked, and its own tracking area got the pointer
and a click there. `screencapture` cannot capture the lock screen, so every
check below is by eye.

The build (`lock-screen-island`, merged 2026-10-22) was installed and launched.
`make test` passed apart from the two brightness tests that need a built-in
panel. The live checks were handed to the user and not yet reported at merge,
so none of these is verified:

1. With music playing, locked: the island at the top centre of the lock screen.
2. Resting on it while locked opens the card, display-only. Hover reaches Ledge
   only if macOS still feeds it the pointer while locked; if not, the card
   cannot open there, which the design accepts.
3. Clicking the island or a card row while locked does nothing.
4. Unlocking with the card open keeps it open, controls back.
5. Nothing playing, locked, pointer at the top centre: the island appears over
   the lock screen, not under it (the window is put back in its space on every
   order-in).
6. Sleep and wake while locked: the island is still there.
7. Settings › Island › "Show on the lock screen" off: nothing while locked, the
   pop back on unlock.
8. Unlocked, the island over Spotlight, a full-screen video and the screen
   saver, and whether it gets in the way of anything.

Not checkable on the Mac mini: a MacBook's notch on the lock screen, and a
display change (lid closed or opened) while locked.

## GitHub on the island (2026-10-22)

Pending until the user reports them:

1. Settings › GitHub › Connect with `gh` logged in: "Connected as <login> (from gh)" within a few seconds, then "Last checked at".
2. A push to a PR of the user's: the amber ring and clock while checks run; a green or red blip when they finish; a click opens the PR or the failed check.
3. A review or comment from someone else (a bot counts): the blip, its caption, the link.
4. Hovering the running item opens the GitHub panel; a swipe on the empty peek does too; rows open on GitHub.
5. Locked while something lands: nothing on the lock screen; one blip after unlock.
6. Disconnect: the ring, blip and panel go, and no further requests.
7. A pasted token (with `gh` logged out): connects "with a token"; a revoked token shows "Sign in again" and the sidebar badge.
8. The panel's hero card: checks running with the segmented bar and a ticking clock; checks failed; a review request with the asker's picture. A debug build's `ledge://probe/github-panel` pins it open on a sample.
9. A blip from a person (a review, a comment) shows their picture with a badge; checks and runs show a colour disc.
10. Settings › GitHub: the account card with your picture and the line of counts; before connecting, the welcome card.

## One battery blip per plug-in (2026-10-22)

The user's screenshot at 76 % showed the plug-in blip as the flat symbol
tinted green end to end: power events carried no fill, so only the steady
charging state that follows got the filled cell. Their screen recording then
showed one plug-in as three moments: a plug glyph for 3 s (macOS reports the
charger as "on AC, not charging" first), the green battery with a second pulse
when charging started (the deriver re-fired on that flip), and the same battery
popping in again 3 s later when the blip handed over to the charging state (a
new ear slot). Now a power event carries its charge, the charger going in is
the green bolt battery whatever macOS reports first, the charging/held flip is
no event, and the blip and the charging state share one ear slot. Low, full
and unplugged blips draw the same filled cell. Headless renders checked at 76 %
charging (green to three quarters, white bolt) and 9 % low (a red sliver).
Judge live: plug in below 100 % — one blip, the filled battery from the first
frame, and nothing moves when it settles into the charging state; unplug — the
cell turns white in place with the island's pulse.

## Calls on the island (2026-10-22)

Confirmed by the user, live, with Meet in the Dia browser:

- The call shows as Dia (a browser resolves to itself), with the green clock.
- Muting from the card turns the island's glyph and the button red.

Closing the tab left the clock running, and the mic muted, in that first
build. A process's own "running input" flag never notifies; only the process
list and each mic's "running somewhere" flag do, and a browser's audio
process outlives its tab. Fixed by listening to the mics and reading again
while anything holds the mic. Relaunching afterwards undid the leftover mute
from the saved record, so the crash path works too. The card was then made
shorter, with the ears giving way to it.

Pending until the user reports them:

1. Closing the Meet tab ends the call: a red hang-up and the length for
   3 s, and the mic unmuted if Ledge muted it.
2. A Zoom or FaceTime call.
3. Meet in Safari (resolved through its responsible process) and in Chrome.
4. Muting from System Settings shows on the island.
5. AirPods connecting mid-call: the call and clock carry on, and they are
   muted too if the call was.
6. Locking during a call: the pill shows, and the card's buttons do nothing.
7. Switching Calls off mid-call: the pill goes, with no ended moment.
8. "Not a call" on Voice Memos, then bringing it back from Settings ›
   Island › Not calls.

## Calls that know the meeting (2026-10-22)

Headless renders checked:

- A matched Meet: the green tile, "Design review", "12m left", the camera
  glyph and "Next: 1:1 at 15:00".
- Over and muted: "Muted · +3m" in red.
- A 90-character title with an emoji: one truncated line, with the card's
  height unchanged.

CoreMediaIO's camera state read with no prompt (all cameras off at the time).

Pending until the user reports them:

1. A scheduled Meet in Dia: the green Meet tile on the island and the card,
   and the event's title.
2. The time left counts down, and goes red ("+3m") past the end.
3. "Next:" appears when another meeting starts within 10 minutes.
4. The camera glyph appears and goes with the camera.
5. A Zoom meeting in Zoom's app shows Zoom's icon and the title.
6. Joining 15 minutes early: "On a call" until 10 minutes before, then the
   title.

## The meeting's own mute (2026-10-23)

Found live with the debug probe (`ledge://probe/call-ax`, debug builds):

- Zoom's Meeting menu item `onMuteAudio:` ("Unmute audio" / "Mute audio").
- Meet's "Turn on microphone" / "Turn off microphone" button in Dia's Meet
  window.

Pending until the user reports them:

1. Zoom: muting from the card mutes in Zoom itself (its toolbar shows muted),
   and muting in Zoom turns the island red within a second.
2. Meet in Dia: Meet ignores presses through Accessibility (logged
   2026-10-23: press result 0, title unchanged after 1.5 s), so a tap mutes
   the Mac's mic. Muting in Meet itself turns the island red and the card
   reads "Muted in Meet".
3. Meet with another tab in front: the card falls back to the system-wide
   mute.
4. FaceTime, WhatsApp and other apps: unchanged, system-wide mute.
5. Mute from Zoom's own toolbar while Zoom is in the background: the island
   goes red within about a second.
6. Mute in Meet, then bring another tab to the front: note what the island
   shows and what a tap does (review I6; it depends on Chromium).
7. The iPhone Live Activity card still opens and parks (the 0.25 s
   Accessibility limit is now scoped to the call controls only).
8. Meet in Safari: expected to fall back to the system mute; Safari's CPU
   stays calm during the call.

## Coding agents on the island (2026-10-23)

Headless renders checked:

- The "Allow?" blip, the waiting item with a count of 2, the working item at
  4:12 with a count of 3, "Done", "Failed", and the Agents card with one row
  in each state.

The real `~/.claude/settings.json` (50,073 bytes) parsed and was written back
byte for byte. Install then remove gave the same bytes, and installing twice
changed nothing. After the switch went on, the file held Ledge's 10 hooks and
everything else matched `settings.json.ledge-backup`.

Confirmed live on 2026-10-23 with the probe (`ledge://probe/agents`, sent to
the dev build with `open -a dist/Ledge.app …`, since the installed copy in
/Applications answers `ledge://` otherwise):

- "Allow?" in amber with "alpha · Bash: make test".
- "Done" in green with "alpha · 12s".
- "Failed" in red with "beta · Rate limited".
- The working item stayed under music.

Confirmed by the user with a real VS Code session: the waiting item showed the
asterisk and "ledge" in amber; the Agents card listed the sessions. Sessions
already running picked up the hooks without a restart.

Withdrawn from that check: "the blip skipped while the window was in front" and
"a click brought that VS Code window forward". The host lookup returned nothing
then, so neither could have worked; VS Code was most likely already in front.
Both are pending again below.

Pending until the user reports them:

1. A Ghostty session: the "Allow?" blip on a Bash prompt, back to working on
   Allow.
2. Esc mid-turn and at a prompt: idle, no blip.
3. A finished turn: "Done" and its length when the window isn't in front.
4. A click raises the right Ghostty window.
5. `/exit` or closing the window takes the session off.
6. AskUserQuestion's "Question" and plan mode's "Plan" blips when the window
   isn't in front.
7. Switching Agents off leaves `~/.claude/settings.json` as before.
8. The blip skips while the session's VS Code window is in front (the host
   lookup was fixed after the first check).
9. A click brings that VS Code window forward (the host lookup was fixed after
   the first check).

## Two at once: the tab (2026-10-23)

Headless renders checked: on a notch (179 × 32), the timer ring and "4:12" in
the island and the call's app icon with a green dot in a notch-height tab
beside it, its fillets meeting the island's at the top edge; on a pill, the
music disc in the pill and the orange asterisk with "2" in a circle beside it;
a tab half-way through its bud; the Agents card opened from the tab with
nothing above it.

Confirmed live on 2026-10-23 on the external monitor (the pill), with
`ledge://probe/tab` sent to the dev build (`open -a dist/Ledge.app
"ledge://probe/tab"`): the timer ring and "4:12" in the pill, the turning
orange asterisk with "2" in the circle beside it.

Pending until the user reports them, on the MacBook's own screen with the lid
open:

1. The tab sits on the bezel line with the island and its fillets meet the top
   edge cleanly.
2. Status items around the island and tab stay clickable, and the 6 pt gap
   passes clicks through.
3. Hovering the tab opens its item's card (a call, the Agents card); a timer
   tab opens nothing.
4. Clicking the tab does its item's action.
5. A timer ending during a call merges the tab and the call takes the island.
6. A new item in the tab swaps its glyph with a blur, and a landing tab pulses
   once while an island blip leaves the tab still.
7. With Reduce Motion, the tab fades in and out in place.
8. Clicking the island still pins the music card and opens a blip's link.

## The round tab (2026-10-23)

The tab is now a round bubble, as tall as the notch, 8 pt right of the
island and floats 3 pt inside the island's height. The ring tried around
its edge was removed at the user's request.

With an agent in it, the asterisk turns while it works and goes yellow, with
one pulse, when it waits for you. Pending: watch it go from working to
waiting, and check the pulse plays once.

## Long commands (2026-10-23)

1. Switch on Settings › Island › Long commands: the marked block appears at
   the end of `~/.zshrc`, and `~/.zshrc.ledge-backup` holds the file as it was.
2. In a new terminal window, run `sleep 12` and switch to another app: a green
   check with "0:12", and "sleep 12 · 12s" under the hole for 5 s. Clicking it
   brings the terminal back.
3. Run `sleep 12; false`: a red cross, "sleep failed · 12s".
4. Ctrl-C a `sleep 30`: nothing.
5. Run `sleep 12` and stay in the terminal: nothing.
6. Run `vim` or `ssh` for longer than 10 s: nothing.
7. Switch the setting off: the block is gone, the rest of `~/.zshrc` as it was.

## Calendar card: two days, after the reference app (2026-10-26)

User: "update calendar ui to be like this", with the reference app's card
(MONDAY 26, "No events today / Your day is clear", WEDNESDAY, 28 OCT with a
holiday chip). Rendered headlessly on a notch and a pill: a clear day with a
holiday two days on matches the screenshot; a busy day shows three rows under
the date and TOMORROW's three rows and "2 more events"; a clear week falls
back to the month grid. Judge live:

1. The holiday on Wednesday shows as a magenta chip with a star under
   "WEDNESDAY, 28 OCT", and Tuesday, being clear, is skipped.
2. A birthday shows a gift; another all-day event the calendar glyph.
3. A chip or row click opens the item in Calendar or Reminders.
4. After the last of today's events, the left reads "No more events today".
5. Past midnight the columns move on a day within a minute.
6. All-day events never blip.

User, on the live card and the hover preview side by side: "its redundant
information". The preview is retired; with nothing playing, hover opens the
calendar card. Judge live:

7. Nothing playing: resting the cursor on the island opens the calendar card,
   on the notch and on the pill.
8. A battery or volume blip still keeps the island at its size on hover; the
   charging state alone gives way to the card.
9. With music playing, hover still opens the music card, and a swipe reaches
   the calendar.

## Claude's mark for the agents' glyph (2026-10-26)

User: "can you swap using claude real logo when it running?" The asterisk
that stood for Claude is now Claude's own mark, its path taken from the
Claude app's bundled asset (`ClaudeMark`), in the island's ear, the tab, the
Agents card's hero and its working rows, colours as before. Then: "dont
rotate the claude logo", so it holds still; the clock says it works.
Rendered headlessly on a pill: the mark reads at 13 pt beside "1:05".
Judge live: the mark sits still and level with the clock while a session
works; a waiting session's tab shows it in amber.

# Browser video (2026-11-18)

Browsers are on `MediaSourcePolicy`'s list behind `BrowserVideoGate`: the
source (`MediaPayload.sourceIdentifier`, the parent app over Safari's WebKit
helper) is a browser, it plays, its duration is finite and above zero, and no
call is on the island. A shown video keeps its card 120 s once paused.
`AppModel` re-decides from the last payload when a call starts or ends and
when the hold runs out. Unit-tested: the gate, the source, the allow-list,
and the settings arriving on. Live checks:

- A YouTube video in Safari, then in Chrome, brings the card up with its
  title and channel; play/pause and the scrubber work.
- Pause it: the card stays; after two minutes it leaves. Play brings it back.
- A live stream does not appear.
- A tab paused before Ledge launched does not appear.
- Join a Meet call with a video playing in another tab: the call takes the
  island and the video card goes; hang up and it returns if still playing.
- Clicking the artwork brings the browser forward (Safari too).
- Settings › Media: the Video from section lists the six browsers, Safari
  "Playing now." while it plays; Chrome switched off stays off after a
  relaunch.
- Dia: a normal YouTube video in Dia shows the card. A YouTube live stream in
  Dia (or any browser) does not.


# Agents card fits its content (2026-11-18)

The open island's height for the Agents card is `NotchMetrics.agentCard(contentHeight:)`, fed by
`AgentPanelData.contentHeight` (the view's own measurements, pinned to the rendered view by
`agentsCardContentHeightMatchesTheRenderedCard`), and never taller than the standard card. Live checks:
one session working: hover the island, the card is only as tall as its hero, with no black below it;
a second and third session make it grow, springing the way the output list does; a hero with three
rows and "n more" is no taller than the music card; hovering from the music card to the agents card
and back animates the height both ways.


# Audio visualizer (2026-12-16)

Settings › Media › Audio visualizer, off until switched on. Switching it on
while music plays starts a Core Audio tap of the system's output, which is when
macOS asks to let Ledge hear system audio. The tap runs only while the switch
is on, a source plays, the island shows it, the screen is unlocked and no call
holds the island; it stays up two seconds after that stops holding. Unit-tested:
the analyser, the smoother, the run gate, the silence check, the bar
resampling and mirroring, the ear's bars-or-glyph rule, the status line, and
that the card draws nothing extra. Live checks, which nothing here can run:

1. First switch-on shows the system prompt. After allowing, the right ear's bars
   move with Apple Music, with Spotify, and with a YouTube video in Safari: five
   thin bars, tallest in the middle and shortest at the edges, the lowest
   frequencies in the centre. The open card shows no bars (user, 2026-12-16: the
   field behind the controls was in the way).
2. Does macOS show a recording indicator (the orange or purple dot) while the tap
   runs? Not known until tried. If it does, say so in the Settings footer and in
   the README's permission paragraph.
3. Pause: the bars fall and the dim output glyph returns. Resume: the bars come
   back. A track change does not blink or restart them.
4. Switching the setting off stops everything at once: no bars, and the Ledge
   process idle in Activity Monitor. Quitting music or closing the card does the
   same within about two seconds. A call, or the lock screen, stops it too.
5. Decline the prompt (or remove the grant in System Settings › Privacy &
   Security › Screen & System Audio Recording): after about three seconds the
   ear's bars settle into a slow low breathing, the card shows no field, and the
   Settings line says it is hearing silence and where to allow it.
6. Connect AirPods (or change the output) mid-song: the bars keep moving after
   a moment, with no relaunch.
7. Reduce Motion on: the bars still change height, about five times a second,
   with nothing springing; the breathing holds still.
8. The card is exactly as before with the visualizer on, the output picker still
   opens below the controls, and hovering from the card to the calendar and back
   shows no stray bars.

## How a running agent shows (2026-12-16)

1. Settings › Agents › Working looks like › Spinner, then start a Claude Code
   session working: the island's ear shows an orange ring turning (and the
   session count inside it when more than one), in place of Claude's mark. The
   round tab shows the same ring.
2. Switch back to Logo: the mark returns. A session waiting for you, or one that
   just finished, shows the mark either way.
3. The preview strip at the top of the pane follows the pick at once.
4. Reduce Motion on: the ring holds still.

# Eleven additions (2027-01-02)

Unit-tested: each rule below. Tried for real while building: the zsh block and
the helper in a throwaway home (a command appears at ten seconds, its line
closes as it ends, nothing is left running), a download in a throwaway Chromium,
the GitHub query read-only, allowing and denying a real Claude ask. Live checks
still owed:

1. **Allow or deny.** A Claude session asks to run a command: the card shows the
   whole command with Deny and Allow. Each closes Claude's dialog. A click in
   the first half second does nothing. An ask for a file change has no buttons.
2. **Re-run and merge.** Settings › GitHub, switch it on. A PR with a failed
   Actions check has Re-run; "Re-running", then the card turns to running. With
   nothing running or failed, a green mergeable PR shows Ready to merge: Merge,
   then "Merge now?" for four seconds, then merged. A login that can't write
   says "GitHub said no". Neither button has been pressed for real yet.
3. **Shortcuts.** Settings › General › Shortcuts: click None, press keys. They
   work in every app; Delete clears, Escape leaves. The card's closes it again.
4. **Codex.** Settings › Agents › Show Codex sessions, then `/hooks` in Codex to
   trust them. A prompt shows the session with a plain mark; Esc ends it. Not
   tried with a real Codex session.
5. **Running commands.** Settings › Island › Long commands off and on (it brings
   an older block up to date), open a new terminal, run `sleep 30` and switch
   app: terminal glyph and clock, then the usual check.
6. **Progress.** Switch it on, then `ledge progress 40 "Deploy"` and
   `ledge progress done "Deploy"`. `~/.local/bin` must be on the PATH.
7. **Lyrics.** Settings › Media › Lyrics on, play a well-known song: lines change
   in time, one width throughout; the song's title takes the line first. Seek,
   pause (the line goes), skip.
8. **Players.** A film in IINA or QuickTime Player shows like music; paused, it
   leaves after two minutes. VLC and Infuse are not installed here, so their
   bundle ids are from their makers, untried.
9. **Downloads.** A large file in Safari and in Chrome: ring, percentage, then
   "Done" and the name; a click opens it. Cancelled, it goes with no word.
10. **Low peripheral.** Needs a mouse, keyboard or headset under 20 %. None was
    connected here.
11. **The creature.** With it in the ear: a `sleep 11 && true` passing makes it
    hop, `sleep 11; false` frightens it, a Focus puts it to sleep.

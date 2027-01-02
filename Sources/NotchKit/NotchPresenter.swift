import AppKit
import SwiftUI
import OSLog

/// Owns the window and keeps it in step with the display and the controller.
@MainActor
public final class NotchPresenter {
    private static let log = Logger(subsystem: "com.dedemahendra.ledge", category: "notch")

    public let controller: NotchController
    private var window: NotchWindow?
    private var observers: [NSObjectProtocol] = []
    private var trackingMonitor: Any?
    private var clickOutsideMonitor: Any?
    private var escapeMonitor: Any?
    private var scrollMonitor: Any?
    private var swipe = SwipeToSkipTracker()
    /// How long the cursor must rest on the island before it counts as
    /// hovering — see `HoverIntentTracker`. A pass-through to the menu bar
    /// crosses the notch in well under 100 ms; 0.2 s filters it while a
    /// deliberate stop still feels immediate.
    public static let hoverDwell: TimeInterval = 0.2
    private var hover = HoverIntentTracker(dwell: NotchPresenter.hoverDwell)
    /// The part last reported to the controller while hovered.
    private var reportedPart: NotchController.HoverPart?
    /// Where the tab stood when its card opened, while the pointer stays on
    /// that card or here (2026-10-23); see `hoverReading`.
    private(set) var tabFootprint: Path?

    /// Settings (2026-09-30): a new dwell starts a fresh tracker; a hover
    /// in progress simply begins again.
    public func setHoverDwell(_ seconds: TimeInterval) {
        guard seconds != hover.dwell else { return }
        hover = HoverIntentTracker(dwell: seconds)
    }
    private var dwellTimer: Timer?
    /// Pending order-out after a collapse to `.hidden` — see
    /// `syncWindowToVisibility`.
    private var hideTask: Task<Void, Never>?
    private var skipHintTask: Task<Void, Never>?
    /// Registered on `NSWorkspace.shared.notificationCenter`, NOT
    /// `NotificationCenter.default` like `observers` — a token from one
    /// center cannot be removed via the other, so this is tracked and torn
    /// down separately.
    private var reduceMotionObserver: NSObjectProtocol?
    private var lockObserver: LockScreenObserver?

    /// The private space the window lives in (2026-10-21), or `nil` on a
    /// macOS without the calls; see `SkyLightSpace`.
    private let space: SkyLightSpace?
    /// Settings › Island › "Show on the lock screen".
    private var lockScreenEnabled = true

    /// The island stays on the lock screen, look only (2026-10-21): there
    /// is a space to draw it over the lock screen and the switch is on.
    /// Otherwise it hides while locked, as it has since 2026-10-01.
    public var showsOnLockScreen: Bool { space != nil && lockScreenEnabled }

    public init(space: SkyLightSpace? = SkyLightSpace.system()) {
        self.space = space
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let placement = NSScreen.islandHost?.placement
        controller = NotchController(
            metrics: NotchMetrics(notchRect: placement?.notchRect ?? .zero, isVirtual: placement?.isVirtual ?? false),
            reduceMotion: reduceMotion
        )
    }

    public func start() {
        rebuildForCurrentScreen()

        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.rebuildForCurrentScreen() }
            }
        )

        // Reduce Motion, spec §5: read once at init is not enough for an
        // always-running agent — a user who flips it while Ledge is already
        // running must get the crossfade without quitting and relaunching.
        reduceMotionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.controller.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            }
        }

        // Swipe to skip (2026-09-29): a two-finger horizontal swipe over the
        // island skips a track. A LOCAL monitor is enough — scroll events
        // go to the window under the cursor, and ours takes mouse events
        // exactly while the cursor is on the island (`setAcceptsMouse`).
        // Only the scalar facts cross onto the actor; `NSEvent` is not
        // `Sendable`.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let deltaX = event.scrollingDeltaX
            let inverted = event.isDirectionInvertedFromDevice
            let phase: SwipeToSkipTracker.Phase
            if event.momentumPhase != [] {
                phase = .momentum
            } else {
                switch event.phase {
                case .began:            phase = .began
                case .changed:          phase = .changed
                case .ended, .cancelled: phase = .ended
                default:                phase = .none
                }
            }
            MainActor.assumeIsolated {
                self?.handleSwipe(deltaX: deltaX, phase: phase, invertedFromDevice: inverted)
            }
            return event
        }

        // Lock screen, spec §7 and 2026-10-21: from its space the island
        // stays on the lock screen, look only; without one, or with the
        // switch off, it hides while locked.
        let lock = LockScreenObserver { [weak self] locked in
            self?.setLocked(locked)
        }
        lock.start()
        lockObserver = lock

        // Mouse tracking: the window is click-through, so hover is observed globally
        // and filtered against the island rect. Mouse-moved monitors need no permission.
        trackingMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateHover() }
        }

        // Click-outside dismissal, spec §5. Global monitors only see events
        // NOT delivered to one of this app's own windows (Apple's own
        // documentation: "your handler will not be called for events that
        // are sent to your own application's windows") — a tap ON the
        // island is instead consumed by `NotchRootView`'s `.onTapGesture`
        // via the normal responder chain, and a click inside our 640x320
        // canvas but outside the island's claimed `interactivePath` falls
        // through to whatever is beneath us, which IS "another
        // application" from the system's perspective. So "global monitor
        // fired" and "click landed outside the island" are the same
        // condition here; no extra geometry check is needed. Mouse
        // monitors need no permission, same as the one above.
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismissIfExpanded() }
        }

        // Escape dismissal, spec §5, as a LOCAL monitor per the fix-wave
        // review. NOTE (flagged, not silently worked around): `NotchWindow`
        // hardwires `canBecomeKey` to false, so this window can never
        // become key. A local monitor observes events already routed into
        // THIS app's dispatch, which for keyDown structurally requires a
        // key window — so this is unlikely to fire while some other app
        // has focus, the realistic case for a background accessory app. A
        // GLOBAL keyDown monitor would fire reliably instead, but per
        // Apple's documentation key-event global monitoring additionally
        // requires Accessibility/Input Monitoring trust, a permission
        // nothing else in this app needs — a real product tradeoff, not
        // an implementation detail, so it is left for a human to decide
        // rather than granted unasked. Implemented as specified; see the
        // fix-wave report.
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }   // Escape
            // `NSEvent` is not `Sendable` in this SDK, so it must not cross
            // back out of `assumeIsolated`'s return — only the `Bool`
            // verdict does, and `event` itself (already a plain parameter
            // of this closure, never having crossed an isolation boundary)
            // is handled below instead.
            let consumed: Bool = MainActor.assumeIsolated {
                guard let self, self.controller.state == .expanded else { return false }
                self.dismissIfExpanded()
                return true
            }
            return consumed ? nil : event   // nil consumes the keypress
        }
    }

    public func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        if let reduceMotionObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(reduceMotionObserver)
        }
        reduceMotionObserver = nil
        if let trackingMonitor { NSEvent.removeMonitor(trackingMonitor) }
        trackingMonitor = nil
        dwellTimer?.invalidate()
        dwellTimer = nil
        hideTask?.cancel()
        hideTask = nil
        if let clickOutsideMonitor { NSEvent.removeMonitor(clickOutsideMonitor) }
        clickOutsideMonitor = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        skipHintTask?.cancel()
        skipHintTask = nil
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        escapeMonitor = nil
        lockObserver?.stop()
        lockObserver = nil
        window?.orderOut(nil)
        window = nil
    }

    /// Screen locked/unlocked (`LockScreenObserver`). With a space and the
    /// switch on (2026-10-21) the island stays where it is and turns look
    /// only (`NotchController.isLocked`): no tuck on the way in and no pop
    /// on the way out, since it never left. Otherwise, as from 2026-10-01:
    /// macOS 27 composites the lock screen over every window level, so the
    /// island is hidden while locked, its state untouched, and shown again
    /// exactly as it was.
    public private(set) var isLocked = false

    public func setLocked(_ locked: Bool) {
        isLocked = locked
        controller.setLocked(locked)
        if showsOnLockScreen {
            controller.setTucked(false)
            syncWindowToVisibility()
            return
        }
        if locked {
            // Tuck into the notch; the window goes after the retract
            // settles. Rarely seen under the lock screen's fade, but free.
            controller.setTucked(true)
            syncWindowToVisibility()
            return
        }
        if window == nil { rebuildForCurrentScreen() }
        // Unlock (user's call, 2026-10-01): come in tucked — the bare
        // notch, invisible — then grow out on the next turn, so the island
        // arrives with its pop instead of simply being there.
        controller.setTucked(true)
        syncWindowToVisibility()
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isLocked else { return }
            self.controller.setTucked(false)
            self.syncWindowToVisibility()
        }
    }

    /// Settings › Island › "Show on the lock screen" (2026-10-21). Flipped
    /// while locked, the island goes or comes back at once.
    public func setShowsOnLockScreen(_ shows: Bool) {
        guard shows != lockScreenEnabled else { return }
        lockScreenEnabled = shows
        guard isLocked else { return }
        controller.setTucked(!showsOnLockScreen)
        syncWindowToVisibility()
    }

    /// Opens or collapses the panel on demand (e.g. the menu bar's "Toggle
    /// Panel" item), independent of hover.
    ///
    /// `NotchController.click()`/`dismiss()` only ever touch the model. Without
    /// a resync here, a toggle fired with the cursor away from the notch (the
    /// realistic case — the status item lives at the other end of the menu
    /// bar) would flip `controller.state` to `.expanded` while the window
    /// stayed `orderOut`, so nothing would appear on screen. See
    /// `syncWindowToVisibility()`.
    public func toggle() {
        if controller.state == .expanded {
            controller.dismiss()
        } else {
            controller.click()
        }
        syncWindowToVisibility()
    }

    /// The shortcut's toggle (2027-01-02): any card, not only now-playing.
    public func toggleCard() {
        controller.toggleCard()
        syncWindowToVisibility()
    }

    /// The shared action behind click-outside and Escape dismissal. Routes
    /// through the presenter rather than `controller.dismiss()` alone, so
    /// the window resyncs — see `toggle()`.
    private func dismissIfExpanded() {
        guard controller.state == .expanded else { return }
        controller.dismiss()
        syncWindowToVisibility()
    }

    /// Latest visible activities, rendered by `NotchRootView`.
    public func setActivities(_ activities: [NotchController.ActivityDisplay], overflow: Int,
                              tab: NotchController.ActivityDisplay? = nil) {
        controller.setActivities(activities, overflow: overflow, tab: tab)
        // Was its own copy of `syncWindowToVisibility()`'s body; consolidated
        // so an activity expiring goes through the same hover re-evaluation
        // every other mutation does — see item 8 in the fix-wave report.
        syncWindowToVisibility()
    }

    /// Re-evaluates hover against the CURRENT geometry and resyncs the window
    /// accordingly. `AppModel.prune()` calls this on every 250ms tick,
    /// unconditionally — fix-wave item 3.
    ///
    /// Without this, `isHovered` only updates on `.mouseMoved`
    /// (`updateHover()`) or a geometry change (`syncWindowToVisibility()`'s
    /// other callers, per that method's own doc comment). A genuinely missed
    /// `.mouseMoved` event — the cursor warped programmatically, Mission
    /// Control, secure input, waking from sleep with the pointer somewhere
    /// new — could then leave `isHovered` latched `true` forever, and
    /// because `ActivityQueue.prune(hovered:)` honours it, every activity
    /// would stop expiring indefinitely. Self-locking: the mutation that
    /// would clear it is the very expiry it is suppressing.
    ///
    /// Just forwards to `syncWindowToVisibility()`, the existing single
    /// choke point for this. Safe to call every tick without recursion risk:
    /// `reevaluateHover()` itself never calls back into
    /// `syncWindowToVisibility()` (see that method's doc comment), and each
    /// step here is cheap when nothing has actually changed — a
    /// `Path.contains` check, then re-asserting the window's current
    /// order/interactive region.
    public func reevaluateHoverForExpiry() {
        syncWindowToVisibility()
    }

    /// Review Focus 2 and 3, revised 2026-10-21: the real notch when there
    /// is one, a virtual notch on the main display when there is not (a Mac
    /// mini, a MacBook with its lid closed), no island only with no screens.
    /// A hot-plug that moves the island between the two lands here too.
    private func rebuildForCurrentScreen() {
        guard let (screen, placement) = NSScreen.islandHost else {
            Self.log.info("no display; island hidden")
            // Sleep/display-hot-plug case: if the host display
            // disappears while the panel is open (or an activity is live)
            // and later returns, a new window must not resurrect stale
            // state with no user action. `setHovered(false)` first, THEN
            // `dismiss()`: `dismiss()` re-derives via `recomputeState()`,
            // which reads `isHovered` — clearing hover first means that
            // re-derive never briefly lands on a stale `.peek`.
            // `dismiss()` is a no-op unless `state == .expanded`, so this is
            // safe to call unconditionally. A live activity legitimately
            // reappearing once the window comes back (still within its TTL)
            // is correct, not stale, and recomputeState still allows that.
            hover.reset()
            reportedPart = nil
            tabFootprint = nil
            dwellTimer?.invalidate()
            dwellTimer = nil
            controller.setHovered(false)
            controller.dismiss()
            // Zeroed, not left stale: makes `NotchController.click()`'s
            // no-island guard correctly reject a "Toggle Panel" press that
            // lands during this exact gap too, not only with no screen at
            // all (a Mac without a notch has a virtual one, 2026-10-21).
            controller.metrics = NotchMetrics(notchRect: .zero)
            window?.orderOut(nil)
            window = nil
            return
        }

        controller.metrics = NotchMetrics(notchRect: placement.notchRect, isVirtual: placement.isVirtual)

        if let window {
            window.reposition(for: screen)
        } else {
            let created = NotchWindow(
                screen: screen,
                content: AnyView(NotchRootView(
                    controller: controller,
                    onTap: { [weak self] in self?.tapOnIsland() },
                    onTabTap: { [weak self] in self?.tapOnTab() }
                ))
            )
            window = created
            space?.adopt(created)
        }
        syncWindowToVisibility()
    }

    /// Keeps the claimed region in step with what is actually drawn, and keeps
    /// the window ordered in only while the island has something to show.
    /// Spec §5: "Ordered out entirely when state is `.hidden`, so idle
    /// compositing cost is zero" — enforced here as the single choke point so
    /// every caller (rebuild, hover, `toggle()`) gets it for free.
    ///
    /// Also the single choke point for re-evaluating hover against the
    /// CURRENT geometry, not just on the next mouse-moved event: if the
    /// island shrinks under a stationary cursor (`toggle()` closing the
    /// panel, or an activity expiring via `setActivities`), `isHovered`
    /// would otherwise stay latched true — and `AppModel.prune()` reads
    /// that flag to suppress ALL expiry, so a stale `true` hangs activities
    /// indefinitely on an idle machine until the mouse next moves. Calls
    /// `reevaluateHover()`, never `updateHover()`, specifically to avoid
    /// recursing back into this method.
    private func syncWindowToVisibility() {
        reevaluateHover()
        refreshInteractiveRegion()
        guard let window else { return }
        // The canvas takes mouse events only while the cursor is on the
        // island — see `NotchWindow.setAcceptsMouse` for the bug this
        // closes. Re-derived here, on the same choke point as everything
        // else, so every path that can change hover or visibility (mouse
        // moved, the 250ms tick, an activity arriving/expiring, a toggle,
        // a screen change) keeps the flag honest. The RAW pointer fact,
        // not the dwell-promoted `controller.isHovered`: a click on a
        // visible island during the dwell must still land on it.
        window.setAcceptsMouse(acceptsMouse)
        // Locked, the island shows only from its space (2026-10-21); with
        // no space or the switch off, nothing shows while locked (2026-10-01:
        // macOS 27 covers every window level), and the window goes after the
        // tuck's retract settles.
        let shouldShow = Self.shouldShowWindow(visible: controller.isVisible, locked: isLocked,
                                               showsOnLockScreen: showsOnLockScreen)
        if shouldShow {
            hideTask?.cancel()
            hideTask = nil
            let wasOut = !window.isVisible
            window.orderFrontRegardless()
            // Back in after being out: into the space again, which an
            // order-out may have taken it from (2026-10-21).
            if wasOut { space?.adopt(window) }
        } else if hideTask == nil {
            // Keep the window up while the island retracts into the notch
            // (`NotchAnimation.hideSettle`); ordering it out here, on the
            // first frame of the collapse, cut every unhover and blip expiry
            // to a hard cut. Mouse acceptance is already off (above), so
            // clicks fall through meanwhile; a hover returning cancels this.
            hideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(NotchAnimation.hideSettle))
                guard !Task.isCancelled, let self,
                      !NotchPresenter.shouldShowWindow(visible: self.controller.isVisible, locked: self.isLocked,
                                                       showsOnLockScreen: self.showsOnLockScreen)
                else { return }
                self.window?.orderOut(nil)
                self.hideTask = nil
            }
        }
    }

    /// Pure, so it can be pinned by `NotchPresenterTests` without a window:
    /// mouse events are wanted only when there is an island to click AND the
    /// cursor is on it. Everything else must fall through.
    nonisolated static func shouldAcceptMouse(visible: Bool, hovered: Bool) -> Bool {
        visible && hovered
    }

    /// Whether the window takes mouse events right now (see
    /// `syncWindowToVisibility`).
    var acceptsMouse: Bool {
        Self.shouldAcceptMouse(visible: controller.isVisible, hovered: hover.isPointerInside)
    }

    /// Pure, pinned by `NotchPresenterTests`: the window is ordered in while
    /// the island has something to show, and while locked only when it may
    /// show on the lock screen (2026-10-21).
    nonisolated static func shouldShowWindow(visible: Bool, locked: Bool, showsOnLockScreen: Bool) -> Bool {
        visible && (!locked || showsOnLockScreen)
    }

    /// The card's calendar mode; can change the card's shape.
    public func setCalendarMode(_ data: CalendarModeData?) {
        guard data != controller.calendarMode else { return }
        controller.setCalendarMode(data)
        syncWindowToVisibility()
    }

    /// The GitHub panel (2026-10-22); can open or close the card.
    public func setGitHubPanel(_ data: GitHubPanelData?) {
        guard data != controller.githubPanel else { return }
        controller.setGitHubPanel(data)
        syncWindowToVisibility()
    }

    /// The Agents card (2026-10-23); can open or close the card.
    public func setAgentPanel(_ data: AgentPanelData?) {
        guard data != controller.agentPanel else { return }
        controller.setAgentPanel(data)
        syncWindowToVisibility()
    }

    /// The call card (2026-10-22); can open or close the card.
    public func setCallPanel(_ data: CallPanelData?) {
        guard data != controller.callPanel else { return }
        controller.setCallPanel(data)
        syncWindowToVisibility()
    }

    #if DEBUG
    /// Debug probes only (2026-10-22): see `NotchController.debugOpen(_:)`.
    public func debugOpen(_ panel: NotchController.Panel) {
        controller.debugOpen(panel)
        syncWindowToVisibility()
    }
    #endif

    /// A song-change caption (`NotchController.caption`) grows the island,
    /// so it goes through the presenter for the window resync.
    public func setCaption(_ caption: String?) {
        controller.setCaption(caption)
        syncWindowToVisibility()
    }

    public func setLyric(_ line: String?) {
        guard line != controller.lyric else { return }
        controller.setLyric(line)
        syncWindowToVisibility()
    }

    public func setLyricLines(_ lines: [LyricLine]) {
        guard lines != controller.lyricLines else { return }
        controller.setLyricLines(lines)
        syncWindowToVisibility()
    }

    func handleSwipe(deltaX: CGFloat, phase: SwipeToSkipTracker.Phase, invertedFromDevice: Bool) {
        // Look only on the lock screen (2026-10-21): no mode change, no skip.
        guard controller.isVisible, !controller.isLocked else { return }
        guard let direction = swipe.track(deltaX: deltaX, phase: phase, invertedFromDevice: invertedFromDevice) else { return }
        // Modes first (2026-09-30): on the open card the swipe changes mode.
        // Only the compact island with music still skips a track.
        if controller.swipe(direction) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            syncWindowToVisibility()
            return
        }
        guard controller.media != nil else { return }
        controller.emit(direction == .next ? .next : .previous)
        controller.setSkipHint(direction == .next ? .next : .previous)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        skipHintTask?.cancel()
        skipHintTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(NotchController.skipHintDuration))
            guard !Task.isCancelled else { return }
            self?.controller.setSkipHint(nil)
        }
    }

    /// A tap on the island itself (`NotchRootView.onTap`). Routed through
    /// `NotchController.tap()` for the decision and resynced here for the
    /// same reason `toggle()` is.
    private func tapOnIsland() {
        controller.tap()
        syncWindowToVisibility()
    }

    /// A tap on the tab (`NotchRootView.onTabTap`), as `tapOnIsland` but for
    /// `NotchController.tapTab()`: pinning the music card changes the shape.
    private func tapOnTab() {
        controller.tapTab()
        syncWindowToVisibility()
    }

    /// Keeps the claimed region in step with what is actually drawn.
    private func refreshInteractiveRegion() {
        guard let window else { return }
        guard controller.isVisible else {
            window.interactivePath = nil     // Review Focus 4
            return
        }
        window.setInteractiveShape(claimedRegion, in: Self.canvas)
    }

    /// What the window claims while visible: the island's forgiving shape,
    /// the tab while it shows, and the tab's footprint while its card holds.
    var claimedRegion: IslandRegionShape {
        IslandRegionShape(island: forgivingParameters(), tab: currentTabParameters(), footprint: tabFootprint)
    }

    /// The tab's live parameters while it shows, else nil: a tucked or absent
    /// tab claims nothing.
    private func currentTabParameters() -> NotchTabParameters? {
        controller.isTabShowing ? controller.tabParameters : nil
    }

    /// Claim/detect a little more than is actually drawn when collapsed or
    /// peeking, for hover forgiveness — those are the narrow, easy-to-miss
    /// states; `.activity`/`.expanded` are already big targets. The ONE
    /// definition either hover detection (`reevaluateHover`) or the claimed
    /// interactive region (`refreshInteractiveRegion`) uses: they used to
    /// each apply their own version of this (+8/+4 gated to hidden/peek in
    /// one, ±4/+4 unconditional in the other), leaving a 4pt band at
    /// `.activity`/`.expanded` where the controller believed it was
    /// hovered — suppressing TTL expiry — but clicks passed through.
    private func forgivingParameters() -> NotchShapeParameters {
        Self.hoverParameters(state: controller.state, drawn: controller.parameters, metrics: controller.metrics)
    }

    /// `forgivingParameters()` as a pure function, so it can be pinned
    /// without a window. A hidden island is found at the notch's own size,
    /// not at what it draws (2026-10-21): a virtual notch draws nothing
    /// while hidden, and its hover spot must not shrink to the 4pt margin.
    /// On a real notch the two are the same size. A floating pill's zone
    /// also reaches up over its inset to the top edge in every state.
    nonisolated static func hoverParameters(
        state: NotchState,
        drawn: NotchShapeParameters,
        metrics: NotchMetrics
    ) -> NotchShapeParameters {
        var parameters = state == .hidden ? metrics.collapsed : drawn
        if state == .hidden || state == .peek {
            parameters.width += 8
            parameters.height += 4
        }
        // A floating pill's zone reaches up over its float to the top edge
        // in every state (2026-10-21): a pointer pushed against the top of
        // the screen must find it, as it finds a notch. Nothing changes on a
        // real notch, whose inset is 0.
        parameters.height += parameters.topInset
        parameters.topInset = 0
        return parameters
    }

    /// Global `.mouseMoved` monitors fire at high frequency for the whole
    /// screen. The brief's version recomputed the interactive path and
    /// reordered the window on *every* such event for as long as the island
    /// was visible — wasted CPU on every pixel of cursor travel, and a
    /// standing risk of visible flicker from reordering the window that
    /// often. Gating on the hover boolean actually changing makes the common
    /// case (moving around inside, or outside, the region) a single cheap
    /// `CGRect.contains` check with no further work.
    private func updateHover() {
        if reevaluateHover() {
            syncWindowToVisibility()
        }
    }

    /// Recomputes whether the cursor is within the island's (forgiveness-
    /// widened) region and updates `controller.isHovered` if that disagrees
    /// with the last known value. Returns whether it changed.
    ///
    /// Tests the same `NotchShape` path `refreshInteractiveRegion` claims for
    /// clicks (fix-wave item 2) — translated into global screen coordinates —
    /// rather than a separately-computed `CGRect`. The two used to disagree
    /// at exactly the corners that make this shape not a rectangle: the
    /// rounded bottom corners are inside the old rect but outside the path
    /// (a dead zone that read as hovered, suppressing TTL expiry, even
    /// though a click there would have passed through), and the concave
    /// outer fillets are outside the old rect but inside the path (a band
    /// where clicks were claimed with no hover ever having been reported).
    ///
    /// Deliberately does NOT call `syncWindowToVisibility()` itself: it is
    /// called FROM `syncWindowToVisibility()` (so geometry changes
    /// re-evaluate hover too — see that method's doc comment), and calling
    /// back into it unconditionally here would recurse. `updateHover()`
    /// (the mouse-moved path) calls both, in order, itself.
    ///
    /// Hover intent (2026-09-29): the geometric fact goes through
    /// `HoverIntentTracker`, and the controller hears only the promoted
    /// value — `true` once the cursor has rested on the island for
    /// `hoverDwell`, `false` the moment it leaves.
    @discardableResult
    private func reevaluateHover() -> Bool {
        guard let screen = NSScreen.islandHost?.screen else { return false }
        let changed = reevaluateHover(at: Self.localPoint(NSEvent.mouseLocation, on: screen.frame), now: Date())
        armDwellTimer()
        return changed
    }

    /// `reevaluateHover()` for a canvas-local `point` at `now`: everything
    /// but reading the pointer and arming the dwell timer, so a test can
    /// replay the presenter's passes.
    @discardableResult
    func reevaluateHover(at point: CGPoint, now: Date) -> Bool {
        let island = forgivingParameters()
        let tab = currentTabParameters()
        let reading = Self.hoverReading(
            at: point, island: island, tab: tab, footprint: tabFootprint, expanded: controller.state == .expanded
        )
        tabFootprint = reading.footprint
        switch hover.pointer(inside: reading.part != nil, at: now) {
        case .none:
            // Already hovered and the pointer crossed from one part to the
            // other: report the new part, without restarting the dwell.
            guard hover.isHovering, let part = reading.part, part != reportedPart else { return false }
            report(part, island: island, tab: tab)
            return true
        case .hovered:
            report(reading.part ?? .island, island: island, tab: tab)
            return true
        case .unhovered:
            let left = reportedPart ?? .island
            reportedPart = nil
            controller.setHovered(false, part: left)
            return true
        }
    }

    /// Tells the controller the pointer is on `part`. A card opening from
    /// the tab leaves the tab's footprint behind, from the activity-size
    /// island it stood by (see `hoverReading`).
    private func report(_ part: NotchController.HoverPart, island: NotchShapeParameters, tab: NotchTabParameters?) {
        let wasExpanded = controller.state == .expanded
        reportedPart = part
        controller.setHovered(true, part: part)
        if part == .tab, !wasExpanded, controller.state == .expanded, let tab {
            tabFootprint = Self.tabZone(beside: island, tab: tab)
        }
    }

    /// Checks back exactly when a running dwell elapses, so the island
    /// opens on time under a perfectly still cursor (no further mouse
    /// events come, and the 250 ms tick is too coarse). Re-armed only
    /// when the due time changes, so the flood of mouse-moved events
    /// during a dwell costs nothing here.
    private func armDwellTimer() {
        guard let due = hover.pendingUntil else {
            dwellTimer?.invalidate()
            dwellTimer = nil
            return
        }
        if let dwellTimer, dwellTimer.isValid, abs(dwellTimer.fireDate.timeIntervalSince(due)) < 0.001 { return }
        dwellTimer?.invalidate()
        let timer = Timer(fire: due, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateHover() }
        }
        RunLoop.main.add(timer, forMode: .common)
        dwellTimer = timer
    }
}

extension NotchPresenter {
    /// The fixed canvas every claimed path (clicks in `refreshInteractiveRegion`,
    /// hover in `reevaluateHover`) is built against — same size and origin
    /// `NotchWindow` uses for its content view. `internal`, not `private`, so
    /// `islandPath(for:)`/`localPoint(_:on:)` are directly testable via
    /// `@testable import NotchKit` without faking `NSScreen`/`NSEvent`.
    /// `nonisolated`: a pure constant with no access to actor state — without
    /// this, `@MainActor` on the class would make even reading it implicitly
    /// async from a synchronous test context, same reasoning as
    /// `HUDService.composedAvailability`.
    nonisolated static let canvas = CGRect(origin: .zero, size: NotchMetrics.canvasSize)

    /// The island's claimed path for `parameters`, in the same canvas-local,
    /// top-left-origin, y-down space `NotchShape.path(in:)` and
    /// `NotchWindow.setInteractiveShape` both already use. The ONE
    /// definition of "what counts as the island" both click hit-testing and
    /// hover now derive from — see `reevaluateHover`'s doc comment.
    /// `nonisolated`: pure function of its parameter, same reasoning as `canvas`.
    nonisolated static func islandPath(for parameters: NotchShapeParameters) -> Path {
        NotchShape(parameters).path(in: canvas)
    }

    /// The tab's claimed zone: on a pill it reaches up over its inset to the
    /// top edge, as the island's does (`hoverParameters`).
    nonisolated static func tabHoverParameters(_ tab: NotchTabParameters) -> NotchTabParameters {
        var tab = tab
        tab.height += tab.topInset
        tab.topInset = 0
        return tab
    }

    /// The tab's claimed zone beside `island`, in the canvas.
    nonisolated static func tabZone(beside island: NotchShapeParameters, tab: NotchTabParameters) -> Path {
        NotchTabShape(island: island, tab: tabHoverParameters(tab)).path(in: canvas)
    }

    /// Which shape of the island ∪ tab the canvas-local `point` is on, nil
    /// for neither (the 6 pt gap included). `island` is the island's claimed
    /// parameters (`hoverParameters`); the hidden/peek forgiveness belongs to
    /// it alone. Pure, so it is pinned without a window.
    nonisolated static func hoverPart(
        at point: CGPoint,
        island: NotchShapeParameters,
        tab: NotchTabParameters?
    ) -> NotchController.HoverPart? {
        if islandPath(for: island).contains(point) { return .island }
        if let tab, tabZone(beside: island, tab: tab).contains(point) { return .tab }
        return nil
    }

    /// What the pointer is on, holding the tab's card (2026-10-23). The card
    /// is 356 pt wide and centred, so beside a wide island it does not cover
    /// where the tab stood: opened from there, the next check found the
    /// pointer outside it, closed it, and it reopened every other tick, with
    /// clicks falling through to the menu bar meanwhile. So while the card is
    /// open, the tab's `footprint` (recorded as it opened) counts as the
    /// island: hovered, never re-picking the card, taking the mouse and
    /// claimed. Leaving card and footprint both, or the card closing, drops
    /// it. Pure, so it is pinned without a window.
    nonisolated static func hoverReading(
        at point: CGPoint,
        island: NotchShapeParameters,
        tab: NotchTabParameters?,
        footprint: Path?,
        expanded: Bool
    ) -> (part: NotchController.HoverPart?, footprint: Path?) {
        let footprint = expanded ? footprint : nil
        if let part = hoverPart(at: point, island: island, tab: tab) { return (part, footprint) }
        if let footprint, footprint.contains(point) { return (.island, footprint) }
        return (nil, nil)
    }

    /// Converts a point in AppKit global screen coordinates (e.g.
    /// `NSEvent.mouseLocation`) into the local space `islandPath(for:)` is
    /// defined in, given the screen the island's canvas is anchored to.
    /// Mirrors `NotchWindow.reposition(for:)`'s placement — canvas centred
    /// horizontally, top edge welded to the screen's top edge — and undoes
    /// the flip `NotchWindow.setInteractiveShape` applies before AppKit hit
    /// testing. `canvas`'s own width/height cancel out of this derivation
    /// (`NotchShape.path(in:)` only ever reads `rect.midX`/`rect.minY`),
    /// leaving just the offset from the screen's horizontal centre and the
    /// vertical distance below its top edge. `nonisolated`: pure function of
    /// its parameters, same reasoning as `canvas`.
    nonisolated static func localPoint(_ globalPoint: CGPoint, on screenFrame: CGRect) -> CGPoint {
        CGPoint(
            x: globalPoint.x - screenFrame.midX + canvas.width / 2,
            y: screenFrame.maxY - globalPoint.y
        )
    }
}

/// The claimed region: the island's forgiving path plus, while it shows, the
/// tab's, and while the tab's card holds, the tab's footprint (a path in
/// `NotchPresenter.canvas`). Anything else passes through.
struct IslandRegionShape: Shape {
    var island: NotchShapeParameters
    var tab: NotchTabParameters?
    var footprint: Path?

    func path(in rect: CGRect) -> Path {
        var path = NotchShape(island).path(in: rect)
        if let tab {
            path.addPath(NotchTabShape(island: island, tab: NotchPresenter.tabHoverParameters(tab)).path(in: rect))
        }
        if let footprint { path.addPath(footprint) }
        return path
    }
}

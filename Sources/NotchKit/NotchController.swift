import AppKit
import Foundation
import Observation

public enum NotchState: Sendable, Equatable {
    case hidden
    case peek
    case activity
    case expanded
}

/// Now-playing state for the island's media surface. A pure value type — no
/// dependency on `MediaService`/`MediaPayload`, so `NotchKit` stays
/// independent of how the state was sourced (same reasoning as
/// `NotchController.ActivityDisplay` decoupling this module from
/// `ActivityKit`). `AppModel` converts `MediaPayload` into this.
public struct MediaPresentation: Sendable, Equatable {
    public let title: String
    public let artist: String?
    public let artwork: Data?
    public let isPlaying: Bool
    /// The position as of `anchor`; the live position is arithmetic from
    /// there (`position(at:)`), so the card can draw it exactly on every
    /// frame instead of chasing a once-a-second tick (2026-09-30).
    public let elapsed: Double
    public let duration: Double?
    public let anchor: Date
    /// Seconds of playback per second of wall clock: 0 paused, 1 playing,
    /// the player's own rate otherwise.
    public let rate: Double
    /// `nil`: the source does not report shuffle (browsers), and the
    /// panel's shuffle button is disabled. Otherwise the button shows it.
    public let isShuffling: Bool?
    /// Decoded alongside shuffle for the day a repeat control has a slot
    /// again (the output picker took repeat's on 2026-09-28); not drawn.
    public let repeatMode: RepeatMode?

    public enum RepeatMode: Sendable, Equatable {
        case off, one, all
    }

    /// The card's favourite star. `.unsupported` disables it (every source
    /// but Apple Music); `.unknown` is enabled but hollow, before the first
    /// tap opts into asking Music; then `.on`/`.off` follow the track.
    public enum Favorite: Sendable, Equatable {
        case unsupported, unknown, on, off
    }
    public let favorite: Favorite

    public init(
        title: String, artist: String?, artwork: Data?,
        isPlaying: Bool, elapsed: Double, duration: Double?,
        anchor: Date = Date(), rate: Double? = nil,
        isShuffling: Bool? = nil, repeatMode: RepeatMode? = nil,
        favorite: Favorite = .unsupported
    ) {
        self.title = title
        self.artist = artist
        self.artwork = artwork
        self.isPlaying = isPlaying
        self.elapsed = elapsed
        self.duration = duration
        self.anchor = anchor
        self.rate = rate ?? (isPlaying ? 1 : 0)
        self.isShuffling = isShuffling
        self.repeatMode = repeatMode
        self.favorite = favorite
    }

    /// `0...1`, or exactly `0` when duration is unknown or zero — a live
    /// stream (no duration) must never render a meaningless full bar.
    public var progress: Double {
        guard let duration, duration > 0 else { return 0 }
        return min(1, max(0, elapsed / duration))
    }

    /// The position `now`, extrapolated from the anchor and clamped to the
    /// track; never behind the anchor.
    public func position(at now: Date) -> Double {
        let advanced = elapsed + max(0, now.timeIntervalSince(anchor)) * rate
        guard let duration, duration > 0 else { return max(0, advanced) }
        return min(duration, max(0, advanced))
    }

    public func progress(at now: Date) -> Double {
        guard let duration, duration > 0 else { return 0 }
        return min(1, max(0, position(at: now) / duration))
    }

    public func elapsedText(at now: Date) -> String { Self.clock(position(at: now)) }

    public func remainingText(at now: Date) -> String? {
        guard let duration, duration > 0 else { return nil }
        return "-" + Self.clock(max(0, duration - position(at: now)))
    }

    public var elapsedText: String { Self.clock(max(0, elapsed)) }

    /// `nil` when duration is unknown — there is nothing to count down to.
    public var remainingText: String? {
        guard let duration, duration > 0 else { return nil }
        return "-" + Self.clock(max(0, duration - min(elapsed, duration)))
    }

    /// "m:ss" under an hour, "h:mm:ss" from an hour up — "61:01" for a
    /// 1h01m position is not a clock anyone reads (2026-09-29; podcasts and
    /// videos routinely run past an hour).
    private static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Playback controls the panel can emit. `AppModel` turns these into
/// `MediaCommand`s — `NotchKit` stays independent of `MediaService` here too.
///
/// `seek` carries a **fraction**, not seconds: the view (the scrub bar) knows
/// its own width, not the track's duration; only `AppModel`, which holds the
/// live `MediaPayload`, knows that.
public enum NotchIntent: Sendable, Equatable {
    case togglePlayPause
    case next
    case previous
    // Stateless toggles: the adapter accepts them but `MediaPayload` does not
    // yet decode shuffleMode/repeatMode, so the buttons fire without showing
    // an active state. Decode-and-highlight is a later, separate step.
    case toggleShuffle
    case toggleRepeat
    case seek(fraction: Double)
    /// Make this output (an `OutputOption.id`, CoreAudio's device UID) the
    /// default. `AppModel` hands it to `DeviceService`.
    case selectOutput(id: String)
    /// A click on a blip that carries a link (`ActivityDisplay.url` — a
    /// meeting reminder's join URL). `AppModel` opens it.
    case open(URL)
    /// Bring the app that is playing to the front (a click on the card's
    /// artwork or title — the Dynamic Island's own gesture for "take me
    /// there"). `AppModel` resolves which app from the live payload.
    case openSource
    /// The card's star: favourite or un-favourite the current track.
    case toggleFavorite
    /// The call card's mute button (2026-10-22): mute or unmute every
    /// running mic.
    case toggleMute
    /// The call card's "Not a call": hide the pill for the app on the mic
    /// from then on.
    case hideCallApp
    /// The agents card's Allow or Deny (2027-01-02), for exactly the ask it showed.
    case answerAgent(session: String, ask: Int64, allow: Bool)
    /// The GitHub card's button (2027-01-02), for the item it showed.
    case githubAction(hero: String)
}

/// One entry of the panel's output picker. A pure value like
/// `MediaPresentation`: `NotchKit` does not know CoreAudio.
public struct OutputOption: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let symbolName: String
    public let isCurrent: Bool

    public init(id: String, name: String, symbolName: String, isCurrent: Bool) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.isCurrent = isCurrent
    }
}

/// Single source of truth for what the island is doing.
///
/// Deliberately free of timers, AppKit and IO so every transition is testable.
/// Whoever owns this calls the mutators; TTL expiry lives in `ActivityQueue`.
@MainActor
@Observable
public final class NotchController {
    /// UI-facing projection of an activity. Keeps `NotchKit` independent of
    /// `ActivityKit`'s storage types.
    public struct ActivityDisplay: Sendable, Equatable, Identifiable {
        public let id: String
        public let title: String
        public let detail: String?
        /// Very short glanceable form for the trailing ear — "87%", "50%".
        ///
        /// Required, not decorative: at one activity the island stays exactly
        /// notch-height, so `detailRow` is gated off and `title` has nowhere to
        /// render. Without this the common single-activity case shows a glyph and
        /// no words at all. The ear is only ~38pt wide, so this must stay to a
        /// few characters — the full `title` will not fit.
        public let compactText: String?
        /// SF Symbol shown in the leading ear, e.g. "speaker.wave.2.fill".
        /// `nil` falls back to the plain activity dot.
        public let symbolName: String?
        /// `0...1` progress bar shown in the detail row, or `nil` for
        /// activities without one (e.g. a plain status line).
        public let barFill: Double?
        /// Encoded image for the leading ear — a device activity's product
        /// render (AirPods, from the system's own assets). Wins over
        /// `symbolName`, which stays as the fallback when decoding fails.
        public let artwork: Data?
        /// Colour for the glyph when the state means something the system
        /// colours too: `.positive` (green, charging/charged) or `.warning`
        /// (red, low battery). `nil` is the island's white.
        public enum Tint: Sendable, Equatable {
            case positive, warning
            /// An Apple system colour by name — see `SystemTint`.
            case system(String)
            /// The item's own colour: a reminder's list (2026-10-21).
            case color(red: Double, green: Double, blue: Double)
        }
        public let tint: Tint?
        /// What a click on the blip opens while it shows — see
        /// `NotchController.tap()`. `nil`: the blip is just a blip.
        public let url: URL?
        /// Several readings side by side in the trailing ear — a bud's and
        /// a case's charge (2026-09-30) — drawn instead of `compactText`;
        /// the island widens to fit them.
        public struct Part: Sendable, Equatable {
            public let symbolName: String?
            public let text: String

            public init(symbolName: String?, text: String) {
                self.symbolName = symbolName
                self.text = text
            }
        }
        public let parts: [Part]?
        /// A scoreline from an iPhone Live Activity (2026-10-01): a crest
        /// and a figure in each ear, and the card itself on hover.
        public struct Score: Sendable, Equatable {
            public struct Side: Sendable, Equatable {
                public let name: String
                public let value: String
                public let crest: Data?

                public init(name: String, value: String, crest: Data?) {
                    self.name = name
                    self.value = value
                    self.crest = crest
                }
            }
            public let home: Side
            public let away: Side
            public let status: String?
            public let clock: String?
            public let title: String?

            public init(home: Side, away: Side, status: String? = nil, clock: String? = nil, title: String? = nil) {
                self.home = home
                self.away = away
                self.status = status
                self.clock = clock
                self.title = title
            }
        }
        public let score: Score?
        /// What an activity that is not a match says, line by line.
        public let lines: [String]
        /// A small count on the leading glyph (2026-10-22): how many GitHub
        /// checks and runs are going. `nil` draws none.
        public let badge: Int?
        /// The GitHub ring's segments, a check each (2026-10-22).
        public let segments: [IslandCheck]?

        public init(
            id: String,
            title: String,
            detail: String? = nil,
            compactText: String? = nil,
            symbolName: String? = nil,
            barFill: Double? = nil,
            artwork: Data? = nil,
            tint: Tint? = nil,
            url: URL? = nil,
            parts: [Part]? = nil,
            score: Score? = nil,
            lines: [String] = [],
            badge: Int? = nil,
            segments: [IslandCheck]? = nil
        ) {
            self.id = id
            self.title = title
            self.detail = detail
            self.compactText = compactText
            self.symbolName = symbolName
            self.barFill = barFill.map { min(1, max(0, $0)) }
            self.artwork = artwork
            self.tint = tint
            self.url = url
            self.parts = parts
            self.score = score
            self.lines = lines
            self.badge = badge
            self.segments = segments
        }
    }

    public private(set) var state: NotchState = .hidden
    public private(set) var isHovered = false
    public private(set) var activityCount = 0
    public private(set) var activities: [ActivityDisplay] = []
    public private(set) var overflowCount = 0

    /// Live now-playing state, or `nil` when nothing is playing.
    /// `AppModel` keeps this in step with `MediaService`'s stream and also
    /// inserts a matching sticky (`ttl: nil`) activity into its queue — the
    /// two are set together but are deliberately separate fields: `activities`
    /// carries only what every activity kind has in common, while `media`
    /// carries the richer artwork/position/duration the panel needs and no
    /// other kind has.
    public private(set) var media: MediaPresentation?

    /// The audio bars' levels (2026-12-16), kept apart so their 30 Hz updates
    /// redraw only the bars. `AppModel` fills it.
    public let audioLevels = AudioLevels()

    /// A creature in the right ear while music leads (2026-12-16), in place of
    /// the bars or the output glyph. `AppModel` sets it from the setting.
    public var showsCreature = false

    /// What the creature makes of a build or its tests, for a few seconds, and
    /// whether it naps through a Focus (2027-01-02). `AppModel` sets both.
    public var creatureMood: CreatureMood?
    public var creatureNaps = false

    /// A running agent draws a spinning ring in place of Claude's mark
    /// (2026-12-16). `AppModel` sets it from the setting.
    public var agentRunsAsSpinner = false

    /// The panel's output picker, kept current by `AppModel` from
    /// `DeviceService`. Empty until the device service reports.
    public private(set) var outputs: [OutputOption] = []

    /// `AppModel` inserts the sticky media record with this id.
    public static let mediaActivityID = "media"

    public var isMediaLeading: Bool {
        activities.first?.id == Self.mediaActivityID
    }

    /// One line under the hole for a few seconds after a song changes —
    /// "Title · Artist" (2026-09-29, from the reference app). `AppModel`
    /// sets it on every title change and clears it after
    /// `captionDuration`; the presenter resyncs the window because the
    /// island grows to `NotchMetrics.captioned` while it shows. Only
    /// drawn while media LEADS at activity size: a blip pre-empting the
    /// island takes it whole, and at `.expanded` the panel already says it.
    public private(set) var caption: String?
    public static let captionDuration: TimeInterval = 3

    public func setCaption(_ caption: String?) {
        self.caption = caption
    }

    /// The line being sung (2027-01-02), in the caption's place while music
    /// leads and nothing else has something to say there.
    public private(set) var lyric: String?
    public func setLyric(_ line: String?) { lyric = line }
    /// All of the song's lines, for the open card (2027-01-02); empty for none.
    public private(set) var lyricLines: [LyricLine] = []
    public func setLyricLines(_ lines: [LyricLine]) { lyricLines = lines }
    /// The user's choice to have them there. `AppModel` sets it from the setting.
    public var showsLyricsOnCard = true
    /// The line under the closed island, the light along the line being sung, and
    /// how the floating words look: the user's choices too.
    public var showsLyricLine = true
    public var sweepsLyrics = true
    public var floatingLyricsSize: CGFloat = 30
    public var floatingLyricsShowsNext = true
    /// The card has the words under its controls; the output list takes their place.
    public var isLyricsPanelShowing: Bool {
        state == .expanded && panel == .media && media != nil && showsLyricsOnCard && !lyricLines.isEmpty && !isOutputPickerOpen
    }
    var isLyricShowing: Bool { state == .activity && showsLyricLine && lyric != nil && isMediaLeading && !isCaptionShowing }
    /// One width for every line, so the island holds still while they change.
    static let lyricWidth: CGFloat = 320

    /// A song caption belongs to media leading; a meeting blip
    /// (2026-09-29) carries its own — "Title · 10:00". An update notice
    /// (2026-10-22) carries its own too. Any other blip
    /// pre-empting the island takes it whole.
    /// A GitHub blip (2026-10-22) carries its own as well, and so does an
    /// agent blip (2026-10-23); the waiting and working items don't. A
    /// finished command (2026-10-23) carries its label and time.
    public var hasCaption: Bool { isCaptionShowing || isLyricShowing }

    private var isCaptionShowing: Bool {
        state == .activity && caption != nil
            && (isMediaLeading || isCalendarLeading || isUpdateLeading || isGitHubLeading || isAgentLeading || isCommandLeading)
    }

    /// `AppModel` inserts a finished command's blip with this id (2026-10-23).
    public static let commandActivityID = "command"
    /// …one still going with this, and a script's progress with the last
    /// (2027-01-02). Each says what it is in a caption once, as it starts.
    public static let commandRunActivityID = "command-run"
    public static let progressActivityID = "progress"
    /// A browser's download: the same ring.
    public static let downloadActivityID = "download"
    /// The ids that draw a ring when they carry how far along they are.
    static let ringActivityIDs: Set<String> = [timerActivityID, progressActivityID, downloadActivityID]

    public var isCommandLeading: Bool {
        guard let id = activities.first?.id else { return false }
        return id == Self.commandActivityID || id == Self.commandRunActivityID || id == Self.progressActivityID
            || id == Self.downloadActivityID
    }

    public var isLiveActivityLeading: Bool {
        activities.first?.id == Self.liveActivityID
    }

    /// The system card to open on hover, when the leading live activity
    /// has one.
    public var hasCard: Bool { hasPanelContent }

    /// The Live Activity whose card opens: the lead if it is one, else the
    /// tab if it is (2026-10-23).
    public var liveActivityDisplay: ActivityDisplay? {
        if let first = activities.first, first.id == Self.liveActivityID { return first }
        if let tab, tab.id == Self.liveActivityID { return tab }
        return nil
    }

    private var hasPanelContent: Bool {
        guard let live = liveActivityDisplay else { return false }
        return live.score != nil || !live.lines.isEmpty
    }

    /// The lead is a Live Activity with a card: what hovering the island opens.
    private var leadHasCard: Bool { isLiveActivityLeading && hasPanelContent }

    /// The scoreline the ears are drawing, if any.
    public var score: ActivityDisplay.Score? {
        isLiveActivityLeading ? activities.first?.score : nil
    }

    /// `AppModel` inserts the Focus blip with this id.
    public static let focusActivityID = "focus"

    /// `AppModel` inserts the live charging state with this id. It is
    /// background: alone, it yields to the calendar card on hover.
    public static let chargingActivityID = "charging"

    private var onlyChargingIsShowing: Bool {
        activities.count == 1 && activities.first?.id == Self.chargingActivityID && overflowCount == 0
    }

    /// `AppModel` inserts the meeting reminder with this id.
    public static let calendarActivityID = "calendar"

    /// `AppModel` inserts the update notice with this id (2026-10-22).
    public static let updateActivityID = "update"

    public var isUpdateLeading: Bool {
        activities.first?.id == Self.updateActivityID
    }

    /// `AppModel` inserts a GitHub blip with this id, and the running
    /// item with `githubRunActivityID` (2026-10-22).
    public static let githubActivityID = "github"
    public static let githubRunActivityID = "github-run"

    public var isGitHubLeading: Bool {
        activities.first?.id == Self.githubActivityID
    }

    /// A GitHub blip or the running item leads: hover opens the panel.
    private var isAnyGitHubLeading: Bool {
        isGitHubLeading || activities.first?.id == Self.githubRunActivityID
    }

    /// `AppModel` inserts an agent blip with this id, the waiting item with
    /// `agentWaitingActivityID` and the working item with
    /// `agentRunActivityID` (2026-10-23).
    public static let agentActivityID = "agent"
    public static let agentWaitingActivityID = "agent-waiting"
    public static let agentRunActivityID = "agent-run"

    public var isAgentLeading: Bool {
        activities.first?.id == Self.agentActivityID
    }

    /// Any agent item leads: hover opens the card.
    private var isAnyAgentLeading: Bool {
        guard let id = activities.first?.id else { return false }
        return id == Self.agentActivityID || id == Self.agentWaitingActivityID || id == Self.agentRunActivityID
    }

    /// `AppModel` inserts the iPhone Live Activity with this id
    /// (2026-10-01): a match's crests and figures, or the phone glyph.
    public static let liveActivityID = "live-activity"

    /// `AppModel` inserts the running timer/stopwatch with this id. The
    /// view draws its countdown as a ring (`barFill`) and keeps its digits
    /// from bumping every second.
    public static let timerActivityID = "timer"

    /// `AppModel` inserts a call, and its ended moment, with this id
    /// (2026-10-22). The view draws the app's icon or a red glyph, and keeps
    /// the clock from bumping every second.
    public static let callActivityID = "call"

    public var isCallLeading: Bool {
        activities.first?.id == Self.callActivityID
    }

    public var isCalendarLeading: Bool {
        activities.first?.id == Self.calendarActivityID
    }

    // MARK: - Modes of the open card (2026-09-30)

    /// What the open card shows: the now-playing card, or the calendar's
    /// "Up next" list. A two-finger swipe moves between the ones available.
    public enum Panel: Sendable, Equatable {
        case media, calendar
        /// The iPhone Live Activity's own card, copied (2026-10-01).
        case liveActivity
        /// What is going on on GitHub (2026-10-22).
        case github
        /// The call on the mic, with its mute button (2026-10-22).
        case call
        /// The Claude Code sessions, a row each (2026-10-23).
        case agents
    }

    public private(set) var panel: Panel = .media
    /// The way the last mode change went, so the view slides the panels
    /// that way: `.next` brings the new mode in from the right.
    public private(set) var lastSwipe: SwipeToSkipTracker.Direction = .next

    /// What the calendar mode draws; `nil` means no calendar mode (no
    /// calendar access).
    public private(set) var calendarMode: CalendarModeData?

    public func setCalendarMode(_ data: CalendarModeData?) {
        guard data != calendarMode else { return }
        calendarMode = data
        if calendarMode == nil, panel == .calendar { leaveMissingPanel() }
        recomputeState()
    }

    /// What the GitHub panel lists; `nil` means no panel: not connected,
    /// nothing to list, or the screen is locked (2026-10-22).
    public private(set) var githubPanel: GitHubPanelData?

    public func setGitHubPanel(_ data: GitHubPanelData?) {
        guard data != githubPanel else { return }
        githubPanel = data
        if githubPanel == nil, panel == .github { leaveMissingPanel() }
        recomputeState()
    }

    /// What the call card shows; `nil` means no call (2026-10-22).
    public private(set) var callPanel: CallPanelData?

    public func setCallPanel(_ data: CallPanelData?) {
        guard data != callPanel else { return }
        callPanel = data
        if callPanel == nil, panel == .call { leaveMissingPanel() }
        recomputeState()
    }

    /// What the Agents card lists; `nil` means no card: agents off, no
    /// sessions, or the screen is locked (2026-10-23).
    public private(set) var agentPanel: AgentPanelData?

    public func setAgentPanel(_ data: AgentPanelData?) {
        guard data != agentPanel else { return }
        agentPanel = data
        if agentPanel == nil, panel == .agents { leaveMissingPanel() }
        recomputeState()
    }

    /// The open card's data went away: back to now-playing, and with nothing
    /// playing a pin lets go (2027-01-02: any card can be pinned now) rather
    /// than hold an empty slab open.
    private func leaveMissingPanel() {
        panel = .media
        if media == nil { isPinnedOpen = false }
    }

    #if DEBUG
    /// Debug probes only (2026-10-22): pins `panel` open for a screenshot,
    /// the way a click pins the now-playing card.
    public func debugOpen(_ panel: Panel) {
        guard metrics.notchRect.width > 0 else { return }
        self.panel = panel
        isPinnedOpen = true
        state = .expanded
    }
    #endif

    /// The modes there are right now, in swipe order.
    public var availablePanels: [Panel] {
        var panels: [Panel] = []
        if callPanel != nil { panels.append(.call) }
        if hasCard { panels.append(.liveActivity) }
        if media != nil { panels.append(.media) }
        if calendarMode != nil { panels.append(.calendar) }
        if githubPanel != nil { panels.append(.github) }
        if agentPanel != nil { panels.append(.agents) }
        return panels
    }

    /// A two-finger swipe. On the open card, the next or previous mode.
    /// Returns whether the swipe was taken — otherwise the presenter treats
    /// it as a track skip.
    /// At the last mode a swipe is taken and nothing moves: a swipe on the
    /// card never skips a track by accident.
    public func swipe(_ direction: SwipeToSkipTracker.Direction) -> Bool {
        // Look only on the lock screen (2026-10-21): taken by nobody, and
        // the presenter skips no track while locked either.
        guard !isLocked else { return false }
        let panels = availablePanels
        if state == .expanded, panels.count > 1, let index = panels.firstIndex(of: panel) {
            let target = direction == .next ? index + 1 : index - 1
            if panels.indices.contains(target) {
                lastSwipe = direction
                panel = panels[target]
                recomputeState()
            }
            return true
        }
        // The empty peek (2026-10-22): a swipe opens the GitHub panel, or
        // else the Agents card (2026-10-23).
        if state == .peek, githubPanel != nil || agentPanel != nil {
            lastSwipe = direction
            panel = githubPanel != nil ? .github : .agents
            recomputeState()
            return true
        }
        return false
    }

    /// What the caption line under the hole says right now, if anything:
    /// the song/meeting caption at activity size.
    public var captionText: String? {
        isCaptionShowing ? caption : isLyricShowing ? lyric : nil
    }

    /// Feedback for a swipe-to-skip: the skip glyph takes the leading ear
    /// for a beat (`skipHintDuration`), then the artwork comes back.
    public enum SkipHint: Sendable, Equatable {
        case next, previous
    }

    public private(set) var skipHint: SkipHint?
    public static let skipHintDuration: TimeInterval = 0.7

    public func setSkipHint(_ hint: SkipHint?) {
        skipHint = hint
    }

    public func setOutputs(_ outputs: [OutputOption]) {
        self.outputs = outputs
        if outputs.count < 2 { isOutputPickerOpen = false }   // nothing to choose from
    }

    /// The output picker's list is open below the controls. Lives here,
    /// not in the view, because it changes the island's SIZE
    /// (`NotchMetrics.expanded(outputRows:)`). Closes itself whenever the
    /// panel closes (`recomputeState`), after a pick, and when there is
    /// nothing to pick from.
    public private(set) var isOutputPickerOpen = false

    public func setOutputPicker(open: Bool) {
        isOutputPickerOpen = open && state == .expanded && outputs.count >= 2
    }

    /// Set by whoever owns this controller (`AppModel`) to receive playback
    /// commands the panel emits. `nil` is a safe no-op default, same reasoning
    /// as `NotchRootView.onTap`.
    public var onIntent: ((NotchIntent) -> Void)?

    public var metrics: NotchMetrics
    /// `var`, not `let`: this is an always-running background agent, and a
    /// user who flips Reduce Motion while it is running must not have to
    /// quit and relaunch to get the crossfade. `NotchPresenter` keeps this
    /// in step with `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`.
    public var reduceMotion: Bool

    public init(metrics: NotchMetrics, reduceMotion: Bool = false) {
        self.metrics = metrics
        self.reduceMotion = reduceMotion
    }

    public var isVisible: Bool { state != .hidden }

    /// The island a caption line needs: the line at the caption row's own
    /// fonts (11 pt semibold title, regular rest), plus its 14 pt side
    /// paddings and room to spare (2026-10-01).
    func captionWidth(_ caption: String?) -> CGFloat {
        guard let caption else { return NotchMetrics.captionedMinimumWidth }
        // Split where `captionRow` splits it: at the last separator, so a title with one in it stays bold (2026-10-21); a GitHub blip's caption at the first, its PR's title bold and the rest dim (2026-10-22).
        let split = isGitHubLeading ? caption.range(of: " · ") : caption.range(of: " · ", options: .backwards)
        let title = NSAttributedString(string: split.map { String(caption[..<$0.lowerBound]) } ?? caption,
                                       attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold)]).size().width
        let rest = split.map {
            NSAttributedString(string: " · " + caption[$0.upperBound...], attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .regular)]).size().width
        } ?? 0
        return ceil(title + rest) + 2 * 14 + 16
    }

    /// The ear the leading activity's trailing text needs (2026-09-30: a
    /// Focus's name stands where "On" was): measured at the 11 pt medium
    /// `compactValue` draws it, plus breathing room. Four characters or
    /// fewer — every percentage, "Now", "Off" — leave the default.
    public var leadingEarWidth: CGFloat {
        if let score {
            // A crest and its figure, as the view lays them out: a 20 pt
            // badge, 5 pt of air, the figure at 15 pt semibold, and the
            // ear's own breathing room. Both ears take the wider.
            let font = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
            let figures = [score.home.value, score.away.value].map {
                ceil(NSAttributedString(string: $0, attributes: [.font: font]).size().width)
            }
            return max(NotchMetrics.activityEarWidth, 20 + 5 + (figures.max() ?? 0) + 14)
        }
        if let parts = activities.first?.parts, !parts.isEmpty {
            // Readings: 10 pt medium, a glyph's ~14 pt where one is set,
            // 2 pt inside a reading and 7 pt between them, as `readings`
            // in the view lays them out.
            let font = NSFont.systemFont(ofSize: 10, weight: .medium)
            let widths = parts.map { part -> CGFloat in
                (part.symbolName == nil ? 0 : 16) + ceil(NSAttributedString(string: part.text, attributes: [.font: font]).size().width)
            }
            return widths.reduce(0, +) + CGFloat(max(0, parts.count - 1)) * 7 + 16
        }
        return earWidth(forText: activities.first?.compactText)
    }

    /// The ear a trailing text needs at `compactValue`'s 11 pt medium plus
    /// breathing room; four characters or fewer leave the default.
    func earWidth(forText text: String?) -> CGFloat {
        guard let text, text.count > 4 else { return NotchMetrics.activityEarWidth }
        let width = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium)]).size().width
        return ceil(width) + 16
    }

    /// The ears' slot at the island's ends while a caption shows
    /// (2026-10-22): a one-activity ear's 38 pt, as the Dynamic Island
    /// keeps its own, unless the trailing text needs more ("Approved",
    /// "Comment", "2h 10m"). The island's width already makes room for it.
    public var captionedEarSlot: CGFloat {
        max(NotchMetrics.activityEarWidth, leadingEarWidth)
    }

    /// `AppModel` inserts every volume/brightness record with this id
    /// (`ActivityKind.hud.rawValue` — a string, not the enum, since `NotchKit`
    /// has no dependency on `ActivityKit`; the same cross-module convention
    /// `NotchRootView.mediaActivityID` already relies on).
    public static let hudActivityID = "hud"

    /// True while a volume/brightness HUD is the leading activity: it owns
    /// the one-activity island — glyph left, percentage right — whatever
    /// else is queued behind it. A HUD is a 1.5s blip that answers exactly
    /// one question (what, and how much); while it is live the island says
    /// only that. It used to share the two-slot size with a sticky media
    /// activity — which, with music playing, is EVERY volume press. A wider
    /// labelled island ("Sound" + bar, matching the reference app) was
    /// tried in between and dropped at the user's request for glyph +
    /// percentage, the same shape as the power blip.
    public var isHUDLeading: Bool {
        activities.first?.id == Self.hudActivityID
    }

    /// `AppModel` inserts every device (output-route) record with this id.
    public static let deviceActivityID = "device"

    /// `AppModel` inserts a low mouse, keyboard or headset with this id
    /// (2027-01-02): its glyph left and its charge right, music or not.
    public static let lowPeripheralActivityID = "low-peripheral"

    /// `AppModel` inserts every power record with this id.
    public static let powerActivityID = "power"

    /// Which ear slot an activity draws in: the ears pop in again whenever
    /// it changes. The plug-in blip and the steady charging state share one
    /// (2026-10-22, user's call): they draw the same battery, and the blip
    /// running out redrew it, a third motion for one plug-in.
    public static func earSlot(forActivity id: String?) -> String {
        guard let id else { return "-" }
        return id == powerActivityID || id == chargingActivityID ? "battery" : id
    }

    /// A charging/battery blip leads: the plain one-activity island, glyph
    /// left (bolt or battery fill), percentage right, no words — the
    /// user's call (2026-09-28) after a labelled "Charging …… 95%" row was
    /// tried. Whatever is queued behind it waits; it used to fall into the
    /// two-slot layout over music with a grey dot for a glyph.
    public var isPowerLeading: Bool {
        activities.first?.id == Self.powerActivityID
    }

    /// A device blip leads. It never grows the island (user's call,
    /// 2026-09-28, after "External Headphones" landed in the two-slot
    /// layout over music): the island stays at one-activity size, and with
    /// music playing the artwork keeps the leading ear while the device's
    /// icon takes the trailing one for the blip's 3s — "what just
    /// connected" reads as a swap in the ear, not a slab with a caption.
    public var isDeviceLeading: Bool {
        activities.first?.id == Self.deviceActivityID
    }

    /// Tucked into the notch (2026-10-01): the shape is the bare notch
    /// (`metrics.retracted`; nothing at all on a virtual notch) whatever
    /// the state, without the state changing. The presenter tucks
    /// on lock and untucks on unlock, so the island grows back out of the
    /// notch with the arrival pop instead of just being there.
    public private(set) var isTucked = false

    public func setTucked(_ tucked: Bool) {
        isTucked = tucked
    }

    /// Whether the ears show something above the open card (2026-10-21):
    /// any leading activity but now-playing, whose artwork moves into the
    /// card; the "+N" pip; or a match's crests while the card shows
    /// something else. A match's own card open leaves both ears empty, the
    /// pip included, since the crest's ear never gives way to it. Mirrors
    /// the `.expanded` branches of `NotchRootView`'s `leadingEar` and
    /// `trailingEar`. On a pill the card grows its top strip back for
    /// exactly this (`NotchMetrics.cardTopBand`); on a MacBook the strip is
    /// always there and this changes nothing.
    public var earsShowAboveCard: Bool {
        guard state == .expanded else { return false }
        // The call card carries the app and the clock itself (2026-10-22).
        if panel == .call { return false }
        // A match's crests fly into its own card (2026-10-21): with that card
        // open both ears are empty, the "+N" pip included, since the crest's
        // ear never gives way to it.
        if score != nil { return panel != .liveActivity }
        if let first = activities.first, first.id != Self.mediaActivityID { return true }
        return overflowCount > 0
    }

    public var parameters: NotchShapeParameters {
        if isTucked { return metrics.retracted }
        switch state {
        case .hidden:
            return metrics.retracted
        case .peek:
            return metrics.peek
        case .activity:
            // One size for every activity, however many are queued
            // (2026-09-29): the "grow down when crowded" two-slot layout
            // was retired once HUD, power and device blips each learned to
            // own the island alone. The one thing that still grows the
            // compact island is a song-change caption, and only while
            // media itself leads.
            return hasCaption
                ? metrics.captioned(fitting: max(isLyricShowing ? Self.lyricWidth : captionWidth(caption), metrics.notchRect.width + 2 * leadingEarWidth))
                : metrics.oneActivity(earWidth: leadingEarWidth)
        case .expanded:
            if panel == .call, callPanel != nil { return metrics.callCard }
            if panel == .agents, let agentPanel { return metrics.agentCard(contentHeight: agentPanel.contentHeight, hasAsk: agentPanel.hero?.ask != nil) }
            return metrics.expanded(
                outputRows: panel == .media && isOutputPickerOpen ? outputs.count : 0,
                showsLyrics: isLyricsPanelShowing,
                earsShowing: earsShowAboveCard
            )
        }
    }

    public func setHovered(_ hovered: Bool) {
        setHovered(hovered, part: .island)
    }

    /// Which shape the pointer is over (2026-10-23): the island, or the tab
    /// beside it.
    public enum HoverPart: Sendable, Equatable {
        case island, tab
    }

    public private(set) var hoveredPart: HoverPart?

    public func setHovered(_ hovered: Bool, part: HoverPart) {
        let wasHovered = isHovered
        isHovered = hovered
        hoveredPart = hovered ? part : nil
        // Once the card is open a report only moves `hoveredPart`: the tab's
        // card is wide enough to sit under the pointer, and a report of the
        // island (once, or again) must not switch it to the lead's.
        let cardIsOpen = wasHovered && state == .expanded
        if hovered, !isPinnedOpen, !cardIsOpen {
            if part == .tab {
                if let tabPanel { panel = tabPanel }
            } else {
                if let leadPanel { panel = leadPanel }
            }
        }
        // Leaving puts the card back on now-playing for next time, unless
        // it is pinned where it is.
        if !hovered, !isPinnedOpen { panel = .media }
        recomputeState()
    }

    /// The lead's own card, which its hover opens: a live activity's, a GitHub
    /// item's (2026-10-22), an agent item's (2026-10-23), a call's (2026-10-22).
    private var leadPanel: Panel? {
        if isCallLeading, callPanel != nil { return .call }
        if isAnyAgentLeading, agentPanel != nil { return .agents }
        if isAnyGitHubLeading, githubPanel != nil { return .github }
        if leadHasCard { return .liveActivity }
        return nil
    }

    /// The shortcut's way in (2027-01-02): pins open the card a hover would
    /// open, or the first there is, and closes it the second time.
    public func toggleCard() {
        guard !isLocked, metrics.notchRect.width > 0 else { return }
        if state == .expanded, isPinnedOpen {
            dismiss()
            return
        }
        // One already open under the pointer stays on what it shows.
        if state != .expanded {
            guard let target = leadPanel ?? (media != nil ? .media : availablePanels.first) else { return }
            panel = target
        }
        isPinnedOpen = true
        recomputeState()
    }

    /// The screen is locked (`loginwindow` owns it). Look only (2026-10-21,
    /// user's call): everything shows as unlocked and hover opens the card,
    /// the now-playing one without its controls (`NotchRootView` reads this
    /// flag to strip them), but nothing can be operated: `tap()`, `click()`
    /// and `swipe(_:)` do nothing, `linkURL` is `nil` and `emit(_:)` drops
    /// every intent.
    public private(set) var isLocked = false

    public func setLocked(_ locked: Bool) {
        isLocked = locked
        recomputeState()
    }

    /// Pins the now-playing card open. A no-op without a card (2026-09-29:
    /// the expanded panel is only ever the card — a click on a lone blip
    /// used to pin open the pre-card title-and-bar layout around it) and
    /// without an island to expand (zero-width notch rect — no notch on
    /// this Mac, or a display-hot-plug gap; without that guard a pin
    /// latched `.expanded` with no window ever created to show it, and
    /// `recomputeState()`'s first line returned early on `.expanded`
    /// forever after — hover permanently inert).
    public func click() {
        guard !isLocked, metrics.notchRect.width > 0, media != nil else { return }
        isPinnedOpen = true
        state = .expanded
    }

    /// The tab item's own card, when its data exists (2026-10-23). A timer
    /// has none.
    private var tabPanel: Panel? {
        guard let tab else { return nil }
        switch tab.id {
        case Self.callActivityID: return callPanel != nil ? .call : nil
        case Self.agentActivityID, Self.agentWaitingActivityID, Self.agentRunActivityID:
            return agentPanel != nil ? .agents : nil
        case Self.githubActivityID, Self.githubRunActivityID: return githubPanel != nil ? .github : nil
        case Self.liveActivityID: return tab.score != nil || !tab.lines.isEmpty ? .liveActivity : nil
        case Self.mediaActivityID: return media != nil ? .media : nil
        default: return nil
        }
    }

    /// A click on the tab does its item's click: the music card pins, any
    /// other item opens its link. Locked, or with no tab showing: nothing.
    public func tapTab() {
        guard !isLocked, isTabShowing, let tab else { return }
        if tab.id == Self.mediaActivityID {
            click()
        } else if let url = tab.url {
            emit(.open(url))
        }
    }

    /// A click on the island (as opposed to the menu bar's "Toggle Panel",
    /// which is `click()`/`dismiss()` unconditionally):
    /// - on a hover-opened panel: nothing. The cursor already holds it
    ///   open; a click on its body is not a request, and turning it into a
    ///   pin made the panel outlive the hover for no reason the user could
    ///   see (the 2026-09-28 "click the notch, then…" report started here).
    ///   The panel's own buttons still get their taps first.
    /// - on a pinned panel: unpin. If the cursor is still there it stays
    ///   hover-open, so nothing visibly changes — but leaving now closes it.
    /// - otherwise: pin the card open, but only when there is a card; a
    ///   click on an empty peek or on a lone blip must not open an empty
    ///   slab (2026-09-29: nor the old title-and-bar list around the blip).
    public func tap() {
        // Look only on the lock screen (2026-10-21): nothing is a button.
        guard !isLocked else { return }
        if state == .expanded {
            if isPinnedOpen { dismiss() }
            return
        }
        // A blip that carries a link — a meeting reminder's join URL — is
        // a button for as long as it shows (2026-09-29): the click opens
        // the link, and wins over pinning the card behind it.
        if let url = linkURL {
            emit(.open(url))
            return
        }
        guard media != nil else { return }
        click()
    }

    /// The link a tap would open right now: the leading blip's while it
    /// shows; `nil` at `.expanded` (the panel's
    /// own buttons take clicks there). The view reads this to dip the
    /// content on press and show the link pointer — the island only
    /// looks like a button when it is one.
    public var linkURL: URL? {
        guard state != .expanded, !isLocked else { return nil }
        return activities.first?.url
    }

    /// Unpins. If the cursor is still over the island and there is media
    /// to show, `recomputeState()` lands straight back on `.expanded` —
    /// hover-opened, no longer pinned — because under the hover model the
    /// cursor being there IS the request to see the panel. Escape/click-
    /// outside/Toggle Panel therefore only visibly close a panel the
    /// cursor has already left, or one with nothing to hover open.
    public func dismiss() {
        guard state == .expanded else { return }
        isPinnedOpen = false
        panel = .media
        state = .hidden          // recomputeState restores peek/activity if warranted
        recomputeState()
    }

    /// True while the panel was opened by `click()` (a tap on the island,
    /// or the menu bar's "Toggle Panel") and not yet `dismiss()`ed. A
    /// pinned panel stays open whatever the cursor does; a hover-opened one
    /// is derived from `isHovered` every time and closes when the cursor
    /// leaves. Two distinct things, kept distinct: without this flag,
    /// `recomputeState()` could not tell "expanded because hovered" from
    /// "expanded because asked", and would either close a pinned panel on
    /// unhover or never close a hovered one.
    public private(set) var isPinnedOpen = false

    public func setActivityCount(_ count: Int) {
        activityCount = max(0, count)
        recomputeState()
    }

    public func setActivities(_ activities: [ActivityDisplay], overflow: Int, tab: ActivityDisplay? = nil) {
        let shapeBefore = parameters
        let blipBefore = leadingBlipKey
        let liveBefore = liveActivityDisplay
        let live: ActivityDisplay?
        if let first = activities.first, first.id == Self.liveActivityID {
            live = first
        } else if let tab, tab.id == Self.liveActivityID {
            live = tab
        } else {
            live = nil
        }
        if live?.score?.home.crest != liveBefore?.score?.home.crest {
            homeCrestImage = live?.score?.home.crest.flatMap(NSImage.init(data:))
        }
        if live?.score?.away.crest != liveBefore?.score?.away.crest {
            awayCrestImage = live?.score?.away.crest.flatMap(NSImage.init(data:))
        }
        if tab?.artwork != tabArtworkData {
            tabArtworkData = tab?.artwork
            tabArtworkImage = tab?.artwork.flatMap(NSImage.init(data:))
        }
        if tab?.score?.home.crest != tabCrestData {
            tabCrestData = tab?.score?.home.crest
            tabCrestImage = tabCrestData.flatMap(NSImage.init(data:))
        }
        let avatar = activities.first.flatMap { $0.id == Self.githubActivityID ? $0.artwork : nil }
        if avatar != githubAvatarData {
            githubAvatarData = avatar
            githubAvatarImage = avatar.flatMap(NSImage.init(data:))
        }
        let callIcon = activities.first.flatMap { $0.id == Self.callActivityID ? $0.artwork : nil }
        if callIcon != callIconData {
            callIconData = callIcon
            callIconImage = callIcon.flatMap(NSImage.init(data:))
        }
        self.activities = activities
        // Waiting since 2026-10-23, running too since 2026-11-18 (user's call):
        // each time the tab's agent changes into either, not on a refresh.
        if let id = tab?.id, id != self.tab?.id, id == Self.agentWaitingActivityID || id == Self.agentRunActivityID {
            tabAttention += 1
        }
        self.tab = tab
        if panel == .liveActivity, !hasPanelContent { leaveMissingPanel() }
        self.overflowCount = max(0, overflow)
        setActivityCount(activities.count + max(0, overflow))
        // A blip landing on an island that does not change shape — the
        // charger going in while music shows, say — gets no growth spring
        // to announce it. Count it, and the view pulses the whole island.
        if let key = leadingBlipKey, key != blipBefore, parameters == shapeBefore {
            blipPulse += 1
        }
    }

    /// Bumped each time a blip (HUD, power, device) arrives WITHOUT the
    /// island changing shape (2026-09-29, user's report: "not working on
    /// plug" — with music playing the island was already there at the same
    /// size, so nothing moved). `NotchRootView` scales the island up ~5%
    /// from its top edge and springs back on every change of this.
    public private(set) var blipPulse = 0

    /// The scoreline's crests, decoded once per change — the view must
    /// not decode a PNG on every body pass.
    public private(set) var homeCrestImage: NSImage?
    public private(set) var awayCrestImage: NSImage?
    /// A GitHub blip's avatar (2026-10-22), decoded once per change like
    /// the crests; `nil` when no GitHub blip leads or it has none.
    public private(set) var githubAvatarImage: NSImage?
    private var githubAvatarData: Data?

    /// The leading call's app icon (2026-10-22), decoded once per change:
    /// its clock republishes the record every second.
    public private(set) var callIconImage: NSImage?
    private var callIconData: Data?

    /// The second live item, in the tab beside the island (2026-10-23).
    public private(set) var tab: ActivityDisplay?
    /// Counts the times the tab's agent started waiting for the user
    /// (2026-10-23): the view pulses the bubble once for each.
    public private(set) var tabAttention = 0

    /// The tab's artwork and crest, decoded once per change like the call's icon.
    public private(set) var tabArtworkImage: NSImage?
    public private(set) var tabCrestImage: NSImage?
    private var tabArtworkData: Data?
    private var tabCrestData: Data?

    /// The tab shows at activity size only: hidden, peek, expanded and
    /// tucked hide it.
    public var isTabShowing: Bool { tab != nil && state == .activity && !isTucked }

    public var tabParameters: NotchTabParameters {
        isTabShowing ? metrics.tab : metrics.tabTucked
    }

    /// Identity of the leading blip, if the leading activity is one.
    /// Title included so plug → unplug (same id, new title) pulses again.
    /// Of a call, only its ended moment is a blip (2026-10-22): the call
    /// itself, a hand-over or its return after a blip never pulse. A running
    /// agent is one too (2026-11-18, user's call): its title holds the name
    /// or count, not the clock, so only a new run or a changed count pulses.
    private var leadingBlipKey: String? {
        guard let first = activities.first else { return nil }
        let isCallEnding = first.id == Self.callActivityID && first.symbolName == "phone.down.fill"
        guard isCallEnding
                || [Self.hudActivityID, Self.powerActivityID, Self.deviceActivityID, Self.agentRunActivityID].contains(first.id)
        else { return nil }
        return "\(first.id)|\(first.title)"
    }

    /// Does NOT touch `state`/`activityCount` itself — `AppModel` drives
    /// those the usual way, via `setActivities`, by inserting a sticky
    /// activity of kind `.media` into the same `ActivityQueue` every other
    /// kind goes through. This just carries the richer presentation data
    /// (artwork, elapsed/duration) that activity's plain title/detail can't.
    /// `media.artwork` decoded exactly once per change. The views used to
    /// call `NSImage(data:)` in their bodies, i.e. once a second while
    /// playing (every position tick rebuilds `media`) and again on every
    /// scrub update (review, 2026-09-29).
    public private(set) var mediaArtworkImage: NSImage?

    public func setMedia(_ media: MediaPresentation?) {
        if media?.artwork != self.media?.artwork {
            mediaArtworkImage = media?.artwork.flatMap(NSImage.init(data:))
        }
        // A pin is a pin on the now-playing card (2026-09-29): when the
        // player quits or crashes and takes the card with it, the pin goes
        // too, so the island falls back to a blip, a peek or idle instead
        // of holding a 356x168 slab with nothing in it. Only the card's
        // DEPARTURE releases it — nil-to-nil is stream noise (a disallowed
        // source's diff, say) and must not unpin a blip's own detail panel.
        let cardWentAway = self.media != nil && media == nil
        self.media = media
        if cardWentAway { isPinnedOpen = false }
        // Media is what hover opens (see `recomputeState`), so media
        // arriving under a cursor already parked on the island must open
        // the panel, and media going away must close a hover-opened one.
        recomputeState()
    }


    /// Forwards a panel-originated command out to `onIntent`. Public so the
    /// view layer (`MediaPanelView`, `NotchRootView`'s ears) can call it
    /// without knowing who — if anyone — is listening.
    public func emit(_ intent: NotchIntent) {
        // The one gate for the card's buttons on the lock screen
        // (2026-10-21): play/pause, skip, the scrubber, the star, the
        // outputs, a calendar row, the Live Activity's press.
        guard !isLocked else { return }
        onIntent?(intent)
    }

    /// A pinned panel outranks everything. Otherwise hover opens the panel
    /// whenever there is media to put in it — the now-playing card is the
    /// one expanded surface with controls, so it is the one worth opening
    /// for; a lone HUD or battery blip already says everything in its ears,
    /// and hovering it must not balloon it into a 168pt slab. Below that,
    /// activities outrank hover, and hover with nothing to show is the
    /// small peek.
    ///
    /// Hover-driven expansion is DERIVED here on every call, never latched:
    /// that is what makes the cursor leaving close it (`setHovered(false)`
    /// lands here) and media stopping close it (`setMedia(nil)` lands here).
    /// No flicker risk at the boundary: every hover transition only ever
    /// grows the island (peek/activity -> expanded), so a cursor that was
    /// inside the small shape is still inside the big one.
    private func recomputeState() {
        if isPinnedOpen {
            state = .expanded
        } else if isHovered, hoveredPart == .tab, activityCount > 0, state != .expanded, panel != tabPanel {
            // The pointer is on a tab whose item has no card (or no data for
            // it): hover keeps the island at activity size, never expands.
            // Only while there is an activity to be that size for.
            state = .activity
        } else if isHovered, media != nil {
            state = .expanded
        } else if isHovered, panel == .calendar, calendarMode != nil {
            // The calendar mode: what hover opens with nothing else to
            // show, or swiped to from another card.
            state = .expanded
        } else if isHovered, panel == .liveActivity, hasCard {
            state = .expanded
        } else if isHovered, panel == .github, githubPanel != nil {
            state = .expanded
        } else if isHovered, panel == .call, callPanel != nil {
            state = .expanded
        } else if isHovered, panel == .agents, agentPanel != nil {
            state = .expanded
        } else if isHovered, hoveredPart != .tab, panel == .media, media == nil,
                  activityCount == 0 || onlyChargingIsShowing, calendarMode != nil {
            // Nothing playing and nothing in the ears, or only the charging
            // state: the calendar card, the way the reference app opens its
            // idle island (2026-10-26, user's call: the next-item preview
            // only repeated the card's first row). Here rather than on hover
            // entry, so music stopping or a blip ending under the pointer
            // lands on it too.
            panel = .calendar
            state = .expanded
        } else if activityCount > 0 {
            state = .activity
        } else if isHovered {
            state = .peek
        } else {
            state = .hidden
        }
        if state != .expanded || panel != .media { isOutputPickerOpen = false }
    }
}

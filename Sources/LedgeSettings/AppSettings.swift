import Foundation
import Observation

/// Everything the Settings window can change (2026-09-30), persisted in
/// `UserDefaults` and observable, so the island and the window agree
/// without either polling. Every setting has a default that matches how
/// the app behaved before there were settings: everything on.
@MainActor
@Observable
public final class AppSettings {
    public enum Key {
        public static let launchAtLogin = "launchAtLogin"
        public static let hoverDwell = "hoverDwell"
        public static let showsSongCaption = "showsSongCaption"
        public static let showsVolumeBrightness = "showsVolumeBrightness"
        public static let showsCapsLock = "showsCapsLock"
        public static let showsBattery = "showsBattery"
        public static let showsDevices = "showsDevices"
        public static let showsLowPeripherals = "showsLowPeripherals"
        public static let showsCalendarEvents = "showsCalendarEvents"
        public static let showsReminders = "showsReminders"
        public static let showsFocus = "showsFocus"
        public static let showsClockTimers = "showsClockTimers"
        public static let showsLiveActivities = "showsLiveActivities"
        public static let showsCalls = "showsCalls"
        public static let hiddenCallApps = "hiddenCallApps"
        public static let showsOnLockScreen = "showsOnLockScreen"
        public static let checksForUpdates = "checksForUpdates"
        public static let githubConnected = "githubConnected"
        public static let githubChecksFinished = "githubChecksFinished"
        public static let githubChecksRunning = "githubChecksRunning"
        public static let githubReviews = "githubReviews"
        public static let githubMerges = "githubMerges"
        public static let githubReviewRequests = "githubReviewRequests"
        public static let githubActions = "githubActions"
        public static let githubMyRuns = "githubMyRuns"
        public static let agentsEnabled = "agentsEnabled"
        public static let codexEnabled = "codexEnabled"
        public static let agentWaiting = "agentWaiting"
        public static let agentFinished = "agentFinished"
        public static let agentWorking = "agentWorking"
        public static let agentFailed = "agentFailed"
        public static let agentAnswers = "agentAnswers"
        public static let showsLongCommands = "showsLongCommands"
        public static let showsScriptProgress = "showsScriptProgress"
        public static let showsDownloads = "showsDownloads"
        public static let showsLyrics = "showsLyrics"
        public static let showsLyricsOnCard = "showsLyricsOnCard"
        public static let showsFloatingLyrics = "showsFloatingLyrics"
        public static let floatingLyricsCenter = "floatingLyricsCenter"
        public static let showsLyricLine = "showsLyricLine"
        public static let sweepsLyrics = "sweepsLyrics"
        public static let floatingLyricsSize = "floatingLyricsSize"
        public static let floatingLyricsShowsNext = "floatingLyricsShowsNext"
        public static let iconStyle = "iconStyle"
        public static let showsAudioVisualizer = "showsAudioVisualizer"
        public static let showsCreature = "showsCreature"
        public static let agentRunningStyle = "agentRunningStyle"
        public static let shortcuts = "shortcuts"
        public static let mediaSources = "mediaSources"
        /// Every source Settings has ever offered, so one added later
        /// (browsers, 2026-11-18) arrives on rather than silently off.
        public static let offeredMediaSources = "offeredMediaSources"
        public static let calendarLeadMinutes = "calendarLeadMinutes"
        public static let disabledCalendarIDs = "disabledCalendarIDs"
    }

    /// The music apps the island follows, by bundle identifier, with the
    /// names the window shows. The order is the window's order.
    public static let knownMusicSources: [(id: String, name: String)] = [
        ("com.apple.music", "Music"),
        ("com.spotify.client", "Spotify"),
        ("com.tidal.desktop", "TIDAL"),
        ("com.deezer.deezer-desktop", "Deezer"),
        ("com.github.th-ch.youtube-music", "YouTube Music"),
    ]

    /// Browsers whose video the island follows (2026-11-18).
    public static let knownBrowserSources: [(id: String, name: String)] = [
        ("com.apple.safari", "Safari"),
        ("com.google.chrome", "Chrome"),
        ("company.thebrowser.browser", "Arc"),
        ("company.thebrowser.dia", "Dia"),
        ("com.ardia.browser", "Ardia"),
        ("dev.serafim.fast", "Yab"),
        ("org.mozilla.firefox", "Firefox"),
        ("com.microsoft.edgemac", "Edge"),
        ("com.brave.browser", "Brave"),
    ]

    /// Video players the island follows (2027-01-02).
    public static let knownPlayerSources: [(id: String, name: String)] = [
        ("com.colliderli.iina", "IINA"),
        ("org.videolan.vlc", "VLC"),
        ("com.apple.quicktimeplayerx", "QuickTime Player"),
        ("com.firecore.infuse", "Infuse"),
    ]

    public static let knownMediaSources = knownMusicSources + knownPlayerSources + knownBrowserSources

    /// Hover dwell choices, in seconds: the island opens as soon as the
    /// cursor rests this long.
    public static let hoverDwellChoices: [(seconds: Double, name: String)] = [
        (0.0, "Immediately"), (0.2, "After a moment"), (0.5, "After half a second"),
    ]

    public static let calendarLeadChoices: [Int] = [1, 2, 5, 10, 15]

    @ObservationIgnored private let defaults: UserDefaults
    /// Fired after any change, once persisted — the app re-applies what
    /// cannot be checked at event time (the system HUD, the dwell, the
    /// lead time, the login item).
    @ObservationIgnored public var onChange: (() -> Void)?

    public var launchAtLogin: Bool { didSet { save(launchAtLogin, Key.launchAtLogin) } }
    public var hoverDwell: Double { didSet { save(hoverDwell, Key.hoverDwell) } }
    public var showsSongCaption: Bool { didSet { save(showsSongCaption, Key.showsSongCaption) } }
    public var showsVolumeBrightness: Bool { didSet { save(showsVolumeBrightness, Key.showsVolumeBrightness) } }
    public var showsCapsLock: Bool { didSet { save(showsCapsLock, Key.showsCapsLock) } }
    public var showsBattery: Bool { didSet { save(showsBattery, Key.showsBattery) } }
    public var showsDevices: Bool { didSet { save(showsDevices, Key.showsDevices) } }
    /// A mouse, keyboard or headset running low (2027-01-02).
    public var showsLowPeripherals: Bool { didSet { save(showsLowPeripherals, Key.showsLowPeripherals) } }
    public var showsCalendarEvents: Bool { didSet { save(showsCalendarEvents, Key.showsCalendarEvents) } }
    public var showsReminders: Bool { didSet { save(showsReminders, Key.showsReminders) } }
    public var showsFocus: Bool { didSet { save(showsFocus, Key.showsFocus) } }
    public var showsClockTimers: Bool { didSet { save(showsClockTimers, Key.showsClockTimers) } }
    public var showsLiveActivities: Bool { didSet { save(showsLiveActivities, Key.showsLiveActivities) } }
    /// Calls on the island (2026-10-22): the app on the mic and how long.
    public var showsCalls: Bool { didSet { save(showsCalls, Key.showsCalls) } }
    /// Apps marked "Not a call" on the call card, by bundle id, in the
    /// order they were hidden (2026-10-22).
    public var hiddenCallApps: [String] { didSet { save(hiddenCallApps, Key.hiddenCallApps) } }
    /// The island over the lock screen, look only (2026-10-21).
    public var showsOnLockScreen: Bool { didSet { save(showsOnLockScreen, Key.showsOnLockScreen) } }
    /// Asks GitHub once a day for a newer Ledge (2026-10-22).
    public var checksForUpdates: Bool { didSet { save(checksForUpdates, Key.checksForUpdates) } }
    /// GitHub on the island (2026-10-22): off until the user connects.
    public var githubConnected: Bool { didSet { save(githubConnected, Key.githubConnected) } }
    /// The moments the island tells, each on by default.
    public var githubChecksFinished: Bool { didSet { save(githubChecksFinished, Key.githubChecksFinished) } }
    public var githubChecksRunning: Bool { didSet { save(githubChecksRunning, Key.githubChecksRunning) } }
    public var githubReviews: Bool { didSet { save(githubReviews, Key.githubReviews) } }
    public var githubMerges: Bool { didSet { save(githubMerges, Key.githubMerges) } }
    public var githubReviewRequests: Bool { didSet { save(githubReviewRequests, Key.githubReviewRequests) } }
    /// The card's Re-run and Merge (2027-01-02): off until the user wants Ledge
    /// to change anything on GitHub.
    public var githubActions: Bool { didSet { save(githubActions, Key.githubActions) } }
    public var githubMyRuns: Bool { didSet { save(githubMyRuns, Key.githubMyRuns) } }
    /// Claude Code sessions on the island (2026-10-23): off until the user
    /// switches it on, which puts Ledge's hooks into Claude's settings.
    public var agentsEnabled: Bool { didSet { save(agentsEnabled, Key.agentsEnabled) } }
    /// Codex's sessions too (2027-01-02): off until the user switches it on,
    /// which edits `~/.codex/hooks.json`.
    public var codexEnabled: Bool { didSet { save(codexEnabled, Key.codexEnabled) } }
    public var followsAgents: Bool { agentsEnabled || codexEnabled }
    /// The moments the island tells, each on by default.
    public var agentWaiting: Bool { didSet { save(agentWaiting, Key.agentWaiting) } }
    public var agentFinished: Bool { didSet { save(agentFinished, Key.agentFinished) } }
    public var agentWorking: Bool { didSet { save(agentWorking, Key.agentWorking) } }
    public var agentFailed: Bool { didSet { save(agentFailed, Key.agentFailed) } }
    /// Allow and Deny on the agents card (2027-01-02): the permission hook
    /// waits for the island's answer, beside Claude's own dialog.
    public var agentAnswers: Bool { didSet { save(agentAnswers, Key.agentAnswers) } }
    /// Long terminal commands on the island (2026-10-23): off until the user
    /// switches it on, which puts Ledge's block into `~/.zshrc`.
    public var showsLongCommands: Bool { didSet { save(showsLongCommands, Key.showsLongCommands) } }
    /// Progress from scripts (2027-01-02): off until the user switches it on,
    /// which puts a `ledge` command into `~/.local/bin`.
    public var showsScriptProgress: Bool { didSet { save(showsScriptProgress, Key.showsScriptProgress) } }
    /// Browsers' downloads into ~/Downloads (2027-01-02).
    public var showsDownloads: Bool { didSet { save(showsDownloads, Key.showsDownloads) } }
    /// The line being sung, under the notch (2027-01-02): off until switched on,
    /// since each song's title and artist go to a public database for it.
    public var showsLyrics: Bool { didSet { save(showsLyrics, Key.showsLyrics) } }
    /// With lyrics on, the words under the open card's controls too (2027-01-02).
    public var showsLyricsOnCard: Bool { didSet { save(showsLyricsOnCard, Key.showsLyricsOnCard) } }
    /// With lyrics on, the words on the screen itself (2027-01-02).
    public var showsFloatingLyrics: Bool { didSet { save(showsFloatingLyrics, Key.showsFloatingLyrics) } }
    /// The line under the closed island, and the light along the line being sung.
    public var showsLyricLine: Bool { didSet { save(showsLyricLine, Key.showsLyricLine) } }
    public var sweepsLyrics: Bool { didSet { save(sweepsLyrics, Key.sweepsLyrics) } }
    public var floatingLyricsSize: LyricsSize { didSet { save(floatingLyricsSize.rawValue, Key.floatingLyricsSize) } }
    public var floatingLyricsShowsNext: Bool { didSet { save(floatingLyricsShowsNext, Key.floatingLyricsShowsNext) } }
    /// Icons, rings and lines by hand or plain, everywhere (2027-01-02).
    public var iconStyle: IconStyle { didSet { save(iconStyle.rawValue, Key.iconStyle) } }
    /// Where the user dragged those to, x then y; nil until they do.
    public var floatingLyricsCenter: [Double]? { didSet { save(floatingLyricsCenter, Key.floatingLyricsCenter) } }
    /// Bars that move with the sound, in the ear and behind the card
    /// (2026-12-16): off until the user switches it on, which is when macOS
    /// asks to let Ledge hear system audio.
    public var showsAudioVisualizer: Bool { didSet { save(showsAudioVisualizer, Key.showsAudioVisualizer) } }
    /// A tiny creature in the right ear while music leads (2026-12-16), in place
    /// of the bars or the output glyph: off until the user picks it.
    public var showsCreature: Bool { didSet { save(showsCreature, Key.showsCreature) } }
    /// How a running agent shows in the island and its tab (2026-12-16): Claude's
    /// mark, as before, or a ring that spins. The mark until the user picks.
    public var agentRunningStyle: AgentRunningStyle { didSet { save(agentRunningStyle.rawValue, Key.agentRunningStyle) } }
    /// Global shortcuts (2027-01-02): none until the user picks them.
    public private(set) var shortcuts: [ShortcutAction: KeyShortcut] {
        didSet {
            let named = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
            save((try? JSONEncoder().encode(named)) ?? Data(), Key.shortcuts)
        }
    }
    /// While Settings waits for the keys of one, none of them fires.
    public var isRecordingShortcut = false { didSet { onChange?() } }

    /// One set of keys does one thing: the action that had them loses them.
    public func setShortcut(_ shortcut: KeyShortcut?, for action: ShortcutAction) {
        var changed = shortcuts.filter { shortcut == nil || $0.value != shortcut }
        changed[action] = shortcut
        shortcuts = changed
    }

    /// Enabled music apps' bundle identifiers.
    public var mediaSources: Set<String> { didSet { save(Array(mediaSources).sorted(), Key.mediaSources) } }
    public var calendarLeadMinutes: Int { didSet { save(calendarLeadMinutes, Key.calendarLeadMinutes) } }
    /// Calendars and reminder lists switched off, by identifier — so a
    /// calendar added later is on until the user says otherwise.
    public var disabledCalendarIDs: Set<String> { didSet { save(Array(disabledCalendarIDs).sorted(), Key.disabledCalendarIDs) } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        launchAtLogin = defaults.object(forKey: Key.launchAtLogin) as? Bool ?? true
        hoverDwell = defaults.object(forKey: Key.hoverDwell) as? Double ?? 0.2
        showsSongCaption = defaults.object(forKey: Key.showsSongCaption) as? Bool ?? true
        showsVolumeBrightness = defaults.object(forKey: Key.showsVolumeBrightness) as? Bool ?? true
        showsCapsLock = defaults.object(forKey: Key.showsCapsLock) as? Bool ?? true
        showsBattery = defaults.object(forKey: Key.showsBattery) as? Bool ?? true
        showsDevices = defaults.object(forKey: Key.showsDevices) as? Bool ?? true
        showsLowPeripherals = defaults.object(forKey: Key.showsLowPeripherals) as? Bool ?? true
        showsCalendarEvents = defaults.object(forKey: Key.showsCalendarEvents) as? Bool ?? true
        showsReminders = defaults.object(forKey: Key.showsReminders) as? Bool ?? true
        showsFocus = defaults.object(forKey: Key.showsFocus) as? Bool ?? true
        showsClockTimers = defaults.object(forKey: Key.showsClockTimers) as? Bool ?? true
        showsLiveActivities = defaults.object(forKey: Key.showsLiveActivities) as? Bool ?? true
        showsCalls = defaults.object(forKey: Key.showsCalls) as? Bool ?? true
        hiddenCallApps = defaults.object(forKey: Key.hiddenCallApps) as? [String] ?? []
        showsOnLockScreen = defaults.object(forKey: Key.showsOnLockScreen) as? Bool ?? true
        checksForUpdates = defaults.object(forKey: Key.checksForUpdates) as? Bool ?? true
        githubConnected = defaults.object(forKey: Key.githubConnected) as? Bool ?? false
        githubChecksFinished = defaults.object(forKey: Key.githubChecksFinished) as? Bool ?? true
        githubChecksRunning = defaults.object(forKey: Key.githubChecksRunning) as? Bool ?? true
        githubReviews = defaults.object(forKey: Key.githubReviews) as? Bool ?? true
        githubMerges = defaults.object(forKey: Key.githubMerges) as? Bool ?? true
        githubReviewRequests = defaults.object(forKey: Key.githubReviewRequests) as? Bool ?? true
        githubActions = defaults.object(forKey: Key.githubActions) as? Bool ?? false
        githubMyRuns = defaults.object(forKey: Key.githubMyRuns) as? Bool ?? true
        agentsEnabled = defaults.object(forKey: Key.agentsEnabled) as? Bool ?? false
        codexEnabled = defaults.object(forKey: Key.codexEnabled) as? Bool ?? false
        agentWaiting = defaults.object(forKey: Key.agentWaiting) as? Bool ?? true
        agentFinished = defaults.object(forKey: Key.agentFinished) as? Bool ?? true
        agentWorking = defaults.object(forKey: Key.agentWorking) as? Bool ?? true
        agentFailed = defaults.object(forKey: Key.agentFailed) as? Bool ?? true
        agentAnswers = defaults.object(forKey: Key.agentAnswers) as? Bool ?? true
        showsLongCommands = defaults.object(forKey: Key.showsLongCommands) as? Bool ?? false
        showsScriptProgress = defaults.object(forKey: Key.showsScriptProgress) as? Bool ?? false
        showsDownloads = defaults.object(forKey: Key.showsDownloads) as? Bool ?? true
        showsLyrics = defaults.object(forKey: Key.showsLyrics) as? Bool ?? false
        showsLyricsOnCard = defaults.object(forKey: Key.showsLyricsOnCard) as? Bool ?? true
        showsFloatingLyrics = defaults.object(forKey: Key.showsFloatingLyrics) as? Bool ?? false
        showsLyricLine = defaults.object(forKey: Key.showsLyricLine) as? Bool ?? true
        sweepsLyrics = defaults.object(forKey: Key.sweepsLyrics) as? Bool ?? true
        floatingLyricsSize = defaults.string(forKey: Key.floatingLyricsSize).flatMap(LyricsSize.init(rawValue:)) ?? .medium
        floatingLyricsShowsNext = defaults.object(forKey: Key.floatingLyricsShowsNext) as? Bool ?? true
        iconStyle = defaults.string(forKey: Key.iconStyle).flatMap(IconStyle.init(rawValue:)) ?? .drawn
        floatingLyricsCenter = defaults.object(forKey: Key.floatingLyricsCenter) as? [Double]
        showsAudioVisualizer = defaults.object(forKey: Key.showsAudioVisualizer) as? Bool ?? false
        showsCreature = defaults.object(forKey: Key.showsCreature) as? Bool ?? false
        agentRunningStyle = (defaults.string(forKey: Key.agentRunningStyle)).flatMap(AgentRunningStyle.init(rawValue:)) ?? .logo
        let named = (defaults.data(forKey: Key.shortcuts)).flatMap { try? JSONDecoder().decode([String: KeyShortcut].self, from: $0) } ?? [:]
        shortcuts = Dictionary(uniqueKeysWithValues: named.compactMap { name, keys in ShortcutAction(rawValue: name).map { ($0, keys) } })
        let known = Set(Self.knownMediaSources.map(\.id))
        if let stored = defaults.object(forKey: Key.mediaSources) as? [String] {
            // A list saved before the offered key existed was offered the music apps only.
            let offered = (defaults.object(forKey: Key.offeredMediaSources) as? [String]).map(Set.init)
                ?? Set(Self.knownMusicSources.map(\.id))
            mediaSources = Set(stored).union(known.subtracting(offered))
        } else {
            mediaSources = known
        }
        calendarLeadMinutes = defaults.object(forKey: Key.calendarLeadMinutes) as? Int ?? 5
        disabledCalendarIDs = Set((defaults.object(forKey: Key.disabledCalendarIDs) as? [String]) ?? [])
        // `didSet` does not run in init: record the arrivals by hand.
        save(Array(mediaSources).sorted(), Key.mediaSources)
        save(Array(known).sorted(), Key.offeredMediaSources)
    }

    public func isCalendarEnabled(_ id: String) -> Bool { !disabledCalendarIDs.contains(id) }

    public func setCalendar(_ id: String, enabled: Bool) {
        if enabled { disabledCalendarIDs.remove(id) } else { disabledCalendarIDs.insert(id) }
    }

    public func hideCallApp(_ bundleID: String) {
        if !hiddenCallApps.contains(bundleID) { hiddenCallApps.append(bundleID) }
    }

    public func unhideCallApp(_ bundleID: String) {
        hiddenCallApps.removeAll { $0 == bundleID }
    }

    public func isMediaSourceEnabled(_ id: String) -> Bool { mediaSources.contains(id) }

    public func setMediaSource(_ id: String, enabled: Bool) {
        if enabled { mediaSources.insert(id) } else { mediaSources.remove(id) }
    }

    /// Nil takes the key out.
    private func save(_ value: Any?, _ key: String) {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        onChange?()
    }
}


/// How icons are drawn (2027-01-02).
public enum IconStyle: String, CaseIterable, Sendable {
    case drawn
    case standard
}

/// How large the floating lyrics are (2027-01-02).
public enum LyricsSize: String, CaseIterable, Sendable {
    case small, medium, large

    public var points: Double {
        switch self {
        case .small: 22
        case .medium: 30
        case .large: 40
        }
    }
}

/// What a running agent looks like (2026-12-16).
public enum AgentRunningStyle: String, CaseIterable, Sendable {
    case logo
    case spinner
}

import AppKit
import SwiftUI
import LedgeSettings
import CalendarService
import SettingsKit

// The Settings panes (2026-10-22: moved out of SettingsWindow.swift and
// rebuilt around SettingsKit's rows and preview strips).

struct GeneralSettings: View {
    let settings: AppSettings
    let model: AppModel
    private var _director: State<PreviewDirector>
    private var director: PreviewDirector { _director.wrappedValue }

    init(settings: AppSettings, model: AppModel) {
        self.settings = settings
        self.model = model
        let director = PreviewDirector(scenes: [.hoverCard, .songCaption, .update], isOn: { $0.isOn(in: settings) })
        director.hoverDwell = settings.hoverDwell
        _director = State(initialValue: director)
    }

    var body: some View {
        Form {
            Section {
                PreviewStrip(director: director, height: PreviewStrip.tallHeight) { model.previewContent() }
                    .asPaneHeader()
            }
            Section {
                SettingsRow("Launch at login",
                            symbol: "power") {
                    Toggle("Launch at login", isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
                        .labelsHidden()
                }
                SettingsRow("Icon style", symbol: "pencil", scene: .hoverCard, director: director) {
                    Picker("Icon style", selection: Binding(get: { settings.iconStyle }, set: { settings.iconStyle = $0 })) {
                        Text("Hand-drawn").tag(IconStyle.drawn)
                        Text("Standard").tag(IconStyle.standard)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
            }
            Section {
                SettingsRow("Open the island on hover",
                            symbol: "cursorarrow.rays", scene: .hoverCard, director: director) {
                    Picker("Open the island on hover", selection: Binding(
                        get: { settings.hoverDwell },
                        set: { seconds in
                            settings.hoverDwell = seconds
                            director.hoverDwell = seconds
                            director.switchedOn(.hoverCard)
                        }
                    )) {
                        ForEach(AppSettings.hoverDwellChoices, id: \.seconds) { choice in
                            Text(choice.name).tag(choice.seconds)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SettingsRow("Song title on track change",
                            symbol: "music.note.list", scene: .songCaption, director: director) {
                    Toggle("Song title on track change",
                           isOn: playing(\.showsSongCaption, .songCaption, settings: settings, director: director))
                        .labelsHidden()
                }
            }
            Section {
                ForEach(ShortcutAction.allCases, id: \.self) { action in
                    SettingsRow(action.title, symbol: Self.symbol(action)) {
                        ShortcutRecorder(action: action, settings: settings)
                    }
                }
            } header: {
                Text("Shortcuts")
            }
            Section {
                SettingsRow("Check for updates",
                            symbol: "magnifyingglass", scene: .update, director: director) {
                    Toggle("Check for updates", isOn: playing(\.checksForUpdates, .update, settings: settings, director: director))
                        .labelsHidden()
                }
            }
        }
    }
}

extension GeneralSettings {
    static func symbol(_ action: ShortcutAction) -> String {
        switch action {
        case .openCard:  "arrow.up.left.and.arrow.down.right"
        case .goToAgent: "arrowshape.turn.up.right.fill"
        case .muteCall:  "mic.slash.fill"
        }
    }
}

struct IslandSettings: View {
    let settings: AppSettings
    let model: AppModel
    private var _director: State<PreviewDirector>
    private var director: PreviewDirector { _director.wrappedValue }

    init(settings: AppSettings, model: AppModel) {
        self.settings = settings
        self.model = model
        _director = State(initialValue: PreviewDirector(
            scenes: [.volume, .brightness, .capsLock, .battery, .headphones, .lowPeripheral, .focus, .timer, .call, .longCommand, .scriptProgress, .download,
                     .liveActivity, .meeting, .reminder, .lockScreen],
            isOn: { $0.isOn(in: settings) }
        ))
    }

    var body: some View {
        Form {
            Section {
                PreviewStrip(director: director, height: PreviewStrip.shortHeight,
                             options: .init(leadMinutes: settings.calendarLeadMinutes)) { model.previewContent() }
                    .asPaneHeader()
            }
            Section {
                row("Volume and brightness",
                    "speaker.wave.2.fill", \.showsVolumeBrightness, .volume)
                row("Caps Lock",
                    "capslock.fill", \.showsCapsLock, .capsLock)
            } header: {
                Text("Keys")
            } footer: {
                Text("Volume and brightness need Accessibility.")
            }
            Section {
                row("Battery and charging",
                    "battery.100percent.bolt", \.showsBattery, .battery)
                row("Headphones and speakers",
                    "headphones", \.showsDevices, .headphones)
                row("Low mouse, keyboard or headset",
                    "battery.25percent", \.showsLowPeripherals, .lowPeripheral)
                row("Focus",
                    "moon.fill", \.showsFocus, .focus)
                row("Clock timers and stopwatch",
                    "timer", \.showsClockTimers, .timer)
                row("Calls",
                    "phone.fill", \.showsCalls, .call)
                row("Long commands", "hourglass", \.showsLongCommands, .longCommand,
                    detail: model.longCommandsProblem)
                row("Downloads", "arrow.down.circle", \.showsDownloads, .download)
                row("Progress from scripts", "chart.bar.fill", \.showsScriptProgress, .scriptProgress,
                    detail: model.scriptProgressProblem ?? "~/.local/bin/ledge progress 40 \"Deploy\"")
            } header: {
                Text("What happens on the Mac")
            } footer: {
                Text("Long commands adds a marked block to ~/.zshrc, with a backup.")
            }
            if !settings.hiddenCallApps.isEmpty {
                Section {
                    ForEach(settings.hiddenCallApps, id: \.self) { bundleID in
                        SettingsRow(Self.appName(bundleID), scene: .call, director: director) {
                            AppIcon(bundleIdentifier: bundleID)
                        } control: {
                            Button {
                                settings.unhideCallApp(bundleID)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help("Show its calls again")
                        }
                    }
                } header: {
                    Text("Not calls")
                } footer: {
                    Text("Apps not counted as calls. Remove one to show it again.")
                }
            }
            Section {
                row("Live Activities",
                    "iphone", \.showsLiveActivities, .liveActivity)
            } header: {
                Text("From the iPhone")
            } footer: {
                Text("The crests need Screen Recording.")
            }
            Section {
                row("Calendar events",
                    "calendar.badge.clock", \.showsCalendarEvents, .meeting)
                row("Reminders with a time",
                    "checklist", \.showsReminders, .reminder)
            } header: {
                Text("Coming up")
            }
            Section {
                row("Show on the lock screen",
                    "lock.fill", \.showsOnLockScreen, .lockScreen)
            } header: {
                Text("Lock screen")
            } footer: {
                Text("Meeting and reminder titles show to anyone at the Mac.")
            }
        }
    }

    /// A hidden call app's name, from the app itself when it is installed.
    private static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private func row(_ title: String, _ symbol: String,
                     _ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>, _ scene: PreviewScene,
                     detail: String? = nil) -> some View {
        SettingsRow(title, detail: detail, symbol: symbol, scene: scene, director: director) {
            Toggle(title, isOn: playing(keyPath, scene, settings: settings, director: director))
                .labelsHidden()
        }
    }
}

struct MediaSettings: View {
    let settings: AppSettings
    let model: AppModel
    private var _director: State<PreviewDirector>
    private var director: PreviewDirector { _director.wrappedValue }

    init(settings: AppSettings, model: AppModel) {
        self.settings = settings
        self.model = model
        _director = State(initialValue: PreviewDirector(scenes: [.nowPlaying, .lyrics], isOn: { $0.isOn(in: settings) }))
    }

    var body: some View {
        let content = model.previewContent()
        return Form {
            Section {
                PreviewStrip(director: director, height: PreviewStrip.shortHeight) { model.previewContent() }
                    .asPaneHeader()
            }
            Section {
                SettingsRow("Audio visualizer", detail: model.audioVisualizerStatus, symbol: "waveform", scene: .nowPlaying, director: director) {
                    Toggle("Audio visualizer", isOn: playing(\.showsAudioVisualizer, .nowPlaying, settings: settings, director: director))
                        .labelsHidden()
                }
                SettingsRow("Creature in the ear", symbol: "pawprint.fill", scene: .nowPlaying, director: director) {
                    Toggle("Creature in the ear", isOn: playing(\.showsCreature, .nowPlaying, settings: settings, director: director))
                        .labelsHidden()
                }
                SettingsRow("Lyrics", detail: "Sends each song's title, artist, album and length to lrclib.net.",
                            symbol: "quote.bubble.fill", scene: .lyrics, director: director) {
                    Toggle("Lyrics", isOn: playing(\.showsLyrics, .lyrics, settings: settings, director: director))
                        .labelsHidden()
                }
            } footer: {
                Text("macOS asks once to let Ledge hear system audio. No sound is recorded or sent.")
            }
            // Ways to show the lyrics: nothing to choose without them.
            if settings.showsLyrics {
                Section {
                    lyricsRow("Line under the notch", "text.aligncenter", \.showsLyricLine)
                    lyricsRow("Lyrics on the open card", "text.below.photo.fill", \.showsLyricsOnCard)
                    lyricsRow("Light follows the singing", "lightbulb.fill", \.sweepsLyrics,
                              detail: "Letter by letter, at a guessed pace. Off uses less processor.")
                } header: {
                    Text("Lyrics")
                }
                Section {
                    lyricsRow("Floating lyrics", "dock.rectangle", \.showsFloatingLyrics,
                              detail: "On the screen while music plays. Hold ⌘ and drag to move them.")
                    if settings.showsFloatingLyrics {
                        SettingsRow("Text size", symbol: "textformat.size") {
                            Picker("Text size", selection: Binding(get: { settings.floatingLyricsSize }, set: { settings.floatingLyricsSize = $0 })) {
                                Text("Small").tag(LyricsSize.small)
                                Text("Medium").tag(LyricsSize.medium)
                                Text("Large").tag(LyricsSize.large)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .fixedSize()
                        }
                        lyricsRow("Show the next line", "text.line.last.and.arrowtriangle.forward", \.floatingLyricsShowsNext)
                        SettingsRow("Position", symbol: "arrow.uturn.backward") {
                            Button("Reset") { settings.floatingLyricsCenter = nil }
                                .disabled(settings.floatingLyricsCenter == nil)
                        }
                    }
                } header: {
                    Text("Floating lyrics")
                }
            }
            Section {
                sourceRows(AppSettings.knownMusicSources, content: content)
            } header: {
                Text("Now playing from")
            }
            Section {
                sourceRows(AppSettings.knownPlayerSources + AppSettings.knownBrowserSources, content: content)
            } header: {
                Text("Video from")
            }
        }
    }

    private func lyricsRow(_ title: String, _ symbol: String, _ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>,
                           detail: String? = nil) -> some View {
        SettingsRow(title, detail: detail, symbol: symbol) {
            Toggle(title, isOn: Binding(get: { settings[keyPath: keyPath] }, set: { settings[keyPath: keyPath] = $0 }))
                .labelsHidden()
        }
    }

    /// One switch per source, with its icon and status.
    private func sourceRows(_ sources: [(id: String, name: String)], content: PreviewContent) -> some View {
        ForEach(sources, id: \.id) { source in
            SettingsRow(source.name, detail: status(of: source.id, content: content),
                        scene: .nowPlaying, director: director) {
                AppIcon(bundleIdentifier: source.id)
            } control: {
                Toggle(source.name, isOn: Binding(
                    get: { settings.isMediaSourceEnabled(source.id) },
                    set: { on in
                        settings.setMediaSource(source.id, enabled: on)
                        if on { director.switchedOn(.nowPlaying) }
                    }
                ))
                .labelsHidden()
            }
        }
    }

    /// "Playing now", "Installed" or "Not installed".
    private func status(of bundleIdentifier: String, content: PreviewContent) -> String {
        if content.mediaSource == bundleIdentifier, content.media?.isPlaying == true { return "Playing now." }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) == nil
            ? "Not installed." : "Installed."
    }
}

/// An app's own icon, or a plain tile when it is not installed (2026-10-22).
struct AppIcon: View {
    let bundleIdentifier: String

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 22, height: 22)
        } else {
            SettingsIcon(symbol: "app.dashed", size: 22)
        }
    }
}

struct CalendarSettings: View {
    let settings: AppSettings
    let model: AppModel
    private var _director: State<PreviewDirector>
    private var director: PreviewDirector { _director.wrappedValue }

    init(settings: AppSettings, model: AppModel) {
        self.settings = settings
        self.model = model
        _director = State(initialValue: PreviewDirector(scenes: [.meeting, .reminder], isOn: { $0.isOn(in: settings) }))
    }

    var body: some View {
        let calendars = model.availableCalendars
        let events = CalendarInfo.grouped(calendars.filter { $0.kind == .event })
        let lists = CalendarInfo.grouped(calendars.filter { $0.kind == .reminder })
        Form {
            Section {
                PreviewStrip(director: director, height: PreviewStrip.shortHeight,
                             options: .init(leadMinutes: settings.calendarLeadMinutes)) { model.previewContent() }
                    .asPaneHeader()
            }
            Section {
                SettingsRow("Remind me before an event",
                            symbol: "bell.badge.fill", scene: .meeting, director: director) {
                    Picker("Remind me before an event", selection: Binding(
                        get: { settings.calendarLeadMinutes },
                        set: { minutes in
                            settings.calendarLeadMinutes = minutes
                            director.switchedOn(.meeting)
                        }
                    )) {
                        ForEach(AppSettings.calendarLeadChoices, id: \.self) { minutes in
                            Text(minutes == 1 ? "1 minute" : "\(minutes) minutes").tag(minutes)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            if calendars.isEmpty {
                Section {
                    Text("Grant Calendars and Reminders access to choose which to follow.")
                        .foregroundStyle(.secondary)
                }
            }
            // One card per kind with the accounts as label rows inside it, in
            // one flat loop — not a section per account, and not a label
            // followed by a nested loop: both render unreliably in a grouped
            // Form on macOS (merged cards, the last row drawn under its card).
            if !events.isEmpty {
                Section {
                    ForEach(CalendarRow.rows(events)) { row in
                        switch row {
                        case .account(let title):
                            AccountLabel(title)
                        case .calendar(let calendar):
                            CalendarToggle(calendar: calendar, settings: settings, scene: .meeting, director: director)
                        }
                    }
                } header: {
                    Text("Calendars")
                }
            }
            if !lists.isEmpty {
                Section {
                    ForEach(CalendarRow.rows(lists)) { row in
                        switch row {
                        case .account(let title):
                            AccountLabel(title)
                        case .calendar(let list):
                            CalendarToggle(calendar: list, settings: settings, scene: .reminder, director: director)
                        }
                    }
                } header: {
                    Text("Reminder lists")
                }
            }
        }
    }
}

/// An account's name as a quiet label row inside the card.
struct AccountLabel: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 2)
    }
}

/// One row of a calendars card (2026-10-22): an account's label or one
/// calendar, so the card is one flat loop. A label followed by a nested loop
/// put the last calendar under its card, drawn as footer text.
private enum CalendarRow: Identifiable {
    case account(String)
    case calendar(CalendarInfo)

    var id: String {
        switch self {
        case .account(let title): return "account:\(title)"
        case .calendar(let calendar): return "calendar:\(calendar.id)"
        }
    }

    static func rows(_ groups: [(source: String, calendars: [CalendarInfo])]) -> [CalendarRow] {
        groups.flatMap { [CalendarRow.account($0.source)] + $0.calendars.map { CalendarRow.calendar($0) } }
    }
}

/// One calendar or list (2026-10-22): its colour, its name, its switch.
/// Pointing at it shows a meeting or reminder blip; a calendar added later
/// starts on.
struct CalendarToggle: View {
    let calendar: CalendarInfo
    let settings: AppSettings
    let scene: PreviewScene
    let director: PreviewDirector

    var body: some View {
        SettingsRow(calendar.title, scene: scene, director: director) {
            Circle()
                .fill(calendar.color.map { Color(red: $0.red, green: $0.green, blue: $0.blue) } ?? Color.secondary)
                .frame(width: 10, height: 10)
                .frame(width: 22, height: 22)
        } control: {
            Toggle(calendar.title, isOn: Binding(
                get: { settings.isCalendarEnabled(calendar.id) },
                set: { on in
                    settings.setCalendar(calendar.id, enabled: on)
                    if on { director.switchedOn(scene) }
                }
            ))
            .labelsHidden()
        }
    }
}

struct PermissionsSettings: View {
    let model: AppModel

    var body: some View {
        // Re-read every couple of seconds while the pane is up: a grant
        // made in System Settings shows here without a relaunch.
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            Form {
                // What the menu used to list above Quit (moved here
                // 2026-10-21), and only while something is wrong.
                let issues = model.issues
                if !issues.isEmpty {
                    Section("Needs attention") {
                        ForEach(issues) { issue in
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Color(nsColor: .systemOrange))
                                Text(issue.text)
                                Spacer()
                                if let fix = issue.fix {
                                    Button("Open Settings…") { fix() }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                Section {
                    ForEach(model.permissionRows) { row in
                        SettingsRow(row.name, detail: row.detail, symbol: Self.symbol(row.id)) {
                            HStack(spacing: 8) {
                                StatusPill(isOn: row.isGranted)
                                if !row.isGranted, let url = row.settingsURL {
                                    Button("Open Settings…") { NSWorkspace.shared.open(url) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Each permission's icon (2026-10-22).
    static func symbol(_ id: String) -> String {
        switch id {
        case "ax":     return "accessibility"
        case "cal":    return "calendar.badge.checkmark"
        case "fda":    return "externaldrive.fill"
        case "screen": return "rectangle.dashed.badge.record"
        default:       return "lock.fill"
        }
    }
}

/// About (2026-10-22): a header, and the way to the releases and the
/// source. The Updates section was added 2026-10-22; it only checks and
/// announces, never installs.
struct AboutSettings: View {
    let model: AppModel

    var body: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        return Form {
            Section {
                VStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 88, height: 88)
                    Text("Ledge").font(.title2.weight(.semibold))
                    Text("Version \(version)").foregroundStyle(.secondary)
                    Text("A companion for the notch.").font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            Section {
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    UpdateRow(model: model)
                }
            } header: {
                Text("Updates")
            }
            Section {
                SettingsRow("Latest release",
                            symbol: "shippingbox.fill") {
                    Button("Open") { open("https://github.com/dededemahendra/ledge/releases/latest") }
                }
                SettingsRow("Source code", detail: "github.com/dededemahendra/ledge",
                            symbol: "chevron.left.forwardslash.chevron.right") {
                    Button("Open") { open("https://github.com/dededemahendra/ledge") }
                }
            }
        }
    }

    private func open(_ address: String) {
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }
}

/// Settings › About › Updates (2026-10-22): what the last check found,
/// when, and a way to act on it.
struct UpdateRow: View {
    let model: AppModel

    var body: some View {
        let status = model.updateStatus
        SettingsRow(Self.title(status), detail: Self.detail(status),
                    symbol: "arrow.down.circle.fill") {
            switch status {
            case .available(let release, _):
                Button("Download") { NSWorkspace.shared.open(release.pageURL) }
            case .off, .checking:
                EmptyView()
            default:
                Button("Check now") { model.checkForUpdates() }
            }
        }
    }

    static func title(_ status: AppModel.UpdateStatus) -> String {
        switch status {
        case .notChecked:             return "Not checked yet"
        case .off:                    return "Checking is off"
        case .checking:               return "Checking…"
        case .upToDate:               return "Ledge is up to date"
        case .available(let r, _):    return "Version \(r.version) is available"
        case .failed:                 return "Could not check just now"
        }
    }

    static func detail(_ status: AppModel.UpdateStatus) -> String? {
        switch status {
        case .off:
            return "Turn it on in General."
        case .upToDate(let at), .available(_, let at), .failed(let at):
            let day: Date.FormatStyle.DateStyle = Calendar.current.isDateInToday(at) ? .omitted : .abbreviated
            return "Last checked at \(at.formatted(date: day, time: .shortened))."
        case .notChecked, .checking:
            return nil
        }
    }
}

/// A switch that plays its scene in the strip when it is turned on.
@MainActor
func playing(_ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>, _ scene: PreviewScene,
                     settings: AppSettings, director: PreviewDirector) -> Binding<Bool> {
    Binding(
        get: { settings[keyPath: keyPath] },
        set: { on in
            settings[keyPath: keyPath] = on
            if on { director.switchedOn(scene) }
        }
    )
}

/// A strip as the first section of a pane, without the section's card.
extension View {
    func asPaneHeader() -> some View {
        listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }
}

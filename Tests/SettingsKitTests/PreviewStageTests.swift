import Testing
import Foundation
@testable import SettingsKit
import NotchKit
import LedgeSettings
import HUDService
import GitHubService

@MainActor
private func island() -> NotchController {
    NotchController(metrics: NotchMetrics(notchRect: CGRect(x: 0, y: 0, width: 179, height: 32)), reduceMotion: true)
}

/// Every scene puts the island into a state that shows, and names itself.
@MainActor
@Test func everySceneShowsSomethingAndIsCaptioned() {
    for scene in PreviewScene.allCases {
        let c = island()
        let caption = PreviewStage.apply(scene, content: PreviewContent(), to: c)
        #expect(c.isVisible, "\(scene) left the island hidden")
        #expect(caption.title == scene.title)
    }
}

/// A sample says so; the user's own content does not.
@MainActor
@Test func aSampleIsLabelledAndTheUsersOwnIsNot() {
    let c = island()
    #expect(PreviewStage.apply(.battery, content: PreviewContent(), to: c).text
            == "Battery and charging · Sample: no battery on this Mac")
    #expect(c.activities.first?.compactText == "87%")
    let mine = PreviewStage.apply(.battery, content: PreviewContent(batteryPercent: 41), to: c)
    #expect(mine.sampleReason == nil && mine.text == "Battery and charging")
    #expect(c.activities.first?.compactText == "41%")
    #expect(PreviewStage.apply(.capsLock, content: PreviewContent(), to: c).sampleReason == nil,
            "Caps Lock has no content of its own to stand in for")
}

/// Blips are built from the app's own event types, so they are the real ones.
@MainActor
@Test func blipsMatchTheAppsOwnEvents() {
    let c = island()
    PreviewStage.apply(.volume, content: PreviewContent(volume: 0.3), to: c)
    #expect(c.activities.first?.symbolName == HUDEvent.volume(level: 0.3, muted: false).symbolName)
    #expect(c.activities.first?.barFill == 0.3)
    PreviewStage.apply(.headphones, content: PreviewContent(), to: c)
    #expect(c.activities.first?.parts?.count == 3, "the sample AirPods: left, right and case")
    PreviewStage.apply(.focus, content: PreviewContent(focus: .init(name: "Work", symbolName: "briefcase.fill", tintName: "blue")), to: c)
    #expect(c.activities.first?.compactText == "Work")
    #expect(c.activities.first?.tint == .system("blue"))
}

/// The meeting and reminder blips use the lead time and the item's caption.
@MainActor
@Test func calendarBlipsUseTheLeadTimeAndTheItemsCaption() {
    let c = island()
    PreviewStage.apply(.meeting, content: PreviewContent(), to: c, options: .init(leadMinutes: 10))
    #expect(c.activities.first?.compactText == "10m")
    #expect(c.captionText == PreviewSample.event.caption)
    PreviewStage.apply(.reminder, content: PreviewContent(), to: c)
    #expect(c.activities.first?.symbolName == "circle")
    #expect(c.activities.first?.tint == .color(red: 1, green: 0.58, blue: 0))
}

/// The media scenes: compact, captioned, opened as on hover, and locked.
@MainActor
@Test func mediaScenesPutTheIslandInTheirStates() {
    let c = island()
    PreviewStage.apply(.nowPlaying, content: PreviewContent(), to: c)
    #expect(c.state == .activity && c.media == PreviewSample.media)
    PreviewStage.apply(.songCaption, content: PreviewContent(), to: c)
    #expect(c.captionText == "Night Drive · The Islands")
    PreviewStage.apply(.hoverCard, content: PreviewContent(), to: c)
    #expect(c.state == .expanded)
    PreviewStage.apply(.lockScreen, content: PreviewContent(), to: c)
    #expect(c.isLocked && c.state == .activity && !c.isHovered)
}

/// Each scene starts from a clear island: nothing of the last one is left.
@MainActor
@Test func eachSceneStartsFromAClearIsland() {
    let c = island()
    PreviewStage.apply(.hoverCard, content: PreviewContent(), to: c)
    PreviewStage.apply(.volume, content: PreviewContent(), to: c)
    #expect(c.state == .activity && c.media == nil && c.captionText == nil && !c.isHovered)
}

/// A scene is on exactly when its option is.
@MainActor
@Test func aScenesSwitchIsItsOption() {
    let suite = "settingskit.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    let s = AppSettings(defaults: defaults)
    #expect(PreviewScene.allCases.filter { ![.longCommand, .scriptProgress, .lyrics].contains($0) }.allSatisfy { $0.isOn(in: s) }, "everything is on by default")
    #expect(!PreviewScene.longCommand.isOn(in: s), "it edits ~/.zshrc, so it waits for the user")
    #expect(!PreviewScene.scriptProgress.isOn(in: s), "it adds a command, so it waits too")
    #expect(!PreviewScene.lyrics.isOn(in: s), "it asks a server, so it waits too")
    s.showsBattery = false
    s.showsVolumeBrightness = false
    #expect(!PreviewScene.battery.isOn(in: s))
    #expect(!PreviewScene.volume.isOn(in: s) && !PreviewScene.brightness.isOn(in: s), "one switch for both")
    #expect(PreviewScene.nowPlaying.isOn(in: s) && PreviewScene.hoverCard.isOn(in: s), "no switch of their own")
}

/// The update scene: the real available version, or a labelled sample.
@MainActor
@Test func theUpdateSceneShowsTheVersionAndItsCaption() {
    let c = island()
    let sample = PreviewStage.apply(.update, content: PreviewContent(), to: c)
    #expect(sample.text == "Check for updates · Sample: no update out")
    #expect(c.activities.first?.compactText == "0.1.2")
    #expect(c.captionText == "Ledge 0.1.2 is available · Download")
    let real = PreviewStage.apply(.update, content: PreviewContent(availableUpdate: "0.2.0"), to: c)
    #expect(real.sampleReason == nil && c.activities.first?.compactText == "0.2.0")
}

@MainActor
@Test func theGitHubScenesShowTheirMoments() {
    let c = island()
    let checks = PreviewStage.apply(.githubChecks, content: PreviewContent(), to: c)
    #expect(checks.text == "Checks finished · Sample: not connected")
    #expect(c.activities.first?.id == NotchController.githubActivityID)
    #expect(c.activities.first?.compactText == "Failed")
    #expect(c.activities.first?.symbolName == "xmark")
    #expect(c.captionText == "Fix the date picker · test (macos) · web")
    _ = PreviewStage.apply(.githubRunning, content: PreviewContent(), to: c)
    #expect(c.activities.first?.id == NotchController.githubRunActivityID)
    #expect(c.activities.first?.compactText == "2:14")
    #expect(c.activities.first?.segments?.count == 6)
    _ = PreviewStage.apply(.githubRequests, content: PreviewContent(), to: c)
    #expect(c.captionText == "Tidy the footer · sam · site")
    _ = PreviewStage.apply(.githubRuns, content: PreviewContent(), to: c)
    #expect(c.captionText == "Deploy · web")
    let mine = GitHubPR(id: "PR_1", number: 4, title: "update notice", url: URL(string: "https://github.com/dede/ledge/pull/4")!, repo: "ledge")
    let real = PreviewStage.apply(.githubMerges, content: PreviewContent(pullRequest: mine), to: c)
    #expect(real.sampleReason == nil)
    #expect(c.captionText == "update notice · sam · ledge")
}

@MainActor
@Test func theGitHubScenesFollowTheirSwitches() {
    let settings = AppSettings(defaults: UserDefaults(suiteName: "ledge.tests.\(UUID().uuidString)")!)
    #expect(PreviewScene.githubReviews.isOn(in: settings))
    settings.githubReviews = false
    #expect(!PreviewScene.githubReviews.isOn(in: settings))
    #expect(PreviewScene.githubRunning.title == "Checks running")
}

@MainActor
@Test func theAgentScenesShowTheirMoments() {
    let c = island()
    let waiting = PreviewStage.apply(.agentWaiting, content: PreviewContent(), to: c)
    #expect(waiting.text == "Waiting for you · Sample: no session")
    #expect(c.activities.first?.id == NotchController.agentActivityID)
    #expect(c.activities.first?.compactText == "Allow?")
    #expect(c.captionText == "Ledge · Bash: make test")
    _ = PreviewStage.apply(.agentWorking, content: PreviewContent(), to: c)
    #expect(c.activities.first?.id == NotchController.agentRunActivityID)
    #expect(c.activities.first?.compactText == "4:12")
    #expect(c.activities.first?.badge == nil)
    _ = PreviewStage.apply(.agentFinished, content: PreviewContent(), to: c)
    #expect(c.activities.first?.id == NotchController.agentActivityID)
    #expect(c.activities.first?.compactText == "Done")
    #expect(c.captionText == "Ledge · 3m 20s")
    _ = PreviewStage.apply(.agentFailed, content: PreviewContent(), to: c)
    #expect(c.activities.first?.compactText == "Failed")
    #expect(c.captionText == "Ledge · Rate limited")
}

@MainActor
@Test func theAgentScenesFollowTheirSwitches() {
    let settings = AppSettings(defaults: UserDefaults(suiteName: "ledge.tests.\(UUID().uuidString)")!)
    #expect(PreviewScene.agentWaiting.isOn(in: settings))
    settings.agentWaiting = false
    #expect(!PreviewScene.agentWaiting.isOn(in: settings))
    #expect(PreviewScene.agentFinished.title == "Finished its turn")
}

/// The long-command scene: a pass, its time and its caption, as a sample.
@MainActor
@Test func theLongCommandSceneShowsAPassAndItsTime() {
    let c = island()
    let sample = PreviewStage.apply(.longCommand, content: PreviewContent(), to: c)
    #expect(sample.text == "Long commands · Sample: no long command yet")
    #expect(c.activities.first?.compactText == "1:20")
    #expect(c.captionText == "make test · 1m 20s")
}

/// The Agents pane's picker changes how a running agent shows, and the strip
/// shows the pick (2026-12-16).
@MainActor
@Test func theWorkingSceneFollowsTheRunningStyleOption() {
    let c = island()
    _ = PreviewStage.apply(.agentWorking, content: PreviewContent(), to: c, options: .init(agentRunsAsSpinner: true))
    #expect(c.agentRunsAsSpinner)
    _ = PreviewStage.apply(.agentWorking, content: PreviewContent(), to: c)
    #expect(!c.agentRunsAsSpinner)
}

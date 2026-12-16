import Testing
@testable import LiveActivityService

/// The iPhone's activities come through one renderer; the Mac's own (the
/// "System & App Protection Override" pill, 2026-12-16) have ids of their own and
/// must not be taken for a phone activity.
@MainActor
@Test func thePhonesActivityPillIsAPill() {
    #expect(PillLocator.isPill(identifier: "live-activity-pill-com.apple.chrono.WidgetRenderer-Activities"))
}

@MainActor
@Test func theMacsOwnActivityPillsAreNotTheIPhones() {
    #expect(!PillLocator.isPill(identifier: "live-activity-pill-com.apple.accessibility.AXVisualSupportAgent"))
    #expect(!PillLocator.isPill(identifier: "live-activity-pill-com.example.SomeMacApp"))
}

@MainActor
@Test func nothingElseInTheMenuBarIsAPill() {
    #expect(!PillLocator.isPill(identifier: nil))
    #expect(!PillLocator.isPill(identifier: ""))
    #expect(!PillLocator.isPill(identifier: "com.apple.menuextra.battery"))
    #expect(!PillLocator.isPill(identifier: "live-activity-pill-"))
}

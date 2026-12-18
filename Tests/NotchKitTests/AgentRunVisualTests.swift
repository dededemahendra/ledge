import Testing
@testable import NotchKit

@MainActor
@Test func aRunningAgentSpinsOnlyWhenTheSpinnerIsChosen() {
    #expect(AgentGlyph.visual(forActivity: NotchController.agentRunActivityID, spinner: true) == .spinner)
    #expect(AgentGlyph.visual(forActivity: NotchController.agentRunActivityID, spinner: false) == .logo)
}

@MainActor
@Test func waitingAndFinishedAgentsAlwaysKeepTheLogo() {
    for id in [NotchController.agentWaitingActivityID, NotchController.agentActivityID, "something-else"] {
        #expect(AgentGlyph.visual(forActivity: id, spinner: true) == .logo, "\(id)")
    }
}

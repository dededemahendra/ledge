import Testing
import Foundation
@testable import AgentWire

@Test func anAskIsAllOfItOrNothing() {
    #expect(AgentAsk.text(tool: "Bash", input: ["command": " make test\n"]) == "make test")
    #expect(AgentAsk.text(tool: "Read", input: ["file_path": "/p/a.swift"]) == "/p/a.swift")
    for tool in ["Edit", "MultiEdit", "Write"] {
        #expect(AgentAsk.text(tool: tool, input: ["file_path": "/p/a.swift"]) == nil, "the path hides the change")
    }
    for odd in ["ls \u{2800}x", "ls \u{3164}x", "ls a\u{0301}", "ls \u{0430}"] {
        #expect(AgentAsk.text(tool: "Bash", input: ["command": odd]) == nil)
    }
    #expect(AgentAsk.text(tool: "Bash", input: ["command": "ls\nrm -rf x"]) == nil)
    #expect(AgentAsk.text(tool: "Bash", input: ["command": String(repeating: "a", count: 111)]) == nil)
    #expect(AgentAsk.text(tool: "Bash", input: ["command": "ls \u{202E}x"]) == nil)
    #expect(AgentAsk.text(tool: "Bash", input: ["command": "ls\u{200B}x"]) == nil)
    #expect(AgentAsk.text(tool: "Bash", input: ["command": "ls      ; rm x"]) == nil)
    #expect(AgentAsk.text(tool: "Bash", input: ["command": "ls", "dangerouslyDisableSandbox": true]) == nil)
    #expect(AgentAsk.text(tool: "mcp__a__b", input: ["x": "y"]) == nil)
    #expect(AgentAsk.text(tool: "ExitPlanMode", input: [:]) == nil)
}

@Test func onlyTheAskingHelperSendsTheAsk() throws {
    let json = Data(#"{"session_id":"s","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"make"}}"#.utf8)
    #expect(AgentTrim.message(hookJSON: json, environment: [:], stamp: 1, pids: [])?.ask == nil)
    #expect(AgentTrim.message(hookJSON: json, environment: [:], stamp: 1, pids: [], asks: true)?.ask == "make")
}

@Test func theDecisionIsWhatClaudeReads() throws {
    let object = try #require(try JSONSerialization.jsonObject(with: Data(AgentDecision.deny.hookOutput.utf8)) as? [String: Any])
    let output = try #require(object["hookSpecificOutput"] as? [String: Any])
    #expect(output["hookEventName"] as? String == "PermissionRequest")
    #expect((output["decision"] as? [String: String]) == ["behavior": "deny"])
}

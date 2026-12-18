import Testing
import Foundation
@testable import NotchKit

@Suite("AgentGlyph breath")
struct AgentGlyphBreathTests {
    @Test("starts dimmest, peaks at half a period, stays within 0...1")
    func shape() {
        let period = AgentGlyph.breathPeriod
        #expect(abs(AgentGlyph.breath(at: 0)) < 1e-9)
        #expect(abs(AgentGlyph.breath(at: period / 2) - 1) < 1e-9)
        #expect(abs(AgentGlyph.breath(at: period)) < 1e-9)
        for step in 0..<100 {
            let value = AgentGlyph.breath(at: Double(step) * 0.037)
            #expect((0...1).contains(value))
        }
    }
}

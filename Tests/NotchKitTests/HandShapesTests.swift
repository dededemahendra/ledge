import SwiftUI
import Testing
@testable import NotchKit

@Test func aBarStaysInItsHeightAtEveryLevel() {
    for index in 0..<9 {
        for level: Float in [-1, 0, 0.1, 0.5, 1, 3] {
            let box = LevelBars.stroke(index, level: level, barWidth: 1.8, gap: 2.2, height: 17).boundingRect.insetBy(dx: -0.9, dy: -0.9)
            #expect(box.minY >= -0.01 && box.maxY <= 17.01, "bar \(index) at \(level): \(box)")
            #expect(abs(box.midX - (CGFloat(index) * 4 + 0.9)) < 1.1, "clear of its neighbours")
        }
    }
}

@Test func anArcStartsAtTheTopAndCrossesTheSeam() {
    let rect = CGRect(x: 0, y: 0, width: 14, height: 14)
    let quarter = HandArc(length: 0.25).path(in: rect).boundingRect
    #expect(quarter.minX > 6 && quarter.maxY < 9, "clockwise from the top: \(quarter)")
    let across = HandArc(start: 0.9, length: 0.2).path(in: rect).boundingRect
    #expect(across.minX < 5 && across.maxX > 9 && across.maxY < 5, "both sides of the top: \(across)")
    #expect(HandArc(length: 0).path(in: rect).isEmpty)
    #expect(rect.insetBy(dx: -1, dy: -1).contains(HandArc.loop(in: rect).boundingRect))
}

@Test func theAgentSpinnerLightsItsStrokesInTurnInsideItsSquare() {
    for index in 0..<AgentSpinner.strokes {
        let turn = Double(index) / Double(AgentSpinner.strokes)
        #expect(abs(AgentSpinner.brightness(index, turn: turn) - 1) < 1e-9, "the light is on it")
        #expect(AgentSpinner.brightness(index, turn: turn + 0.5) < 0.7)
        #expect(AgentSpinner.brightness(index, turn: turn + 0.99) >= 0.2, "never gone")
        let box = AgentSpinner.stroke(index, side: 16).boundingRect.insetBy(dx: -1, dy: -1)
        #expect(CGRect(x: 0, y: 0, width: 16, height: 16).contains(box), "stroke \(index): \(box)")
    }
}

@Test func aDrawnLineSpansItsRoomAndItsFillLiesOnIt() {
    let rect = CGRect(x: 0, y: 0, width: 300, height: 4)
    for turn in 0..<8 {
        let box = HandStroke(turn: turn).path(in: rect).boundingRect
        #expect(box.minX >= 0 && box.maxX <= 300 && box.width > 290, "\(box)")
        #expect(box.minY > 0 && box.maxY < 4, "\(box)")
    }
    let half = HandStroke(end: 0.5).path(in: rect).boundingRect
    #expect(abs(half.maxX - 150) < 6, "half of it is half the way: \(half)")
    #expect(HandStroke(end: 0).path(in: rect).isEmpty)
}

@Test func aReminderRingAndAnEventBarStayInTheirColumn() {
    let ring = CGRect(x: 0, y: 0, width: 9.5, height: 9.5), bar = CGRect(x: 0, y: 0, width: 3, height: 10.4)
    for turn in 0..<20 {
        let loop = HandLoop(turn: turn).path(in: ring).boundingRect
        #expect(ring.insetBy(dx: -0.3, dy: -0.3).contains(loop) && loop.width > 7.5 && loop.height > 7.5, "\(turn): \(loop)")
        #expect(bar.insetBy(dx: -1, dy: -0.01).contains(HandBar(turn: turn).path(in: bar).boundingRect))
    }
}

@Test func plainShapesAreTrue() {
    let rect = CGRect(x: 0, y: 0, width: 14, height: 14)
    let ring = HandArc(isPlain: true).path(in: rect).boundingRect
    #expect(abs(ring.width - 14) < 0.05 && abs(ring.height - 14) < 0.05)
    let quarter = HandArc(length: 0.25, isPlain: true).path(in: rect).boundingRect
    #expect(quarter.minX > 6.9 && quarter.maxY < 7.2, "clockwise from the top: \(quarter)")
    #expect(HandStroke(isPlain: true).path(in: CGRect(x: 0, y: 0, width: 300, height: 4)).boundingRect.height < 0.01)
    #expect(LevelBars.stroke(1, level: 1, barWidth: 2, gap: 2, height: 16, isPlain: true).boundingRect.width < 0.01)
}

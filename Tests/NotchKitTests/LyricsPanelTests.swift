import Foundation
import Testing
@testable import NotchKit

private let lines = [LyricLine(at: 5, text: "One"), LyricLine(at: 8, text: ""), LyricLine(at: 12, text: "Two")]

@Test func theLineBeingSungIsFoundAndNoneBeforeTheFirst() {
    #expect(LyricLine.index(at: 4, in: lines) == nil)
    #expect(LyricLine.index(at: 5, in: lines) == 0)
    #expect(LyricLine.index(at: 11, in: lines) == 1)
    #expect(LyricLine.index(at: 99, in: lines) == 2)
}

@Test func theViewWakesOnlyWhenALineChanges() {
    let now = Date()
    func song(playing: Bool, rate: Double = 1) -> MediaPresentation {
        MediaPresentation(title: "S", artist: nil, artwork: nil, isPlaying: playing, elapsed: 6, duration: 60, anchor: now, rate: rate)
    }
    let dates = LyricsPanelView.changes(lines, media: song(playing: true, rate: 2), now: now).map { $0.timeIntervalSince(now) }
    #expect(dates.count == 3 && dates[0] == 0)
    #expect(abs(dates[1] - 0.9) < 0.02 && abs(dates[2] - 2.9) < 0.02)
    #expect(LyricsPanelView.changes(lines, media: song(playing: false, rate: 0), now: now) == [now])
}

@MainActor
@Test func theCardGrowsForTheWordsAndStaysInTheCanvas() {
    for isVirtual in [false, true] {
        let c = NotchController(metrics: NotchMetrics(notchRect: CGRect(x: 0, y: 0, width: 179, height: 32), isVirtual: isVirtual))
        c.setMedia(MediaPresentation(title: "S", artist: nil, artwork: nil, isPlaying: true, elapsed: 0, duration: 60))
        c.click()
        let plain = c.parameters.height
        c.setLyricLines(lines)
        #expect(c.parameters.height == plain + NotchMetrics.lyricsHeight)
        #expect(c.parameters.height + 8 < NotchMetrics.canvasSize.height)
        c.setOutputs([OutputOption(id: "a", name: "A", symbolName: "star", isCurrent: true),
                      OutputOption(id: "b", name: "B", symbolName: "star", isCurrent: false)])
        c.setOutputPicker(open: true)
        #expect(!c.isLyricsPanelShowing, "the output list takes their place")
    }
}

@MainActor
@Test func theCardGoesWithoutTheWordsWhenTheUserHidesThem() {
    let c = NotchController(metrics: NotchMetrics(notchRect: CGRect(x: 0, y: 0, width: 179, height: 32)))
    c.setMedia(MediaPresentation(title: "S", artist: nil, artwork: nil, isPlaying: true, elapsed: 0, duration: 60))
    c.click()
    let plain = c.parameters.height
    c.showsLyricsOnCard = false
    c.setLyricLines(lines)
    #expect(!c.isLyricsPanelShowing && c.parameters.height == plain)
}

@MainActor
@Test func theFloatingWordsStayOnAScreen() {
    let screens = [(frame: CGRect(x: 0, y: 0, width: 1500, height: 1000), visible: CGRect(x: 0, y: 70, width: 1500, height: 900))]
    let start = FloatingLyrics.frame(center: nil, screens: screens)
    #expect(start.midX == 750 && start.minY > 70, "above the Dock")
    let put = FloatingLyrics.frame(center: CGPoint(x: 400, y: 600), screens: screens)
    #expect(put.midX == 400 && put.midY == 600)
    #expect(FloatingLyrics.frame(center: CGPoint(x: 2600, y: 600), screens: screens) == start, "its display is gone")
}

@Test func theLightRunsAlongALineWithinItsTime() {
    let sweep = LineSweep(LyricLine(at: 10, text: "So long for your love", end: 12))
    #expect(sweep.light(0, at: 10) == 0)
    #expect(sweep.light(0, at: 10.5) == 1 && sweep.light(20, at: 10.5) == 0)
    #expect(sweep.light(20, at: 12) == 1, "whole before the next line")
    let rested = LineSweep(LyricLine(at: 10, text: "So long for your love", end: 40))
    #expect(rested.light(20, at: 14) == 1, "a long rest after it does not slow it")
    #expect(LineSweep(LyricLine(at: 5, text: "x", end: 5)).length > 0, "two lines at one time")
}

@Test func theLightWakesTheViewOnlyWhileItRuns() {
    let now = Date(), sweep = LineSweep(LyricLine(at: 10, text: "So long for your love", end: 12))
    func song(_ playing: Bool, at position: Double) -> MediaPresentation {
        MediaPresentation(title: "S", artist: nil, artwork: nil, isPlaying: playing, elapsed: position, duration: 60, anchor: now)
    }
    let dates = sweep.changes(media: song(true, at: 9), now: now)
    #expect((38...41).contains(dates.count) && dates[1].timeIntervalSince(now) > 1, "asleep until the line starts")
    #expect(sweep.changes(media: song(true, at: 30), now: now) == [now])
    #expect(sweep.changes(media: song(false, at: 10), now: now) == [now])
}

@MainActor
@Test func theLineUnderTheNotchCanBeHidden() {
    let c = NotchController(metrics: NotchMetrics(notchRect: CGRect(x: 0, y: 0, width: 179, height: 32)))
    c.setMedia(MediaPresentation(title: "S", artist: nil, artwork: nil, isPlaying: true, elapsed: 0, duration: 60))
    c.setActivities([.init(id: NotchController.mediaActivityID, title: "S")], overflow: 0)
    c.setLyric("One")
    #expect(c.hasCaption)
    c.showsLyricLine = false
    #expect(!c.hasCaption)
}

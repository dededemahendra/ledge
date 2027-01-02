import Foundation
import Testing
@testable import LyricsService

@Test func theLineBeingSungIsTheLastOneStarted() throws {
    let lyrics = try #require(SyncedLyrics(lrc: "[ar:Someone]\n[00:05.00] One\r\n[00:08.50]\n[00:10]Two [live]\n[00:20.00][00:30:50]Again"))
    #expect(lyrics.line(at: 4.9) == nil)
    #expect(lyrics.line(at: 5) == "One")
    #expect(lyrics.line(at: 9) == "One", "a short breath is no break")
    #expect(lyrics.line(at: 12) == "Two [live]")
    #expect(lyrics.line(at: 25) == "Again" && lyrics.line(at: 99) == "Again")
    #expect(lyrics.lines.last?.at == 30.5)
}

@Test func untimedAndStrangeTextIsHandled() throws {
    #expect(SyncedLyrics(lrc: "Just words\nand more") == nil)
    #expect(SyncedLyrics(lrc: "[00:01.00]\n[00:02.00]  ") == nil)
    let odd = try #require(SyncedLyrics(lrc: "[00:01.00]a\u{202E}b\u{7}" + String(repeating: "x", count: 500)))
    #expect(odd.lines[0].text.hasPrefix("abx") && odd.lines[0].text.count == 120)
    #expect(SyncedLyrics(lrc: "[99999999999999999999:00]x") == nil)
}

@Test func aSongIsAskedOnceAndAFailureAgain() async throws {
    nonisolated(unsafe) var status = 503, asked: [URLRequest] = []
    let client = LyricsClient(fetch: { request in
        asked.append(request)
        return (Data(#"{"syncedLyrics":"[00:01.00]Hi"}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    })
    let song = try #require(LyricsClient.Song(title: "A+B & C", artist: "D", album: "", duration: 125.4))
    #expect(await client.lyrics(for: song) == nil)
    status = 200
    #expect(await client.lyrics(for: song)?.line(at: 2) == "Hi")
    _ = await client.lyrics(for: song)
    #expect(asked.count == 2)
    #expect(asked[0].url?.absoluteString == "https://lrclib.net/api/get?track_name=A%2BB%20%26%20C&artist_name=D&duration=125")
    status = 404
    let other = try #require(LyricsClient.Song(title: "X", artist: "Y", album: nil, duration: nil))
    #expect(await client.lyrics(for: other) == nil)
    _ = await client.lyrics(for: other)
    #expect(asked.count == 3, "none is an answer too")
    #expect(LyricsClient.Song(title: "X", artist: nil, album: nil, duration: 3) == nil)
}

@Test func whatAnybodyCanTypeStaysSmall() throws {
    let tower = try #require(SyncedLyrics(lrc: "[00:01.00]a" + String(repeating: "\u{301}", count: 5000) + "b"))
    #expect(tower.lines[0].text.unicodeScalars.count <= 5)
    let hidden = try #require(SyncedLyrics(lrc: "[00:01.00]a" + String(repeating: "\u{301}\u{301}\u{301}\u{200B}\u{200D}", count: 50)))
    #expect(hidden.lines[0].text.unicodeScalars.filter { $0 == "\u{301}" }.count == 3, "invisible characters start no new letter")
    for length in [1e300, -1, 0, .infinity, .nan] {
        let song = try #require(LyricsClient.Song(title: "A", artist: "B", album: nil, duration: length))
        #expect(song.duration == nil)
        #expect(LyricsClient.request(song).url?.query()?.contains("duration") == false)
    }
}

@Test func aFollowedSongShowsLongBreaksAndSkipsBreaths() throws {
    let lyrics = try #require(SyncedLyrics(lrc: "[00:10]One\n[00:12]\n[00:13]Two\n[00:20]♪\n[00:30]Three\n[00:40]"))
    #expect(lyrics.following.map(\.at) == [0, 10, 13, 20, 30])
    #expect(lyrics.following.map(\.text) == ["", "One", "Two", "", "Three"])
}

@Test func aLongBreakIsMarkedAndTheEndShowsNothing() throws {
    let lyrics = try #require(SyncedLyrics(lrc: "[00:01]\n[00:10]One\n[00:14]\n[00:15]♪\n[00:20]Two\n[00:25]"))
    #expect(lyrics.line(at: 5) == nil, "nothing before the first words")
    #expect(lyrics.line(at: 14.5) == "♪" && lyrics.line(at: 16) == "♪")
    #expect(lyrics.line(at: 21) == "Two")
    #expect(lyrics.line(at: 26) == nil, "the words are over")
}

@Test func aLineEndsAtTheNextMarkABreathIncluded() throws {
    let lyrics = try #require(SyncedLyrics(lrc: "[00:10]One\n[00:12]\n[00:13]Two"))
    #expect(lyrics.following.map(\.end) == [10, 12, nil])
}

@Test func manyMarksOnOneLineAreBounded() throws {
    let marks = String(repeating: "[00:01]", count: 40_000)
    let lyrics = try #require(SyncedLyrics(lrc: marks + "A\n[00:02]B"))
    #expect(lyrics.following.count <= SyncedLyrics.maxLines)
}

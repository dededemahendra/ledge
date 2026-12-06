import Testing
import Foundation
@testable import MediaService

private func report(title: String?, artist: String? = nil, bundle: String = "com.google.Chrome") -> MediaPayload {
    var p = MediaPayload()
    p.bundleIdentifier = bundle
    p.title = title
    p.artist = artist
    p.playing = true
    return p
}

@Test func aBrowserReportingOnlyNetflixGetsTheGenericCard() {
    let card = GenericStreamingCard.card(for: report(title: "Netflix"))
    #expect(card?.service == .netflix)
    #expect(card?.title == "Netflix")
    #expect(card?.subtitle == "Now streaming")
}

@Test func theNameMatchIgnoresCaseAndPadding() {
    #expect(GenericStreamingCard.card(for: report(title: "  netflix ")) != nil)
}

@Test func safariHelperCountsAsABrowserThroughItsParent() {
    var p = report(title: "Netflix", bundle: "com.apple.WebKit.GPU")
    p.parentApplicationBundleIdentifier = "com.apple.Safari"
    #expect(GenericStreamingCard.card(for: p) != nil)
}

@Test func aRealTitleIsLeftAlone() {
    #expect(GenericStreamingCard.card(for: report(title: "Stranger Things | Netflix")) == nil)
}

@Test func aBrowsePageTitleGetsTheGenericCardToo() {
    #expect(GenericStreamingCard.card(for: report(title: "Home - Netflix"))?.subtitle == "Now streaming")
    #expect(GenericStreamingCard.card(for: report(title: "New & Popular - Netflix")) != nil)
}

@Test func anotherTabsArtistLeftOnTheReportDoesNotHideTheCard() {
    #expect(GenericStreamingCard.card(for: report(title: "Netflix", artist: "Santi Rios")) != nil)
}

@Test func aMusicAppCalledNetflixIsLeftAlone() {
    #expect(GenericStreamingCard.card(for: report(title: "Netflix", bundle: "com.spotify.client")) == nil)
}

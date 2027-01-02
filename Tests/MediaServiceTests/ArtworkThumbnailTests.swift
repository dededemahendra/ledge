import AppKit
import Testing
@testable import MediaService

private func png(side: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    return rep.representation(using: .png, properties: [:])!
}

@Test func aLargeCoverIsShrunkAndASmallOneLeftAlone() throws {
    let large = try #require(NSBitmapImageRep(data: ArtworkThumbnail.shrink(png(side: 1200))))
    #expect(large.pixelsWide == 256 && large.pixelsHigh == 256)
    let small = png(side: 200)
    #expect(ArtworkThumbnail.shrink(small) == small)
    #expect(ArtworkThumbnail.shrink(Data("art".utf8)) == Data("art".utf8))
}

@Test func theMergerKeepsTheShrunkCoverThroughADiff() throws {
    var merger = MediaStateMerger()
    let first = merger.apply(MediaStreamLine(isDiff: false, payload: [
        "bundleIdentifier": "b", "playing": true, "title": "t", "artworkData": png(side: 1200).base64EncodedString(),
    ]))
    let after = merger.apply(MediaStreamLine(isDiff: true, payload: ["playing": false]))
    let cover = try #require(first?.artworkData)
    let drawn = try #require(NSBitmapImageRep(data: cover))
    #expect(drawn.pixelsWide == 256)
    #expect(after?.artworkData == cover)
}

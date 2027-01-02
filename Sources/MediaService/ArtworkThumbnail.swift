import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Album art at the size the island can show (2027-01-02). Players send
/// covers of a couple of megabytes; the largest disc drawn is 56 pt, and the
/// bytes are kept, copied and compared for as long as the song lasts.
enum ArtworkThumbnail {
    /// 56 pt at 3x, with room to spare.
    static let maxPixels = 256

    /// `data` itself when it is small already, or not a picture.
    static func shrink(_ data: Data) -> Data {
        let noCache = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, noCache),
              let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, noCache) as? [CFString: Any],
              let width = facts[kCGImagePropertyPixelWidth] as? Int, let height = facts[kCGImagePropertyPixelHeight] as? Int,
              max(width, height) > maxPixels,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels,
              ] as CFDictionary) else { return data }
        let small = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(small, UTType.png.identifier as CFString, 1, nil) else { return data }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? small as Data : data
    }
}

import Foundation

/// Asks lrclib.net, a free public database, for a song's timed lines
/// (2027-01-02). It gets the title, the artist, the album and the length, and
/// nothing about the user or this Mac. Only with the setting on.
public actor LyricsClient {
    public struct Song: Sendable, Hashable {
        public let title: String, artist: String, album: String?
        public let duration: Double?

        /// Nil without a title and an artist: a guess would bring the wrong song.
        public init?(title: String?, artist: String?, album: String?, duration: Double?) {
            guard let title, let artist, !title.isEmpty, !artist.isEmpty else { return nil }
            self.title = title
            self.artist = artist
            self.album = album.flatMap { $0.isEmpty ? nil : $0 }
            // Any app can claim any length.
            self.duration = duration.flatMap { $0 >= 1 && $0 < 86_400 ? $0.rounded() : nil }
        }
    }

    public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let ephemeral: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 30
        return URLSession(configuration: configuration)
    }()
    /// Stops reading at `maxBytes`, whatever the server means to send.
    public static let session: Fetch = { request in
        let (bytes, response) = try await ephemeral.bytes(for: request)
        guard response.url?.host() == request.url?.host(), response.expectedContentLength <= Int64(maxBytes) else {
            bytes.task.cancel()
            throw URLError(.dataLengthExceedsMaximum)
        }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > maxBytes {
                bytes.task.cancel()
                throw URLError(.dataLengthExceedsMaximum)
            }
        }
        return (data, response)
    }

    static let maxBytes = 512 * 1024
    static let maxSongs = 30

    private let fetch: Fetch
    /// What was found, and what was not, so a repeated song asks once.
    private var known: [Song: SyncedLyrics?] = [:]
    private var order: [Song] = []

    public init(fetch: @escaping Fetch = LyricsClient.session) { self.fetch = fetch }

    public func lyrics(for song: Song) async -> SyncedLyrics? {
        if let found = known[song] { return found }
        guard let (data, response) = try? await fetch(Self.request(song)), let http = response as? HTTPURLResponse else { return nil }
        // Offline or a busy server is not "none": the next play asks again.
        guard http.statusCode == 200 || http.statusCode == 404 else { return nil }
        struct Answer: Decodable { let syncedLyrics: String? }
        let text = http.statusCode == 200 && data.count <= Self.maxBytes
            ? (try? JSONDecoder().decode(Answer.self, from: data))?.syncedLyrics : nil
        let lyrics = text.flatMap(SyncedLyrics.init(lrc:))
        if known.updateValue(lyrics, forKey: song) == nil { order.append(song) }
        if order.count > Self.maxSongs { known[order.removeFirst()] = nil }
        return lyrics
    }

    static func request(_ song: Song) -> URLRequest {
        var components = URLComponents(string: "https://lrclib.net/api/get")!
        var items = [URLQueryItem(name: "track_name", value: song.title), URLQueryItem(name: "artist_name", value: song.artist)]
        if let album = song.album { items.append(URLQueryItem(name: "album_name", value: album)) }
        if let duration = song.duration { items.append(URLQueryItem(name: "duration", value: String(Int(duration)))) }
        components.queryItems = items
        // URLComponents leaves "+" alone, which a server reads as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var request = URLRequest(url: components.url!, timeoutInterval: 15)
        request.setValue("Ledge", forHTTPHeaderField: "User-Agent")
        return request
    }
}

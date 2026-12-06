import Foundation

/// A card for a streaming site whose player publishes nothing but its own
/// name. Netflix reports the title "Netflix", an empty artist and the
/// browser's generic icon (2026-11-18, see `MediaPayload`), so the film is
/// not recoverable; the island shows the service itself instead of a
/// meaningless browser logo.
public struct GenericStreamingCard: Sendable, Equatable {
    public enum Service: Sendable, Equatable {
        case netflix
    }

    public let service: Service
    public let title: String
    public let subtitle: String

    /// `nil` unless a browser reports the bare service name as its title, or
    /// a browse page's ("Home - Netflix", the tab title while a row's trailer
    /// autoplays: a page name, not a film): a real title
    /// ("Stranger Things | Netflix") or a music app's
    /// track called "Netflix" keeps its own card. The artist is not checked:
    /// Dia mixes fields across tabs, and at an episode change the Netflix
    /// report briefly carries another tab's artist (2026-12-06).
    public static func card(for payload: MediaPayload) -> GenericStreamingCard? {
        guard MediaSourcePolicy.isBrowser(bundleIdentifier: payload.sourceIdentifier) else { return nil }
        let title = payload.title?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let title, title == "netflix" || title.hasSuffix(" - netflix") else { return nil }
        return GenericStreamingCard(service: .netflix, title: "Netflix", subtitle: "Now streaming")
    }
}

import NotchKit

/// The line under the audio visualizer's switch in Settings › Media
/// (2026-12-16): what the bars are doing now, and where to look when macOS
/// has said no.
public enum AudioVisualizerStatus {
    public static func text(enabled: Bool, state: AudioLevels.State) -> String {
        guard enabled else { return "Off." }
        switch state {
        case .off: return "Waiting for music."
        case .listening: return "Listening."
        case .silent:
            return "Playing but hearing silence. If you declined, allow Ledge in System Settings › Privacy & Security › Screen & System Audio Recording."
        case .unavailable: return "Could not start listening."
        }
    }
}

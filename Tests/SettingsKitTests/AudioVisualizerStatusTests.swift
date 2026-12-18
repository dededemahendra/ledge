import Testing
import NotchKit
@testable import SettingsKit

@Test func offSaysOffWhateverTheTapIsDoing() {
    for state in [AudioLevels.State.off, .listening, .silent, .unavailable] {
        #expect(AudioVisualizerStatus.text(enabled: false, state: state) == "Off.")
    }
}

@Test func onAndWaitingSaysSo() {
    #expect(AudioVisualizerStatus.text(enabled: true, state: .off) == "Waiting for music.")
}

@Test func onAndListeningSaysListening() {
    #expect(AudioVisualizerStatus.text(enabled: true, state: .listening) == "Listening.")
}

@Test func silenceSaysWhereToAllowIt() {
    let text = AudioVisualizerStatus.text(enabled: true, state: .silent)
    #expect(text.hasPrefix("Playing but hearing silence."))
    #expect(text.contains("System Settings › Privacy & Security"))
}

@Test func aFailedTapSaysItCouldNotStart() {
    #expect(AudioVisualizerStatus.text(enabled: true, state: .unavailable) == "Could not start listening.")
}

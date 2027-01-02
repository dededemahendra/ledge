import AppKit
import SwiftUI
import LedgeSettings

/// A shortcut's button (2027-01-02): click it and press the keys. Escape leaves
/// it as it was, Delete clears it.
struct ShortcutRecorder: View {
    let action: ShortcutAction
    let settings: AppSettings

    // Spelled-out `State`, like every other in this module (no macro plugin).
    private var _monitor = State<Any?>(initialValue: nil)
    private var isRecording: Bool { _monitor.wrappedValue != nil }

    init(action: ShortcutAction, settings: AppSettings) {
        self.action = action
        self.settings = settings
    }

    var body: some View {
        Button {
            isRecording ? stop() : start()
        } label: {
            Text(isRecording ? "Press keys…" : settings.shortcuts[action]?.text ?? "None")
                .foregroundStyle(isRecording || settings.shortcuts[action] == nil ? .secondary : .primary)
                .frame(minWidth: 74)
        }
        .help("Delete clears it")
        .accessibilityLabel(action.title)
        .accessibilityValue(settings.shortcuts[action]?.text ?? "None")
        .onDisappear { stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        // No shortcut fires while one is being chosen. A click anywhere, another
        // row's button too, ends it.
        settings.isRecordingShortcut = true
        _monitor.wrappedValue = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
            guard event.type == .keyDown else {
                stop()
                return event
            }
            let modifiers = Self.modifiers(event.modifierFlags)
            switch event.keyCode {
            case 53 where modifiers.isEmpty:
                stop()
            case 51 where modifiers.isEmpty, 117 where modifiers.isEmpty:
                settings.setShortcut(nil, for: action)
                stop()
            default:
                guard let shortcut = KeyShortcut(keyCode: event.keyCode, modifiers: modifiers,
                                                 characters: event.charactersIgnoringModifiers) else {
                    NSSound.beep()
                    return nil
                }
                settings.setShortcut(shortcut, for: action)
                stop()
            }
            return nil
        }
    }

    private func stop() {
        guard let monitor = _monitor.wrappedValue else { return }
        NSEvent.removeMonitor(monitor)
        _monitor.wrappedValue = nil
        settings.isRecordingShortcut = false
    }

    private static func modifiers(_ flags: NSEvent.ModifierFlags) -> KeyShortcut.Modifiers {
        var modifiers: KeyShortcut.Modifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        return modifiers
    }
}

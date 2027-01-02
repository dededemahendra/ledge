import Carbon.HIToolbox
import LedgeSettings
import OSLog

/// Ledge's shortcuts in every app (2027-01-02), through Carbon's hot keys: the
/// one way that needs no permission, since it hears its own keys and no others.
@MainActor
final class GlobalShortcuts {
    private static let log = Logger(subsystem: "com.dedemahendra.ledge", category: "shortcuts")
    private static let signature: OSType = 0x4C_44_47_45   // "LDGE"

    var onPress: ((ShortcutAction) -> Void)?
    private var keys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var registered: [ShortcutAction: KeyShortcut] = [:]

    /// Registers exactly `shortcuts`; the same set again changes nothing.
    func set(_ shortcuts: [ShortcutAction: KeyShortcut]) {
        guard shortcuts != registered else { return }
        for key in keys { UnregisterEventHotKey(key) }
        keys = []
        registered = shortcuts
        guard !shortcuts.isEmpty else { return }
        installHandler()
        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let shortcut = shortcuts[action] else { continue }
            var key: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(shortcut.keyCode), Self.carbon(shortcut.modifiers),
                                             EventHotKeyID(signature: Self.signature, id: UInt32(index)),
                                             GetApplicationEventTarget(), 0, &key)
            if status == noErr, let key { keys.append(key) } else { Self.log.error("a shortcut was refused (\(status))") }
        }
    }

    private func installHandler() {
        guard handler == nil else { return }
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == GlobalShortcuts.signature,
                  ShortcutAction.allCases.indices.contains(Int(id.id)) else { return OSStatus(eventNotHandledErr) }
            let me = Unmanaged<GlobalShortcuts>.fromOpaque(context).takeUnretainedValue()
            let action = ShortcutAction.allCases[Int(id.id)]
            // Carbon calls back on the main thread.
            MainActor.assumeIsolated { me.onPress?(action) }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    private static func carbon(_ modifiers: KeyShortcut.Modifiers) -> UInt32 {
        var flags = 0
        if modifiers.contains(.control) { flags |= controlKey }
        if modifiers.contains(.option) { flags |= optionKey }
        if modifiers.contains(.shift) { flags |= shiftKey }
        if modifiers.contains(.command) { flags |= cmdKey }
        return UInt32(flags)
    }
}

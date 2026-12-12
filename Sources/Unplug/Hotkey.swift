import Carbon.HIToolbox

/// One global hotkey, ⌃⌥⌘E, through Carbon: the only public API that works without Accessibility permission.
final class Hotkey {
    private static let signature: OSType = 0x554E_504C // "UNPL"

    private let action: () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init?(action: @escaping () -> Void) {
        self.action = action
        guard install() else {
            return nil
        }
    }

    deinit {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
        }
        if let handler {
            RemoveEventHandler(handler)
        }
    }

    private func install() -> Bool {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), hotkeyPressed, 1, &spec, context, &handler)
        let modifiers = UInt32(cmdKey | optionKey | controlKey)
        let identifier = EventHotKeyID(signature: Self.signature, id: 1)
        let target = GetApplicationEventTarget()
        let registered = RegisterEventHotKey(UInt32(kVK_ANSI_E), modifiers, identifier, target, 0, &hotKey)
        return installed == noErr && registered == noErr
    }

    func fire() {
        action()
    }
}

private let hotkeyPressed: EventHandlerUPP = { _, _, context in
    guard let context else {
        return OSStatus(eventNotHandledErr)
    }
    Unmanaged<Hotkey>.fromOpaque(context).takeUnretainedValue().fire()
    return noErr
}

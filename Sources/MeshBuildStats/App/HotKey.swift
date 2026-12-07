import Carbon.HIToolbox

/// Systemweites Tastenkürzel über Carbon. Braucht keine Freigabe für Bedienungshilfen,
/// weil es nur die eine Tastenkombination anmeldet und keine Tastatur mitliest.
@MainActor
final class HotKey {
    /// ⌃⌥M
    static let keyCode = UInt32(kVK_ANSI_M)
    static let modifiers = UInt32(controlKey | optionKey)
    static let label = "⌃⌥M"

    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private static var action: (() -> Void)?

    /// false, wenn eine andere App die Kombination schon belegt.
    @discardableResult
    func register(_ action: @escaping () -> Void) -> Bool {
        unregister()
        Self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            // Carbon ruft Handler des Anwendungsziels auf dem Haupt-Thread auf.
            MainActor.assumeIsolated { HotKey.action?() }
            return noErr
        }, 1, &type, nil, &handler)
        guard installed == noErr else { return false }
        let id = EventHotKeyID(signature: OSType(0x4D42_5354), id: 1) // „MBST“
        guard RegisterEventHotKey(Self.keyCode, Self.modifiers, id, GetApplicationEventTarget(), 0, &hotKey) == noErr else {
            unregister()
            return false
        }
        return true
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil
        handler = nil
        Self.action = nil
    }
}

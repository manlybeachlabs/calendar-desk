import Cocoa
import Carbon.HIToolbox

// MARK: - The system-wide key (REQ-KEY-01, 04): Carbon RegisterEventHotKey, exclusive, no Accessibility permission
// The hot key follows the key POSITION (the virtual key code of the ANSI layout), not the letter printed on the cap: on another
// layout the same physical key joins, and the label shows the letter of the ANSI position.

enum HotKeyCodes {
    /// kVK_ANSI_* of the letters and digits.
    static let codes: [Character: UInt32] = [
        "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05, "z": 0x06, "x": 0x07, "c": 0x08, "v": 0x09, "b": 0x0B,
        "q": 0x0C, "w": 0x0D, "e": 0x0E, "r": 0x0F, "y": 0x10, "t": 0x11, "o": 0x1F, "u": 0x20, "i": 0x22, "p": 0x23, "l": 0x25,
        "j": 0x26, "k": 0x28, "n": 0x2D, "m": 0x2E,
        "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "6": 0x16, "5": 0x17, "9": 0x19, "7": 0x1A, "8": 0x1C, "0": 0x1D]
    static func character(forKeyCode c: UInt32) -> Character? { codes.first { $0.value == c }?.key }

    static func carbonModifiers(_ s: Shortcut) -> UInt32 {
        (s.ctrl ? UInt32(controlKey) : 0) | (s.alt ? UInt32(optionKey) : 0) | (s.shift ? UInt32(shiftKey) : 0) | (s.meta ? UInt32(cmdKey) : 0)
    }
    /// The same bits as AppKit flags (what the system shortcut list may hold).
    static func appKitModifiers(_ s: Shortcut) -> UInt {
        (s.ctrl ? NSEvent.ModifierFlags.control.rawValue : 0) | (s.alt ? NSEvent.ModifierFlags.option.rawValue : 0)
            | (s.shift ? NSEvent.ModifierFlags.shift.rawValue : 0) | (s.meta ? NSEvent.ModifierFlags.command.rawValue : 0)
    }
    /// A key event of the Settings recorder to a shortcut.
    static func shortcut(keyCode: UInt16, flags: NSEvent.ModifierFlags) -> Shortcut? {
        guard let ch = character(forKeyCode: UInt32(keyCode)) else { return nil }
        let f = flags.intersection(.deviceIndependentFlagsMask)
        return Shortcut(ctrl: f.contains(.control), alt: f.contains(.option), shift: f.contains(.shift), meta: f.contains(.command), key: ch)
    }

    /// Is there an ENABLED macOS system shortcut with this key code and these modifiers? (pure part: `entries` are code, modifiers, enabled)
    static func systemUses(_ s: Shortcut, entries: [(code: UInt32, modifiers: UInt, enabled: Bool)]) -> Bool {
        guard let code = codes[s.key] else { return false }
        let carbon = UInt(carbonModifiers(s)), appKit = appKitModifiers(s)
        return entries.contains { $0.enabled && $0.code == code && ($0.modifiers == carbon || $0.modifiers == appKit) }
    }
    static func systemShortcuts() -> [(code: UInt32, modifiers: UInt, enabled: Bool)] {
        var arr: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&arr) == noErr, let list = arr?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return list.compactMap { d in
            guard let c = (d[kHISymbolicHotKeyCode as String] as? NSNumber)?.uint32Value,
                  let m = (d[kHISymbolicHotKeyModifiers as String] as? NSNumber)?.uintValue else { return nil }
            return (c, m, (d[kHISymbolicHotKeyEnabled as String] as? NSNumber)?.boolValue ?? false)
        }
    }
}

final class JoinShortcutHotKey {
    static let shared = JoinShortcutHotKey()
    /// Called on the main thread when the held key is pressed.
    var onPress: () -> Void = {}
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// true = held; false = another app (or macOS) has the combination, nothing was taken.
    func register(_ s: Shortcut) -> Bool {
        release()
        guard let code = HotKeyCodes.codes[s.key] else { return false }
        if HotKeyCodes.systemUses(s, entries: HotKeyCodes.systemShortcuts()) { return false }
        installHandlerOnce()
        let id = EventHotKeyID(signature: OSType(0x43444A4B), id: 1)   // 'CDJK'
        var r: EventHotKeyRef?
        let err = RegisterEventHotKey(code, HotKeyCodes.carbonModifiers(s), id, GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &r)
        if err == noErr, let r = r { ref = r; return true }   // eventHotKeyExistsErr and every other error: Taken
        return false
    }

    func release() {
        if let r = ref { UnregisterEventHotKey(r); ref = nil }
    }

    private func installHandlerOnce() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            if id.signature == OSType(0x43444A4B) { DispatchQueue.main.async { JoinShortcutHotKey.shared.onPress() } }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}

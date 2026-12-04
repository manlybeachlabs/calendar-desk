import Foundation

// MARK: - The join shortcut: the shared rules (spec docs/spec-join-shortcut.md, REQ-KEY-01 to 08)
// Pure: no windows, no keys, no clock. The C# twin is core/CalendarDesk.Core/JoinShortcut.cs; the rules and the test language are the same.
// The combination is stored as lower-case words in this order: ctrl+alt+shift+meta+<key> (meta = Command). "off" means no shortcut.

/// One combination: modifiers and a letter A-Z or a digit 0-9 (kept lower case).
struct Shortcut: Equatable {
    var ctrl = false, alt = false, shift = false, meta = false
    var key: Character

    var modifierCount: Int { [ctrl, alt, shift, meta].filter { $0 }.count }

    /// "ctrl+alt+j". Words may come in any order and any case; two keys, unknown words or no modifier-free key make it nil.
    static func parse(_ text: String) -> Shortcut? {
        let parts = text.lowercased().split(separator: "+", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2, let last = parts.last, last.count == 1, let k = last.first, k.isASCII, k.isLetter || k.isNumber else { return nil }
        var s = Shortcut(key: k)
        for p in parts.dropLast() {
            switch p {
            case "ctrl": s.ctrl = true
            case "alt": s.alt = true
            case "shift": s.shift = true
            case "meta": s.meta = true
            default: return nil
            }
        }
        return s
    }

    /// The form saved in reminders.json.
    var stored: String {
        ((ctrl ? ["ctrl"] : []) + (alt ? ["alt"] : []) + (shift ? ["shift"] : []) + (meta ? ["meta"] : []) + [String(key)]).joined(separator: "+")
    }

    /// The Mac label: ⌃⌥⇧⌘ in that order, then the key in capitals.
    var macLabel: String { (ctrl ? "⌃" : "") + (alt ? "⌥" : "") + (shift ? "⇧" : "") + (meta ? "⌘" : "") + String(key).uppercased() }
}

enum JoinShortcut {
    /// The one constant that says what the default is.
    static let defaultStored = "ctrl+shift+j"   // not Control-Option: that is the VoiceOver modifier
    static var defaultShortcut: Shortcut { Shortcut.parse(defaultStored)! }

    /// What reminders.json holds: nil (a missing or damaged value) is the default; "off" is `.some(nil)`.
    static func fromStored(_ value: Any?) -> Shortcut? {
        guard let s = value as? String else { return defaultShortcut }
        if s.lowercased() == "off" { return nil }
        // a hand-edited value must still be a real combination (two modifiers and a letter or digit), else the default: a plain "shift+j"
        // would otherwise take a typed capital J from every app while a reminder shows
        guard let p = Shortcut.parse(s), p.modifierCount >= 2 else { return defaultShortcut }
        return p
    }
    static func toStored(_ s: Shortcut?) -> String { s?.stored ?? "off" }

    /// REQ-KEY-06: the combinations that macOS and well-known apps already use (stored form, who). A plain list; extend it here.
    static let knownConflicts: [(combo: String, who: String)] = [
        ("ctrl+alt+j", "VoiceOver"), ("ctrl+alt+m", "VoiceOver"), ("ctrl+alt+k", "VoiceOver"),
        ("alt+meta+j", "Chrome and Firefox (console)"),
        ("alt+meta+k", "Firefox (web console)"),
        ("alt+meta+m", "Firefox"),
        ("shift+meta+j", "Chrome (downloads)"),
        ("ctrl+meta+k", "Teams (join)"),
        ("ctrl+meta+m", "Zoom (mute all)"),
    ]

    enum Check: Equatable { case ok, tooWeak, usedBy(String) }
    static let tooWeakText = "Use two modifier keys and a letter"
    static func usedByText(_ who: String) -> String { "Used by \(who)" }
    static func text(_ c: Check) -> String? {
        switch c { case .ok: return nil; case .tooWeak: return tooWeakText; case .usedBy(let w): return usedByText(w) }
    }

    /// REQ-KEY-06 (Mac).
    static func validate(_ s: Shortcut) -> Check {
        guard s.modifierCount >= 2, s.key.isASCII, s.key.isLetter || s.key.isNumber else { return .tooWeak }
        if let c = knownConflicts.first(where: { $0.combo == s.stored }) { return .usedBy(c.who) }
        return .ok
    }

    /// REQ-KEY-01: held only while a reminder shows (the card, a notice row, or the menu bar signal) and the shortcut is not Off.
    static func shouldHold(_ settings: ReminderSettings, _ out: ReminderOutput) -> Bool {
        settings.joinShortcut != nil && (out.full != nil || !out.notice.isEmpty || out.signal != .none)
    }

    /// REQ-KEY-02: the card's first row, else the notice's first row, else the first meeting of the signal. `hasCall`: Join, else Open Event.
    static func target(_ out: ReminderOutput) -> (key: String, hasCall: Bool, onCard: Bool)? {
        if let c = out.full, let r = c.rows.first { return (r.key, r.service != nil, true) }
        if let r = out.notice.first { return (r.key, r.service != nil, false) }
        if let k = out.signalKeys.first { return (k, true, false) }   // no row: try the call link, the open falls back to the event
        return nil
    }
}

// MARK: - The lease (REQ-KEY-04): when to hold the keys, and what to do about it

enum LeaseAction: Equatable { case none, register(Shortcut), release, releaseThenRegister(Shortcut) }
enum LeaseState: Equatable { case free, held(Shortcut), taken(Shortcut) }

struct ShortcutLease {
    private(set) var state = LeaseState.free

    /// Called after every plan with whether the keys should be held and the shortcut chosen (nil = Off).
    mutating func step(want: Bool, shortcut: Shortcut?) -> LeaseAction {
        guard want, let sc = shortcut else {
            let was = state; state = .free
            if case .held = was { return .release }
            return .none
        }
        switch state {
        case .free: state = .held(sc); return .register(sc)           // `result` corrects it when the keys could not be had
        case .held(let old):
            if old == sc { return .none }
            state = .held(sc); return .releaseThenRegister(sc)
        case .taken(let old):
            if old == sc { return .none }                               // no retry until the reminder ends or the shortcut changes
            state = .held(sc); return .register(sc)
        }
    }
    /// After a register: ok means held, else taken by another app.
    mutating func result(ok: Bool) {
        switch state {
        case .held(let s), .taken(let s): state = ok ? .held(s) : .taken(s)
        case .free: break
        }
    }
    var held: Shortcut? { if case .held(let s) = state { return s }; return nil }
    var taken: Shortcut? { if case .taken(let s) = state { return s }; return nil }

    /// The line of the test language.
    func line(shortcutOff: Bool) -> String {
        if shortcutOff { return "off" }
        switch state {
        case .free: return "free"
        case .held(let s): return "held \(s.stored)"
        case .taken(let s): return "taken by another app (not stolen): \(s.stored)"
        }
    }
}

/// What the notice and the card show about the shortcut (REQ-KEY-04, 07): its label while held, or the quiet "used by another app" line.
struct ShortcutHint: Equatable {
    var held: String?      // the label on the first Join (held)
    var taken: String?     // the label in "<label> is used by another app" (taken)
    static let none = ShortcutHint()
    static let takenText = "is used by another app ·"
}

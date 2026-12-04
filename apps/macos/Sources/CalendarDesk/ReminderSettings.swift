import Cocoa

// MARK: - Reminder settings (spec docs/spec-reminders-accounts.md, "Settings and defaults")
// Kept in `reminders.json` in the settings folder. A missing or damaged file, or a value that makes no sense, means the default.

struct ReminderSettings: Equatable {
    /// Minutes before the start; nil = Off. 0 = "When it starts".
    var leadMinutes: Int? = 2
    var animateBar = true
    /// On by default. Only a choice the person made counts (`coverChosen`): older builds saved `coverScreen: false` whenever any
    /// reminder setting changed, which was never a choice about this toggle.
    var coverScreen = true
    var coverChosen = false
    var notWhileMicInUse = true
    var sound = "No sound"
    /// The shortcut that joins the meeting while a reminder shows; nil = Off (`joinShortcut` in reminders.json). Not part of `summary`.
    var joinShortcut: Shortcut? = JoinShortcut.defaultShortcut
    /// The person chose a shortcut (or Off): only then is it written to the file, as the Windows and Linux apps do.
    var joinShortcutChosen = false

    static let leadChoices: [(title: String, minutes: Int?)] = [
        ("Off", nil), ("When it starts", 0), ("1 minute before", 1), ("2 minutes before", 2), ("5 minutes before", 5), ("10 minutes before", 10)]
    static let sounds = ["No sound", "Glass", "Ping", "Tink"]
    /// The system sound to play, nil for none.
    var soundName: String? { sound == "No sound" ? nil : sound }

    /// One line, for the test mode and the log.
    var summary: String {
        "lead=\(leadMinutes.map(String.init) ?? "off") animate=\(animateBar ? "on" : "off") cover=\(coverScreen ? "on" : "off") mic=\(notWhileMicInUse ? "on" : "off") sound=\(sound)"
    }
}

enum ReminderSettingsStore {
    static var file: URL { Config.dir.appendingPathComponent("reminders.json") }

    static func load() -> ReminderSettings {
        var s = ReminderSettings()
        guard let d = try? Data(contentsOf: file), let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return s }
        if let m = obj["remindMinutes"] as? Int, m == -1 || [0, 1, 2, 5, 10].contains(m) { s.leadMinutes = m == -1 ? nil : m }
        if let b = obj["animateMenuBar"] as? Bool { s.animateBar = b }
        if obj["coverScreenChosen"] as? Bool == true, let b = obj["coverScreen"] as? Bool { s.coverScreen = b; s.coverChosen = true }
        if let b = obj["notWhileMicInUse"] as? Bool { s.notWhileMicInUse = b }
        if let n = obj["sound"] as? String, ReminderSettings.sounds.contains(n) { s.sound = n }
        s.joinShortcut = JoinShortcut.fromStored(obj["joinShortcut"])   // missing or damaged: the default
        s.joinShortcutChosen = obj["joinShortcut"] is String
        return s
    }

    static func save(_ s: ReminderSettings) {
        var obj: [String: Any] = ["remindMinutes": s.leadMinutes ?? -1, "animateMenuBar": s.animateBar, "coverScreen": s.coverScreen, "coverScreenChosen": s.coverChosen,
                                  "notWhileMicInUse": s.notWhileMicInUse, "sound": s.sound]
        if s.joinShortcutChosen { obj["joinShortcut"] = JoinShortcut.toStored(s.joinShortcut) }
        if let d = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]) { writePrivate(d, to: file) }
    }
}

// MARK: - The "Reminders" section of Settings & More

/// Words of the section (counted on their own, limit `budget`, by `--settings-text reminders`; the rest of the page keeps its own budget).
enum ReminderText {
    static let heading = "Reminders"
    static let remindMe = "Remind me"
    static let animateToggle = "Animate the menu bar 1 minute before and at the start"
    static let coverToggle = "Cover the screen when a meeting starts"
    static let micToggle = "Not while my microphone is in use (show the notice instead)"
    static let soundLabel = "Sound"
    static let animateHelp = "Stops when you click the menu bar. Works even with the notice off."
    static let coverHelp = "On unless you turn it off. Keys: Join (Return), Dismiss (Esc), Snooze (S), Settings (,)."
    static let focusHelp = "Shows during Focus without notification permission. Dismiss ends all reminders of that meeting."
    static let shortcutLabel = "Join shortcut"
    static let shortcutHelp = "Only during reminders."
    static let shortcutRecording = "Press keys…"
    static let shortcutOff = "Off"
    static let budget = 45
    /// Text that counts: heading, the one-line notes, the labels. Menu items and toggle labels are controls, as on the rest of the page.
    static var counted: [String] { [heading, animateHelp, coverHelp, focusHelp, shortcutHelp] }
}

/// The section's controls; every change is saved at once and handed to the reminder centre (no restart).
final class ReminderSettingsPane: NSObject {
    var settings: ReminderSettings
    private let persist: Bool
    private let lead = NSPopUpButton(frame: .zero, pullsDown: false)
    private let animate = NSButton(checkboxWithTitle: ReminderText.animateToggle, target: nil, action: nil)
    private let cover = NSButton(checkboxWithTitle: ReminderText.coverToggle, target: nil, action: nil)
    var coverCheckbox: NSButton { cover }
    private let mic = NSButton(checkboxWithTitle: ReminderText.micToggle, target: nil, action: nil)
    private let sound = NSPopUpButton(frame: .zero, pullsDown: false)
    private let keyButton = NSButton(title: "", target: nil, action: nil)
    private let keyOff = NSButton(checkboxWithTitle: ReminderText.shortcutOff, target: nil, action: nil)
    private let keyNote = label("", size: 11, color: .systemRed, wrap: true)
    private var recorder: Any?

    init(settings: ReminderSettings = ReminderSettingsStore.load(), persist: Bool = true) {
        self.settings = settings; self.persist = persist
        super.init()
        lead.addItems(withTitles: ReminderSettings.leadChoices.map { $0.title })
        sound.addItems(withTitles: ReminderSettings.sounds)
        for c in [lead, sound] as [NSPopUpButton] { c.target = self; c.action = #selector(changed) }
        for c in [animate, cover, mic] { c.target = self; c.action = #selector(changed) }
        keyButton.bezelStyle = .rounded; keyButton.target = self; keyButton.action = #selector(recordKey)
        keyOff.target = self; keyOff.action = #selector(toggleKeyOff)
        keyNote.alignment = .left; keyNote.isHidden = true; keyNote.preferredMaxLayoutWidth = 380
        keyButton.setAccessibilityIdentifier("join-shortcut"); keyOff.setAccessibilityIdentifier("join-shortcut-off")
        lead.setAccessibilityIdentifier("remind-me"); animate.setAccessibilityIdentifier("animate-menu-bar")
        cover.setAccessibilityIdentifier("cover-screen"); mic.setAccessibilityIdentifier("not-while-mic"); sound.setAccessibilityIdentifier("reminder-sound")
        show(settings)
    }

    func show(_ s: ReminderSettings) {
        settings = s
        lead.selectItem(at: ReminderSettings.leadChoices.firstIndex { $0.minutes == s.leadMinutes } ?? 3)
        animate.state = s.animateBar ? .on : .off
        cover.state = s.coverScreen ? .on : .off
        mic.state = s.notWhileMicInUse ? .on : .off
        mic.isEnabled = s.coverScreen   // it only matters for the full screen
        sound.selectItem(withTitle: s.sound)
        stopRecording()
        keyButton.title = s.joinShortcut?.macLabel ?? "—"
        keyButton.isEnabled = s.joinShortcut != nil
        keyOff.state = s.joinShortcut == nil ? .on : .off
    }

    // MARK: Join shortcut (REQ-KEY-05, 06)

    /// Click: the next key press with its modifiers is the new shortcut; Esc cancels.
    @objc func recordKey() {
        if recorder != nil { stopRecording(); keyButton.title = settings.joinShortcut?.macLabel ?? "—"; return }
        keyNote.isHidden = true
        keyButton.title = ReminderText.shortcutRecording
        if persist { ReminderCenter.shared.recordingShortcut = true }
        // Settings closed (or left for another window) while it waits for keys: stop waiting, so the shortcut is held again and no key is eaten
        if let w = keyButton.window {
            for name in [NSWindow.willCloseNotification, NSWindow.didResignKeyNotification] {
                closeWatch.append(NotificationCenter.default.addObserver(forName: name, object: w, queue: .main) { [weak self] _ in self?.cancelRecording() })
            }
        }
        recorder = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self = self else { return e }
            self.finishRecording(keyCode: e.keyCode, flags: e.modifierFlags)
            return nil
        }
    }
    private var lastShortcut: Shortcut?
    private var closeWatch: [NSObjectProtocol] = []
    private func stopRecording() {
        closeWatch.forEach { NotificationCenter.default.removeObserver($0) }; closeWatch = []
        if let r = recorder { NSEvent.removeMonitor(r); recorder = nil; if persist { ReminderCenter.shared.recordingShortcut = false } }
    }
    private func finishRecording(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        stopRecording()
        keyButton.title = settings.joinShortcut?.macLabel ?? "—"
        if keyCode == 53 { return }   // Esc
        guard let sc = HotKeyCodes.shortcut(keyCode: keyCode, flags: flags) else { showKeyNote(JoinShortcut.tooWeakText); return }
        if let why = JoinShortcut.text(JoinShortcut.validate(sc)) { showKeyNote(why); return }   // refused: the old one stays
        keyNote.isHidden = true
        saveShortcut(sc)
    }
    private func showKeyNote(_ t: String) { keyNote.stringValue = t; keyNote.isHidden = false }
    @objc func toggleKeyOff() {
        keyNote.isHidden = true
        if let s = settings.joinShortcut { lastShortcut = s }
        saveShortcut(keyOff.state == .on ? nil : (lastShortcut ?? JoinShortcut.defaultShortcut))   // On again: the last combination, not the default
    }
    /// Settings closed while it waited for keys: stop waiting, so the shortcut is held again and no key is eaten.
    func cancelRecording() {
        guard recorder != nil else { return }
        stopRecording(); keyButton.title = settings.joinShortcut?.macLabel ?? "—"
    }
    private func saveShortcut(_ sc: Shortcut?) {
        var s = settings; s.joinShortcut = sc; s.joinShortcutChosen = true; settings = s
        show(s)
        guard persist else { return }
        ReminderSettingsStore.save(s)
        ReminderCenter.shared.settingsChanged()
    }

    /// Reads the controls, saves, tells the centre.
    @objc func changed() {
        var s = settings
        s.leadMinutes = ReminderSettings.leadChoices[max(0, lead.indexOfSelectedItem)].minutes
        s.animateBar = animate.state == .on
        if (cover.state == .on) != s.coverScreen { s.coverChosen = true }   // the person's own choice: from now on it is kept
        s.coverScreen = cover.state == .on
        s.notWhileMicInUse = mic.state == .on
        mic.isEnabled = s.coverScreen
        let newSound = sound.titleOfSelectedItem ?? "No sound"
        let soundChanged = newSound != s.sound
        s.sound = newSound
        settings = s
        guard persist else { return }
        ReminderSettingsStore.save(s)
        if soundChanged, let n = s.soundName { NSSound(named: NSSound.Name(n))?.play() }   // a taste of the choice
        ReminderCenter.shared.settingsChanged()
    }

    private func note(_ t: String) -> NSView {
        let l = label(t, size: 11, color: .secondaryLabelColor, wrap: true); l.alignment = .left; l.preferredMaxLayoutWidth = 380
        let s = NSStackView(views: [l]); s.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0); return s
    }

    func view() -> NSView {
        let head = label(ReminderText.heading, size: 13, weight: .semibold); head.alignment = .left
        func rowLabel(_ t: String, width: CGFloat = 76) -> NSView { let l = label(t, size: 13); l.alignment = .left; l.translatesAutoresizingMaskIntoConstraints = false; l.widthAnchor.constraint(equalToConstant: width).isActive = true; return l }
        let whenRow = NSStackView(views: [rowLabel(ReminderText.remindMe), lead]); whenRow.orientation = .horizontal; whenRow.spacing = 8; whenRow.alignment = .centerY
        let micRow = NSStackView(views: [mic]); micRow.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)
        let soundRow = NSStackView(views: [rowLabel(ReminderText.soundLabel), sound]); soundRow.orientation = .horizontal; soundRow.spacing = 8; soundRow.alignment = .centerY
        let keyRow = NSStackView(views: [rowLabel(ReminderText.shortcutLabel, width: 92), keyButton, keyOff]); keyRow.orientation = .horizontal; keyRow.spacing = 8; keyRow.alignment = .centerY
        let focus = label(ReminderText.focusHelp, size: 11, color: .secondaryLabelColor, wrap: true); focus.alignment = .left; focus.preferredMaxLayoutWidth = 380
        let keyNoteRow = NSStackView(views: [keyNote]); keyNoteRow.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)
        let s = NSStackView(views: [head, whenRow, focus, animate, note(ReminderText.animateHelp), cover, note(ReminderText.coverHelp), micRow, soundRow, keyRow, keyNoteRow, note(ReminderText.shortcutHelp)])
        s.orientation = .vertical; s.alignment = .leading; s.spacing = 8
        s.setCustomSpacing(2, after: keyRow); s.setCustomSpacing(2, after: animate); s.setCustomSpacing(2, after: cover)
        s.setAccessibilityIdentifier("reminders-section")
        return s
    }
}

extension ReminderSettingsPane {
    /// `--clipping reminders`: every text of the section against its box, in the 404 pt column of Settings & More.
    static func clippingReport() -> [String] {
        let pane = ReminderSettingsPane(settings: ReminderSettings(), persist: false)
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 404, height: 10)); let v = pane.view()
        v.translatesAutoresizingMaskIntoConstraints = false; box.addSubview(v)
        NSLayoutConstraint.activate([v.leadingAnchor.constraint(equalTo: box.leadingAnchor), v.topAnchor.constraint(equalTo: box.topAnchor), v.widthAnchor.constraint(equalToConstant: 404)])
        box.setFrameSize(NSSize(width: 404, height: v.fittingSize.height)); box.layoutSubtreeIfNeeded()
        return clippingLines(in: box, prefix: "reminders")
    }
    /// `--settings-text reminders`: the section's words with its own budget (the rest of the page keeps its 70).
    static func textReport() -> (lines: [String], over: Bool) {
        var out = ["reminders section, counted:"] + ReminderText.counted.map { "  " + $0 }
        out.append("controls (not counted): \(ReminderText.remindMe): " + ReminderSettings.leadChoices.map { $0.title }.joined(separator: " | "))
        out.append("toggles (not counted): \(ReminderText.animateToggle); \(ReminderText.coverToggle); \(ReminderText.micToggle)")
        out.append("join shortcut (not counted): \(ReminderText.shortcutLabel): \(ReminderText.shortcutRecording) | \(ReminderText.shortcutOff); refusals: \(JoinShortcut.tooWeakText) | \(JoinShortcut.usedByText("<who>"))")
        out.append("sound (not counted): \(ReminderText.soundLabel): " + ReminderSettings.sounds.joined(separator: " | "))
        let words = ReminderText.counted.reduce(0) { $0 + wordCount($1) }
        out.append("visible words: \(words) (limit \(ReminderText.budget))" + (words > ReminderText.budget ? "  OVER BUDGET" : ""))
        return (out, words > ReminderText.budget || ReminderText.counted.contains { $0.contains("/") })
    }
}

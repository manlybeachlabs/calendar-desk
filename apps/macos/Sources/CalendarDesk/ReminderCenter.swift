import Cocoa
import CoreAudio

// MARK: - The reminder centre: timers, wake and lock, and the windows (REQ-REM-50 to 55)
// The rules are in `ReminderEngine` (pure, tested by `--reminder-plan`). This file only asks it "what is on screen now?" at the right
// moments and shows the answer: the notice panel, the full-screen panels and the menu bar signal.
//
// Whoever changes the events (the poll of AppDelegate, a calendar tick of Settings) hands the new list to `update(events:)`.

/// REQ-REM-30: the default input device is running, somewhere (a call, a recording, dictation). NEXTCAL_FAKE_MIC=on|off fakes it (tests).
func microphoneInUse() -> Bool {
    if let f = ProcessInfo.processInfo.environment["NEXTCAL_FAKE_MIC"] { return f == "on" }
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var device = AudioDeviceID(0); var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device) == noErr, device != 0 else { return false }
    var running: UInt32 = 0; size = UInt32(MemoryLayout<UInt32>.size)
    var q = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    return AudioObjectGetPropertyData(device, &q, 0, nil, &size, &running) == noErr && running != 0
}

/// REQ-REM-42: the screen of the frontmost app's frontmost window (not `NSScreen.main`, which for an accessory app is the screen of its own
/// key window), else the screen under the mouse. Pure part: `screenIndex`.
func screenIndex(windowBounds: [CGRect], screenFrames: [CGRect], primaryHeight: CGFloat) -> Int? {
    for r in windowBounds {   // front to back; CoreGraphics counts y from the top of the primary screen, AppKit from its bottom
        let ns = CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
        var best: (Int, CGFloat)?
        for (i, f) in screenFrames.enumerated() {
            let inter = f.intersection(ns); let area = inter.isNull ? 0 : inter.width * inter.height
            if area > 0, area > (best?.1 ?? 0) { best = (i, area) }
        }
        if let b = best { return b.0 }
    }
    return nil
}

func screenInUse() -> NSScreen {
    let screens = NSScreen.screens
    guard let primary = screens.first else { return NSScreen.main ?? NSScreen() }
    if screens.count > 1, let app = NSWorkspace.shared.frontmostApplication,
       let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
        var bounds: [CGRect] = []
        for w in list where (w[kCGWindowOwnerPID as String] as? Int) == Int(app.processIdentifier) && (w[kCGWindowLayer as String] as? Int) == 0 && ((w[kCGWindowAlpha as String] as? Double) ?? 1) > 0 {
            if let b = w[kCGWindowBounds as String], let r = CGRect(dictionaryRepresentation: b as! CFDictionary), r.width > 100, r.height > 100 { bounds.append(r) }
        }
        if let i = screenIndex(windowBounds: bounds, screenFrames: screens.map { $0.frame }, primaryHeight: primary.frame.height) { return screens[i] }
    }
    let mouse = NSEvent.mouseLocation
    return screens.first { $0.frame.contains(mouse) } ?? primary
}

final class ReminderCenter {
    static let shared = ReminderCenter()

    // set by AppDelegate
    var requestRead: () -> Void = {}   // an extra read through the refresh gate (REQ-REM-12)
    var reread: () -> Void = {}        // the test ICS file changed: read again
    var refreshBar: () -> Void = {}    // redraw the menu bar title (it asks `decorate`)
    var openMenu: () -> Void = {}      // "+N more · open the menu"

    private(set) var settings = ReminderSettingsStore.load()
    private let engine = ReminderEngine(state: ReminderStateStore.load())
    private var events: [Event] = []
    private var started = false
    private var displaySleeping = false, locked = false
    private let notice = NoticeController()
    private let full = FullScreenController()
    private let signal = MenuBarSignal()
    private var bar: (signal: BarSignal, until: Date?, title: String?, spoken: String?) = (.none, nil, nil, nil)
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var askedReads = Set<Double>()
    private var hideRestoresFocus = true
    private var icsStamp: Date?
    private var lease = ShortcutLease()
    /// Settings is recording a new shortcut: the keys are let go so the recorder gets them.
    var recordingShortcut = false { didSet { if oldValue != recordingShortcut { replan() } } }
    private var hint = ShortcutHint.none

    func start() {
        guard !started else { return }
        started = true
        settings = ReminderSettingsStore.load()
        full.onKey = { [weak self] k in self?.fullKey(k) }
        JoinShortcutHotKey.shared.onPress = { [weak self] in self?.shortcutPressed() }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.displaySleeping = false; self?.replan() }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.displaySleeping = false; self?.replan() }
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.displaySleeping = true; self?.replan() }
        let dn = DistributedNotificationCenter.default()
        dn.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.locked = true; self?.replan() }
        dn.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.locked = false; self?.replan() }
        // another copy of the app with the same settings folder acted on a meeting: the same meeting ends here too
        dn.addObserver(forName: ReminderCenter.changed, object: Config.dir.path, queue: .main) { [weak self] n in
            if (n.userInfo?["pid"] as? Int) != Int(getpid()) { self?.replan() }
        }
        let nc = NotificationCenter.default
        nc.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in self?.replan() }
        nc.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in self?.replan() }
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.replan() }   // a screen plugged or unplugged: the panels move
        let safety = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.replan() }   // the safety net (REQ-REM-51)
        safety.tolerance = 5
        RunLoop.main.add(safety, forMode: .common)
        replan()
    }

    /// New events (a poll, a calendar tick): the plan is rebuilt at once.
    func update(events new: [Event]) {
        events = ICSOriginShim.annotate(new)
        replan()
    }

    func settingsChanged() { settings = ReminderSettingsStore.load(); replan() }

    /// A click on the menu bar item (`menuWillOpen`): the signal stops for good (REQ-REM-23).
    func barClicked() {
        guard bar.signal != .none else { return }
        engine.clickedBar(at: now())
        if engine.takeStateChanged() { saveState() }
        replan()
    }

    /// Called at the end of `updateTitle`: the signal's text and capsule replace the usual look while it runs.
    func decorate(_ button: NSStatusBarButton, usualTitle: String) {
        signal.apply(bar.signal, breatheUntil: bar.until, title: bar.title, spoken: bar.spoken, to: button, usualTitle: usualTitle)
    }

    // MARK: Plan

    func replan() {
        guard started else { return }
        let t = now()
        checkTestFile()
        engine.merge(ReminderStateStore.load())   // what another copy acted on (the file is small; read at each mark, not on a fast timer)
        let held = displaySleeping || locked
        let env = ReminderEnv(displayAsleep: held, micInUse: settings.coverScreen && settings.notWhileMicInUse ? microphoneInUse() : false)
        let out = engine.evaluate(now: t, events: events, settings: settings, env: env)
        if engine.takeStateChanged() { saveState() }
        for s in out.shown { logDetail(ReminderLog.line(kind: s.kind, key: s.key, mark: s.scheduled, shown: t)) }
        for w in out.why where w.hasPrefix("microphone in use") { logDetail("reminder full screen not shown: microphone in use, notice instead") }

        updateShortcut(out)
        if let c = out.full {
            full.show(card: c, actions: fullActions, cardScreen: screenInUse(), shortcut: hint)
        } else if full.isVisible {
            full.hide(restoreFocus: hideRestoresFocus); hideRestoresFocus = true
        }
        if out.full == nil && !out.notice.isEmpty {
            notice.show(rows: out.notice, more: out.noticeMore, actions: noticeActions, screen: screenInUse(), shortcut: hint)
        } else { notice.hide() }
        if let s = out.sound, let n = NSSound(named: NSSound.Name(s)) { n.play() }   // once, with the notice (REQ-REM-08)

        let newBar = (out.signal, out.breatheUntil, out.barTitle, out.barSpoken)
        bar = newBar; refreshBar()   // also the usual "in 2m": at a mark it changes with the notice, not up to a minute later

        // extra reads (REQ-REM-12): through the refresh gate and LiveGuard; refused means the last data is used
        for r in engine.readTimes(settings: settings) where r <= t && t.timeIntervalSince(r) < 50 && askedReads.insert(r.timeIntervalSince1970).inserted { requestRead() }
        if askedReads.count > 200 { askedReads = askedReads.filter { $0 > t.timeIntervalSince1970 - 3600 } }

        schedule(next: out.next, from: t)
    }

    /// One one-shot timer for the nearest mark, tolerance 0.5 s; an activity assertion while a mark is near (REQ-REM-50).
    private func schedule(next: (date: Date, what: String)?, from t: Date) {
        timer?.invalidate(); timer = nil
        guard let n = next else { endActivity(); return }
        let wait = max(0.05, n.date.timeIntervalSince(t))
        let tm = Timer(timeInterval: wait, repeats: false) { [weak self] _ in self?.replan() }
        tm.tolerance = 0.5
        RunLoop.main.add(tm, forMode: .common)
        timer = tm
        if wait <= 45 { beginActivity() } else { endActivity() }   // held from a little before the mark: the 30 s check always lands inside this
    }
    private func beginActivity() {
        if activity == nil { activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep], reason: "Meeting reminder due") }
    }
    private func endActivity() {
        if let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
    }

    /// The test ICS file (NEXTCAL_ICS_FILE) is read again when it changes, so an edit shows without waiting for the 5-minute poll.
    private func checkTestFile() {
        guard let u = Config.envPath("NEXTCAL_ICS_FILE"), let m = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date else { return }
        defer { icsStamp = m }
        if let old = icsStamp, old != m { reread() }
    }

    // MARK: The join shortcut (REQ-KEY-01 to 04): held only while a reminder shows

    /// After each plan: hold or release the keys, and set what the notice and the card say about it.
    private func updateShortcut(_ out: ReminderOutput) {
        let sc = settings.joinShortcut
        switch lease.step(want: !recordingShortcut && JoinShortcut.shouldHold(settings, out), shortcut: sc) {
        case .none: break
        case .release: JoinShortcutHotKey.shared.release(); logDetail("join shortcut: released")
        case .register(let s): hold(s)
        case .releaseThenRegister(let s): JoinShortcutHotKey.shared.release(); logDetail("join shortcut: released"); hold(s)
        }
        if let h = lease.held { hint = ShortcutHint(held: h.macLabel, taken: nil) }
        else if let t = lease.taken { hint = ShortcutHint(held: nil, taken: t.macLabel) }
        else { hint = .none }
    }
    private func hold(_ s: Shortcut) {
        let ok = JoinShortcutHotKey.shared.register(s)
        lease.result(ok: ok)
        logDetail(ok ? "join shortcut: held \(s.macLabel)" : "join shortcut: taken by another app (not stolen)")
    }

    /// The held key was pressed: the target joins (REQ-KEY-02), the whole alert ends (REQ-KEY-03).
    private func shortcutPressed() {
        guard lease.held != nil, let t = JoinShortcut.target(engine.lastOutput), let e = engine.event(t.key) else { return }
        let cardKeys = (engine.lastOutput.full?.rows ?? []).map { $0.key }
        logDetail("join shortcut: pressed: joined \(ReminderLog.hash(t.key))")
        reminderOpen(e, join: t.hasCall)
        if t.onCard { hideRestoresFocus = false }   // the call opens in another app: it stays in front
        act { $0.joinedByShortcut(t.key, cardKeys: cardKeys, at: now()) }
    }

    // MARK: What the buttons do

    private var noticeActions: NoticeActions {
        NoticeActions(join: { [weak self] k in self?.noticeOpen(k) },
                      dismiss: { [weak self] k in self?.act { $0.acted([k], at: now()) } },
                      dismissAll: { [weak self] in self?.act { $0.acted($0.lastOutput.noticeKeys, at: now()) } },
                      openMenu: { [weak self] in self?.openMenu() },
                      open: { [weak self] k in self?.noticeDetails(k) },
                      change: { SettingsWindow.show(section: .reminders) })
    }
    private var fullActions: FullScreenActions {
        FullScreenActions(join: { [weak self] i in self?.fullJoin(i) }, dismiss: { [weak self] in self?.fullDismiss() },
                          snooze: { [weak self] in self?.fullSnooze() }, openMenu: { [weak self] in self?.openMenu() },
                          settings: { [weak self] in self?.fullSettings() }, openLink: { [weak self] u in self?.fullLink(u) },
                          change: { [weak self] in self?.fullSettings() })
    }

    static let changed = Notification.Name("com.manlybeachlabs.calendardesk.reminders-changed")
    /// The acted-on list is saved, and other running copies with the same settings folder are told at once.
    private func saveState() {
        engine.merge(ReminderStateStore.load())   // keep what another copy saved a moment ago
        ReminderStateStore.save(engine.state)
        DistributedNotificationCenter.default().postNotificationName(ReminderCenter.changed, object: Config.dir.path, userInfo: ["pid": Int(getpid())], deliverImmediately: true)
    }

    private func act(_ f: (ReminderEngine) -> Void) { f(engine); if engine.takeStateChanged() { saveState() }; replan() }

    /// Join (or Open Event) in the notice: counts as acted on for that meeting; the notice keeps its other rows (REQ-REM-04).
    private func noticeOpen(_ key: String) {
        guard let e = engine.event(key) else { return }
        reminderOpen(e, join: engine.lastOutput.notice.first { $0.key == key }?.service != nil)
        act { $0.acted([key], at: now()) }
    }

    /// A click on the row itself (not on a button): the event opens in the Calendar window to show its details. NOT acted on: the notice stays.
    private func noticeDetails(_ key: String) {
        guard let e = engine.event(key) else { return }
        reminderOpen(e, join: false)
    }

    private func fullJoin(_ i: Int) {
        guard let card = engine.lastOutput.full, i >= 0, i < card.rows.count, let e = engine.event(card.rows[i].key) else { return }
        reminderOpen(e, join: card.rows[i].service != nil)
        hideRestoresFocus = false   // the call opens in another app: it stays in front
        act { $0.joinedFromCard(card.rows[i].key, cardKeys: card.rows.map { $0.key }, at: now()) }
    }
    private func fullDismiss() {
        guard let card = engine.lastOutput.full else { return }
        act { $0.dismissCard(card.rows.map { $0.key }, at: now()) }
    }
    private func fullSnooze() {
        guard let card = engine.lastOutput.full, card.canSnooze else { return }
        act { $0.snooze(card.rows.map { $0.key }, at: now()) }
    }

    /// The Settings button and the "," key: the card closes and its meetings go to the corner notice (not dismissed), Settings & More opens
    /// at Reminders, in front (the keyboard is not given back to the app behind).
    private func fullSettings() {
        guard let card = engine.lastOutput.full else { return }
        hideRestoresFocus = false
        act { $0.fullToNotice(card.rows.map { $0.key }) }
        SettingsWindow.show(section: .reminders)
    }
    /// A link of the "Powered by" line: the same way out as Settings, then the page opens in the browser, which is in front.
    private func fullLink(_ url: URL) {
        guard let card = engine.lastOutput.full else { return }
        hideRestoresFocus = false
        act { $0.fullToNotice(card.rows.map { $0.key }) }
        openExternal(url)
    }

    /// REQ-REM-32: keys are ignored for the first 0.6 s so a word being typed does not hit a button.
    private func fullKey(_ name: String) {
        guard let card = engine.lastOutput.full else { return }
        let since = Date().timeIntervalSince(full.shownAt ?? Date())
        switch fullScreenKeyAction(name, rows: card.rows.count, canSnooze: card.canSnooze, sinceShown: since) {
        case .ignored: break
        case .join(let i): fullJoin(i)
        case .dismiss: fullDismiss()
        case .snooze: fullSnooze()
        case .settings: fullSettings()
        }
    }
}

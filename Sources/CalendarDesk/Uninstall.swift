import Cocoa

// MARK: - Uninstall Calendar Desk…
// Asks first, then removes only what it says: the login item, the Calendar Desk window and its Google sign-in when ticked, the
// settings folder when ticked, and the app itself (moved to the Trash, so it can be put back). The Google account and calendars,
// Homebrew, Firefox PWA and the Firefox engine are kept (other apps may use them).

enum Uninstaller {
    static let windowBox = "Also remove the Calendar Desk window and its Google sign-in"
    static let settingsBox = "Also delete my settings"
    static let windowFailed = "Couldn't remove the Calendar Desk window. Drag \"Calendar Desk\" from your home folder's Applications to the Trash."
    static let kept = "Kept: your Google account and calendars; Homebrew, Firefox PWA and the Firefox engine (other apps may use them)."

    /// The bullet lines of the confirmation for the current state and boxes, also printed by `--uninstall-plan` for the tests.
    static func plan(loginItemOn: Bool, bundled: Bool, removeWindow: Bool, deleteSettings: Bool) -> [String] {
        var lines: [String] = []
        if loginItemOn { lines.append("Turn off Open at login") }
        lines.append(bundled ? "Move Calendar Desk to the Trash" : "Nothing to move to the Trash: this is a development build")
        if removeWindow { lines.append("Remove the Calendar Desk window and its Google sign-in") }
        if deleteSettings { lines.append("Delete your Calendar Desk settings") }
        return lines
    }

    /// The whole informative text of the alert.
    static func informativeText(loginItemOn: Bool, bundled: Bool, removeWindow: Bool, deleteSettings: Bool) -> String {
        "This will:\n" + plan(loginItemOn: loginItemOn, bundled: bundled, removeWindow: removeWindow, deleteSettings: deleteSettings).map { "•  " + $0 }.joined(separator: "\n") + "\n" + kept
    }

    /// Removes the Calendar Desk window: `firefoxpwa site uninstall <id> --quiet`, then its profile folder to the Trash.
    /// With dryRun only reports the command. Returns false when something failed. Nothing to remove counts as done.
    @discardableResult static func removeWindow(dryRun: Bool = false, log: (String) -> Void = { _ in }) -> Bool {
        let site = calendarSite()
        if dryRun { log("would run: firefoxpwa site uninstall \(site?.id ?? "<site id>")"); return true }
        guard let site else { return true }
        guard let bin = firefoxPWAPath() else { logDetail("uninstall: window: no firefoxpwa"); return false }
        var ok = true
        if let r = try? runStreaming(bin, ["site", "uninstall", site.id, "--quiet"], log: { _ in }), r.status == 0 {} else { logDetail("uninstall: window: firefoxpwa failed"); ok = false }
        if FileManager.default.fileExists(atPath: site.profile.path) {
            do { try FileManager.default.trashItem(at: site.profile, resultingItemURL: nil) }
            catch { logDetail("uninstall: window profile: \(safeErrorText(error))"); ok = false }
        }
        return ok
    }

    /// The folders "Also delete my settings" removes: Calendar Desk's own settings folder and nothing else. The early build's
    /// folder is never in this list (it may still belong to an installed early build).
    static func settingsFolders() -> [URL] { [Config.dir] }

    /// Removes each folder on its own (a folder that is already gone is fine and never skips the next one). Returns the ones that failed.
    static func removeSettings(_ folders: [URL]) -> [URL] {
        var failed: [URL] = []
        for u in folders {
            do { try FileManager.default.removeItem(at: u) }
            catch { if (error as NSError).code != NSFileNoSuchFileError { logDetail("uninstall: settings folder: \(safeErrorText(error))"); failed.append(u) } }
        }
        return failed
    }

    static func confirmAndRun() {
        activateApp()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Uninstall Calendar Desk?"
        let windowCheck = NSButton(checkboxWithTitle: windowBox, target: nil, action: nil); windowCheck.state = .on
        let settingsCheck = NSButton(checkboxWithTitle: settingsBox, target: nil, action: nil); settingsCheck.state = .off
        let loginOn = LoginItem.isEnabled || LoginItem.needsApproval
        let refresh = {
            alert.informativeText = informativeText(loginItemOn: loginOn, bundled: LoginItem.isBundled, removeWindow: windowCheck.state == .on, deleteSettings: settingsCheck.state == .on)
            alert.layout()
        }
        let relay = BoxRelay(refresh)
        for b in [windowCheck, settingsCheck] { b.target = relay; b.action = #selector(BoxRelay.changed) }
        let stack = NSStackView(views: [windowCheck, settingsCheck])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 6
        stack.frame = NSRect(x: 0, y: 0, width: 380, height: 50)
        alert.accessoryView = stack
        refresh()
        let trash = alert.addButton(withTitle: "Move to Trash"); trash.hasDestructiveAction = true; trash.keyEquivalent = ""
        let cancel = alert.addButton(withTitle: "Cancel"); cancel.keyEquivalent = "\r"
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        _ = relay

        var problems: [String] = []
        // only when the app really sits on a mounted disk image (a DMG volume is mounted read-only under /Volumes)
        let runsFromDiskImage: Bool = {
            let path = Bundle.main.bundleURL.path
            guard path.hasPrefix("/Volumes/") else { return false }
            return (try? Bundle.main.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true
        }()
        if LoginItem.isEnabled || LoginItem.needsApproval { if LoginItem.set(false) != nil { problems.append("Couldn't turn off Open at login. Switch it off in System Settings, General, Login Items.") } }
        if windowCheck.state == .on, !removeWindow() { problems.append(windowFailed) }
        if settingsCheck.state == .on {
            if !removeSettings(settingsFolders()).isEmpty { problems.append("Couldn't delete your Calendar Desk settings.") }
        }
        if LoginItem.isBundled {
            do { try FileManager.default.trashItem(at: Bundle.main.bundleURL, resultingItemURL: nil) }
            catch {
                logDetail("uninstall: trash: \(safeErrorText(error))")
                problems.append("Couldn't move Calendar Desk to the Trash. You can drag it to the Trash yourself." + (runsFromDiskImage ? " (It is running from the disk image: you can also just eject the disk image.)" : ""))
            }
        }
        if problems.isEmpty { NSApp.terminate(nil); return }
        let a = NSAlert()
        a.messageText = "Uninstall is not finished"
        a.informativeText = problems.joined(separator: "\n\n")
        a.runModal()
    }
}

/// Calls back when a checkbox of the uninstall alert changes (a button needs an Objective-C target).
final class BoxRelay: NSObject {
    let onChange: () -> Void
    init(_ f: @escaping () -> Void) { onChange = f }
    @objc func changed() { onChange() }
}

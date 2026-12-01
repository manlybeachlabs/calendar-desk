import Cocoa

// MARK: - Uninstall Manly Calendar…
// Asks first, then removes only what it says: the login item, the settings folder when ticked, and the app itself (moved
// to the Trash, so it can be put back). The Calendar app (the web app Google Calendar) and the Google account are kept.

enum Uninstaller {
    /// The lines of the confirmation, also printed by `--uninstall-plan` for the tests. Short, plain, no paths.
    static func plan(deleteSettings: Bool) -> [String] {
        var lines = ["Turn off Open at login"]
        lines.append(LoginItem.isBundled ? "Move Manly Calendar to the Trash" : "Nothing to move to the Trash: this is a development build")
        if deleteSettings { lines.append("Delete your Manly Calendar settings") }
        lines.append("Keep the Calendar app and your Google account")
        return lines
    }

    /// The folders "Also delete my settings" removes: Manly Calendar's own settings folder and nothing else. The early build's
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
        alert.messageText = "Uninstall Manly Calendar?"
        alert.informativeText = "This will:\n" + plan(deleteSettings: false).map { "•  " + $0 }.joined(separator: "\n")   // the alert wraps its own text
        let box = NSButton(checkboxWithTitle: "Also delete my settings", target: nil, action: nil)
        box.frame = NSRect(x: 0, y: 0, width: 260, height: 22)
        alert.accessoryView = box
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        var problems: [String] = []
        // only when the app really sits on a mounted disk image (a DMG volume is mounted read-only under /Volumes)
        let runsFromDiskImage: Bool = {
            let path = Bundle.main.bundleURL.path
            guard path.hasPrefix("/Volumes/") else { return false }
            return (try? Bundle.main.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true
        }()
        if LoginItem.isEnabled || LoginItem.needsApproval { if LoginItem.set(false) != nil { problems.append("Couldn't turn off Open at login. Switch it off in System Settings, General, Login Items.") } }
        if box.state == .on {
            if !removeSettings(settingsFolders()).isEmpty { problems.append("Couldn't delete your Manly Calendar settings.") }
        }
        if LoginItem.isBundled {
            do { try FileManager.default.trashItem(at: Bundle.main.bundleURL, resultingItemURL: nil) }
            catch {
                logDetail("uninstall: trash: \(safeErrorText(error))")
                problems.append("Couldn't move Manly Calendar to the Trash. You can drag it to the Trash yourself." + (runsFromDiskImage ? " (It is running from the disk image: you can also just eject the disk image.)" : ""))
            }
        }
        if problems.isEmpty { NSApp.terminate(nil); return }
        let a = NSAlert()
        a.messageText = "Uninstall is not finished"
        a.informativeText = problems.joined(separator: "\n\n")
        a.runModal()
    }
}

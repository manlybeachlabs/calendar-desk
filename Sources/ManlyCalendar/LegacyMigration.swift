import Foundation

// MARK: - Coming from the early NextCal build
// The app used to be called NextCal (settings in ~/.config/nextcal, defaults domain io.letscodetothebeach.nextcal).
// Rules: copy (an allow-list of files), never move; copy only what does not exist yet; never write to, delete or change anything in the old
// places; do it once (a marker file says so); never look at the old places when NEXTCAL_HOME points at a scratch folder.
// Open at Login is NOT migrated: it belongs to the app's bundle id, so the new app starts with it off.

enum LegacyMigration {
    static let marker = ".migrated-from-nextcal"
    static let oldDefaultsDomain = "io.letscodetothebeach.nextcal"
    static let oldStatusItemKey = "NSStatusItem Preferred Position nextcal"
    static let newStatusItemKey = "NSStatusItem Preferred Position manly-calendar"

    /// The files the app really reads from its settings folder. Only these are copied: never the old log (the first
    /// version could write the private address into it), install scripts, markers or the live-mode pause.
    static let allowList = ["ics-url.txt", "web-api-key.txt", "first-run-done", "live-updates"]

    /// Copies the allow-listed files of `old` that `new` does not have yet, then writes the marker. Returns the names
    /// copied. Does nothing when the marker is there or `old` is missing. `old` is only read.
    @discardableResult
    static func copyFolderOnce(from old: URL, to new: URL) -> [String] {
        let fm = FileManager.default
        let flag = new.appendingPathComponent(marker)
        if fm.fileExists(atPath: flag.path) { return [] }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: old.path, isDirectory: &isDir), isDir.boolValue else { return [] }
        try? fm.createDirectory(at: new, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var copied: [String] = []
        for name in allowList {
            let from = old.appendingPathComponent(name), to = new.appendingPathComponent(name)
            var d: ObjCBool = false
            guard fm.fileExists(atPath: from.path, isDirectory: &d), !d.boolValue, !fm.fileExists(atPath: to.path) else { continue }
            if (try? fm.copyItem(at: from, to: to)) != nil { copied.append(name) }
        }
        fm.createFile(atPath: flag.path, contents: Data(), attributes: [.posixPermissions: 0o600])
        return copied
    }

    /// The same for the defaults: copies the keys of the old domain that the new one lacks (read-only on the old domain).
    /// The menu bar position key has a new name, so its value moves to the new key. Returns the keys copied.
    @discardableResult
    static func copyDefaultsOnce(oldDomain: String = oldDefaultsDomain, into defaults: UserDefaults = .standard) -> [String] {
        if defaults.bool(forKey: "migratedFromNextCal") { return [] }
        var copied: [String] = []
        if let old = UserDefaults.standard.persistentDomain(forName: oldDomain) {
            for (key, value) in old.sorted(by: { $0.key < $1.key }) {
                let target = key == oldStatusItemKey ? newStatusItemKey : key
                if defaults.object(forKey: target) == nil { defaults.set(value, forKey: target); copied.append(target) }
            }
        }
        defaults.set(true, forKey: "migratedFromNextCal")
        return copied
    }

    /// Runs both, only on the app's real launch (see `Config.prepareForLaunch`), and never when NEXTCAL_HOME is set.
    static func runIfReal(home: URL, newDir: URL) {
        if ProcessInfo.processInfo.environment["NEXTCAL_HOME"] != nil { return }
        copyFolderOnce(from: oldFolder(home: home), to: newDir)
        if Bundle.main.bundleIdentifier != nil { copyDefaultsOnce() }
    }

    /// The early build's folder. Read by the migration only: Uninstall never deletes it (it may still belong to an installed early build).
    static func oldFolder(home: URL) -> URL { home.appendingPathComponent(".config/nextcal") }
}

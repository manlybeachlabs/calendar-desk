import Cocoa
import Darwin
import Security

// MARK: - The passkey engine: Mozilla's own Firefox, used for the Calendar window
// Firefox uses macOS passkeys only when its program carries Apple's entitlement, which Mozilla's signature holds. firefoxpwa patches and
// re-signs its engine, so the entitlement is lost. So Calendar Desk keeps one untouched copy of Mozilla's Firefox of its own (plus three
// small files in Contents/Resources that do not touch the program) and starts the same web app and profile on it. The design is in
// docs/spec-passkey-engine.md. Pure decisions first (tested by the --engine-* modes), then the code that touches files and programs.

enum Engine {
    static let teamID = "43AQ936H96"
    static let identifier = "org.mozilla.firefox"
    static let entitlement = "com.apple.developer.web-browser.public-key-credential"
    /// Mozilla's designated requirement: Apple's anchor, a Developer ID leaf, Mozilla's team and Mozilla's identifier. The text
    /// "Team ID = x" printed by `codesign -dv` can be written into any ad hoc signature; this is checked against Apple's chain.
    static let requirement = #"anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "43AQ936H96" and identifier "org.mozilla.firefox""#
    static let mozURL = "https://download.mozilla.org/?product=firefox-latest-ssl&os=osx"

    /// firefoxpwa 2.20.1's `userchrome/runtime/_autoconfig.cfg` (MPL-2.0), byte for byte: loads the web app code from the profile.
    static let autoconfigCfg = #"""
    // Any comment. You must start the file with a single-line comment!

    // Register chrome manifest to load chrome modifications
    const cmanifest = Services.dirsvc.get('UChrm', Ci.nsIFile);
    cmanifest.append('pwa');
    cmanifest.append('chrome.manifest');
    Components.manager.QueryInterface(Ci.nsIComponentRegistrar).autoRegister(cmanifest);

    // Import the main boot file
    try { ChromeUtils.importESModule('resource://pwa/boot.sys.mjs'); } catch (error) { Cu.reportError(error); }

    // Import the optional user boot files
    try { ChromeUtils.importESModule('resource://user/boot.sys.mjs'); } catch (_) {}
    """# + "\n"
    /// firefoxpwa 2.20.1's `userchrome/runtime/defaults/pref/autoconfig.js` (MPL-2.0), byte for byte.
    static let autoconfigJS = #"""
    // Any comment. You must start the file with a single-line comment!

    pref('general.config.filename', '_autoconfig.cfg');
    pref('general.config.obscure_value', 0);
    pref('general.config.sandbox_enabled', false);
    """# + "\n"
    /// Our `distribution/policies.json`: Firefox must not update itself (Calendar Desk does it).
    static let policies = "{\"policies\": {\"DisableAppUpdate\": true}}\n"
    /// The only three files we add, relative to `Contents/Resources`.
    static let ourFiles: [(path: String, content: String)] = [
        ("_autoconfig.cfg", autoconfigCfg), ("defaults/pref/autoconfig.js", autoconfigJS), ("distribution/policies.json", policies),
    ]
}

// MARK: - Pure decisions

struct SealResult: Equatable { var ok: Bool; var why: String }

/// Pure. Reads the text `codesign --verify --deep --strict -vvvv` printed for the engine copy. It passes only when the one complaint
/// is "a sealed resource is missing or invalid", caused by exactly our three added files, and every other line is a
/// `--prepared:` / `--validated:` line. Anything modified or missing, a fourth added file or any other message fails. A copy
/// with no complaint at all fails too: our files must be there.
func engineSealCheck(_ text: String, appPath: String) -> SealResult {
    var added = Set<String>()
    let addedPrefix = "file added: " + appPath + "/Contents/Resources/"
    for raw in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
        let line = String(raw)
        if line.hasPrefix("--prepared:") || line.hasPrefix("--validated:") || line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
        if line == appPath + ": a sealed resource is missing or invalid" { continue }
        if line.hasPrefix(addedPrefix), Engine.ourFiles.contains(where: { $0.path == String(line.dropFirst(addedPrefix.count)) }) {
            added.insert(String(line.dropFirst(addedPrefix.count))); continue
        }
        return SealResult(ok: false, why: "unexpected: " + String(line.prefix(120)))
    }
    let missing = Engine.ourFiles.map { $0.path }.filter { !added.contains($0) }
    return missing.isEmpty ? SealResult(ok: true, why: "only our 3 files added") : SealResult(ok: false, why: "our file not listed: " + missing.joined(separator: ", "))
}

/// Pure. True only when the entitlements (the plist `codesign -d --entitlements - --xml` prints, other text around it is ignored)
/// hold the key with the boolean value true: a string "true", false or a missing key is not enough.
func entitlementIsTrue(_ text: String, key: String = Engine.entitlement) -> Bool {
    guard let a = text.range(of: "<?xml"), let b = text.range(of: "</plist>", range: a.lowerBound..<text.endIndex),
          let plist = try? PropertyListSerialization.propertyList(from: Data(text[a.lowerBound..<b.upperBound].utf8), options: [], format: nil) as? [String: Any]
    else { return false }
    return (plist[key] as? Bool) == true
}

/// Pure. `Identifier=` and `TeamIdentifier=` from `codesign -dv` text.
func parseCodesignIdentity(_ text: String) -> (identifier: String?, team: String?) {
    var id: String?, team: String?
    for l in text.split(separator: "\n") {
        if l.hasPrefix("Identifier=") { id = String(l.dropFirst(11)) }
        if l.hasPrefix("TeamIdentifier=") { team = String(l.dropFirst(15)) }
    }
    return (id, team)
}

/// Pure. Numeric, dot by dot ("140.0.1" vs "140.0"; a missing part is 0, letters after the digits are ignored). -1, 0 or 1.
func compareVersions(_ a: String, _ b: String) -> Int {
    func parts(_ s: String) -> [Int] { s.split(separator: ".").map { Int($0.prefix(while: { $0.isNumber })) ?? 0 } }
    let x = parts(a), y = parts(b)
    for i in 0..<max(x.count, y.count) {
        let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
        if p != q { return p < q ? -1 : 1 }
    }
    return 0
}

/// Pure. The Firefox version the profile was last used with: `LastVersion=140.0_20250101/20250101` in `compatibility.ini` gives "140.0".
func compatibilityLastVersion(_ ini: String) -> String? {
    for l in ini.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) where l.hasPrefix("LastVersion=") {
        let v = l.dropFirst("LastVersion=".count).split(separator: "_", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return v.isEmpty ? nil : v
    }
    return nil
}

/// Pure. The version in the path of Mozilla's download address (`.../releases/<v>/mac/...`).
func engineVersionFromURL(_ s: String) -> String? {
    guard let r = s.range(of: #"/releases/[0-9][0-9.]*/"#, options: .regularExpression) else { return nil }
    return String(s[r].dropFirst("/releases/".count).dropLast())
}

struct EngineFacts {
    var installed = false
    var problem: String? = nil          // what the quick check found wrong with the installed copy
    var version: String? = nil
    var profileVersion: String? = nil   // the profile's last Firefox version
    var failedVersion: String? = nil    // the version named in the engine-failed marker
    var nextVersion: String? = nil      // a prepared update (Firefox.app.next)
    var windowRunning = false
}

/// Pure. Whether the Calendar window starts on the engine, and why. A prepared update is swapped in at a start when the window
/// is not running (it was verified when it was prepared), so the other facts then describe it.
func engineRoute(_ f: EngineFacts) -> (useEngine: Bool, reason: String) {
    var version = f.version
    var lead = ""
    var tail = ""
    if let n = f.nextVersion {
        if f.windowRunning { tail = "; the update \(n) waits until the window is closed" }
        else { version = n; lead = "the prepared update \(n) is swapped in first; " }
    }
    if lead.isEmpty {
        if !f.installed { return (false, "no engine installed" + tail) }
        if let p = f.problem { return (false, "engine not verified (\(p))" + tail) }
    }
    guard let v = version else { return (false, "engine version unknown") }
    if let pv = f.profileVersion, compareVersions(v, pv) < 0 { return (false, lead + "engine \(v) is older than the profile's \(pv)" + tail) }
    if let fv = f.failedVersion, fv == v { return (false, lead + "engine \(v) failed to start earlier" + tail) }
    let old = f.failedVersion.map { "; the failed marker is for the older \($0)" } ?? ""
    return (true, lead + "ready, version \(v)" + old + tail)
}

/// Pure. When the background fetch may try: at most one attempt an hour; while there is no usable engine every hour (also after a
/// failed attempt: passkeys wait on it), otherwise once a day (after a failed attempt too). `interrupted`: the last attempt never
/// ended (Calendar Desk was quit or updated during it, as on the owner's Mac on 3 Dec): it is tried again at once.
func engineFetchDue(engineUsable: Bool, lastAttempt: Date?, lastAttemptFailed: Bool = false, lastCheck: Date?, now: Date, interrupted: Bool = false) -> Bool {
    if interrupted { return true }
    if let a = lastAttempt, now.timeIntervalSince(a) < (lastAttemptFailed && engineUsable ? 86400 : 3600) { return false }
    if !engineUsable { return true }
    guard let c = lastCheck else { return true }
    return now.timeIntervalSince(c) >= 86400
}

/// Pure. The disks (`/dev/diskN`) the image at `imagePath` is attached as now, from `hdiutil info -plist`: an install that was cut
/// off (Calendar Desk quit while Mozilla's image was open) leaves it attached, and attaching it again fails ("Resource busy").
func attachedImageDisks(_ plist: String, imagePath: String) -> [String] {
    guard let root = try? PropertyListSerialization.propertyList(from: Data(plist.utf8), options: [], format: nil) as? [String: Any],
          let images = root["images"] as? [[String: Any]] else { return [] }
    return images.filter { ($0["image-path"] as? String) == imagePath }.compactMap { img in
        ((img["system-entities"] as? [[String: Any]]) ?? []).compactMap { $0["dev-entry"] as? String }.min { $0.count < $1.count }
    }
}

/// Pure. Whether the attempt recorded in the state file was cut off: it names a process (`recordedPID`) that is not this one and is
/// no Calendar Desk any more (`programAtPID`: the program running under that number now, nil when none runs).
func engineFetchInterrupted(recordedPID: Int32?, ownPID: Int32, programAtPID: String?) -> Bool {
    guard let p = recordedPID, p > 0, p != ownPID else { return false }
    guard let prog = programAtPID else { return true }
    return !prog.hasSuffix("/CalendarDesk")
}

/// Pure. The download programs left running from an earlier Calendar Desk that write our partial file (`ps -axo pid=,ppid=,command=`
/// text). The download goes on by itself when Calendar Desk quits (launchd, process 1, adopts it); a second one into the same file
/// would mix the two. A download whose Calendar Desk still runs (another parent) is left alone.
func orphanDownloadPIDs(_ psText: String, partial: String) -> [Int32] {
    psText.split(separator: "\n").compactMap { raw -> Int32? in
        let f = raw.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard f.count == 3, let pid = Int32(f[0]), let ppid = Int32(f[1]), ppid == 1 else { return nil }
        let cmd = String(f[2])
        return cmd.hasPrefix("/usr/bin/curl ") && cmd.contains(" -o " + partial + " ") ? pid : nil
    }
}

/// Pure. What a failed download says, in plain words, from curl's exit status.
func engineDownloadFailure(curlStatus rc: Int32) -> String {
    switch rc {
    case 5, 6, 7: return "no connection to Mozilla"
    case 28: return "the connection was too slow or stopped"
    case 18, 56, 52, 92, 16: return "the connection broke off"
    case 22: return "Mozilla's server refused the download"
    case 23: return "the file could not be saved (is the disk full?)"
    case 35, 60: return "a secure connection to Mozilla could not be made"
    case 130: return "the download was stopped before it finished"
    default: return "the download stopped (curl \(rc))"
    }
}

/// Pure. Download progress from the bytes on disk and the size Mozilla announced (nil when the size is unknown), 0...1.
func engineDownloadProgress(have: Int64, total: Int64?) -> Double? {
    guard let t = total, t > 0 else { return nil }
    return min(1, max(0, Double(have) / Double(t)))
}

/// Pure. A version Mozilla's copy of which was refused (not accepted, or its seal failed) is never downloaded again.
func engineFetchSkips(version: String, refused: String?) -> Bool { refused == version }

/// Pure. True when the install refused the copy itself (not a network or disk problem).
func engineInstallRefused(_ message: String) -> Bool { message.hasPrefix("Mozilla's") }

/// Pure. The program arguments that start the web app on the engine (the same as firefoxpwa's).
func engineOpenArguments(app: String, siteID: String, profile: String, url: URL?) -> [String] {
    ["-n", "-a", app, "--args"] + engineArguments(siteID: siteID, profile: profile, url: url)
}

/// Pure. The arguments of `open` for the set-up's windowless first start on the engine (CalendarSetup.prepareProfile).
/// Through LaunchServices, never as Calendar Desk's child: macOS 27 counts a child as Calendar Desk itself, and Firefox reads its
/// own folder (~/Library/Application Support/Firefox: the crash reporter's "Crash Reports" and the list of profiles) at every
/// start. That folder is Firefox's data, so macOS blocked the read and showed "Calendar Desk tried to access your data from other
/// apps" (measured 4 Dec on macOS 27). Started by `open`, Firefox is its own app and reads its own folder; nothing is blocked.
/// `--env` gives the engine what the old child got from Calendar Desk's environment: no window, and the mark that tells the boot
/// script this start neither starts nor quits the menu bar part. The crash reporter stays off for this short start (nothing to report).
func enginePrepareOpenArguments(app: String, siteID: String, profile: String) -> [String] {
    ["-n", "-g", "-j", "--env", "MOZ_HEADLESS=1", "--env", "CALENDAR_DESK_PREPARE=1", "--env", "MOZ_CRASHREPORTER_DISABLE=1", "-a", app, "--args"]
        + engineArguments(siteID: siteID, profile: profile, url: nil)
}

func engineArguments(siteID: String, profile: String, url: URL?) -> [String] {
    ["--class", "FFPWA-\(siteID)", "--name", "FFPWA-\(siteID)", "--profile", profile, "--pwa", siteID] + (url.map { ["--url", $0.absoluteString] } ?? [])
}

/// Pure. True when the running Calendar window is the engine (its program is inside our engine copy), not firefoxpwa's runtime.
func runningIsEngine(executable: String?, engineExecutable: String) -> Bool {
    guard let e = executable else { return false }
    return URL(fileURLWithPath: e).resolvingSymlinksInPath().path == URL(fileURLWithPath: engineExecutable).resolvingSymlinksInPath().path
}

/// Pure. firefoxpwa's profile files are copied when its copy of `chrome.sys.mjs` is newer than the profile's (or the profile has none).
func profileFilesNeedCopy(source: Date?, profile: Date?) -> Bool {
    guard let s = source else { return false }
    guard let p = profile else { return true }
    return s > p
}

/// Pure. The starter script of the app file: Calendar Desk opens the window (on the engine); firefoxpwa is the way out when it is not there.
let engineLoaderMarker = "# Calendar Desk starter"
/// The first argument with which Calendar Desk starts its engine through the app file (see `engineLoaderScript`).
let engineStartFlag = "--calendar-desk-engine"
/// The first argument with which Calendar Desk starts firefoxpwa's own engine through the app file (no engine of ours yet, as after
/// an update from 0.2.0): started as Calendar Desk's child it showed the Firefox logo on the Dock; through the app file the date.
let firefoxPWAStartFlag = "--calendar-desk-firefoxpwa"
/// `env`: what the firefoxpwa inside Calendar Desk needs to find its files (empty for a Homebrew copy).
/// `engine`: the engine's program. With it, the starter also runs that program (Mozilla's Firefox, unchanged) when Calendar Desk
/// starts the app file with `engineStartFlag`: macOS then shows the app file's icon (today's date) and name on the Dock and in
/// Cmd-Tab from the first moment, never Firefox's (started as Firefox.app, the Dock showed Firefox's icon until the boot script
/// replaced it). The process is still Mozilla's signed program, so passkeys work as before.
func engineLoaderScript(siteID: String, firefoxpwa: String, bundleID: String, env: [String: String] = [:], engine: String? = nil) -> String {
    let q = Requirements.shellQuote
    let firefoxPWALine = firefoxPWAExecLine(siteID: siteID, firefoxpwa: firefoxpwa, env: env)
    let engineLine = engine.map { "[ \"$1\" = \(engineStartFlag) ] && shift && exec \(q($0)) \"$@\"\n[ \"$1\" = \(firefoxPWAStartFlag) ] && shift && \(firefoxPWALine)\n" } ?? ""
    return """
    #!/bin/sh
    \(engineLoaderMarker): opens the Calendar window through Calendar Desk, which runs it on its Firefox engine.
    # Written by Calendar Desk. If Calendar Desk is not there, the window starts the way firefoxpwa starts it.
    \(NativeArch.nativeStarterLine)
    \(engineLine)open -b \(q(bundleID)) && exit 0
    \(firefoxPWALine)

    """
}

/// Pure. The starter's line that runs firefoxpwa's own start (with what the firefoxpwa inside Calendar Desk needs in `env`).
func firefoxPWAExecLine(siteID: String, firefoxpwa: String, env: [String: String]) -> String {
    let q = Requirements.shellQuote
    let prefix = env.isEmpty ? "" : "env " + env.sorted { $0.key < $1.key }.map { "\($0.key)=\(q($0.value)) " }.joined()
    return "exec \(prefix)\(q(firefoxpwa)) site launch --direct-launch \(q(siteID)) \"$@\" -- --allow-downgrade"
}

/// Pure. True when the app file's starter text starts this firefoxpwa (same program, same variables, same site) on
/// `firefoxPWAStartFlag`. A starter written for another firefoxpwa does not count: Calendar Desk writes it again or starts it itself.
func starterRunsFirefoxPWA(_ text: String, siteID: String, firefoxpwa: String, env: [String: String]) -> Bool {
    let line = "[ \"$1\" = \(firefoxPWAStartFlag) ] && shift && " + firefoxPWAExecLine(siteID: siteID, firefoxpwa: firefoxpwa, env: env)
    return text.contains(engineLoaderMarker) && text.split(separator: "\n").contains { $0 == line }
}

/// Pure. The arguments of `open` that start firefoxpwa's engine through the app file (the page, if any, as firefoxpwa's --url).
/// `background`: the start at login (not brought to the front).
func firefoxPWAViaAppFileArguments(appFile: String, url: URL?, background: Bool = false) -> [String] {
    ["-n"] + (background ? ["-g"] : []) + ["-a", appFile, "--args", firefoxPWAStartFlag] + (url.map { ["--url", $0.absoluteString] } ?? [])
}

/// Pure. True when the app file's starter text runs this engine program on `engineStartFlag` (the line `engineLoaderScript` writes).
func starterRunsEngine(_ text: String, engine: String) -> Bool {
    text.contains(engineLoaderMarker)
        && text.split(separator: "\n").contains { $0 == "[ \"$1\" = \(engineStartFlag) ] && shift && exec \(Requirements.shellQuote(engine)) \"$@\"" }
}

/// Pure. The arguments of `open` that start the engine: through the app file when its starter runs the engine (the Dock shows the
/// Calendar app's icon and name), else Firefox.app itself (as in 0.2.1).
func engineSpawnArguments(appFile: String?, engineApp: String, siteID: String, profile: String, url: URL?) -> [String] {
    guard let a = appFile else { return engineOpenArguments(app: engineApp, siteID: siteID, profile: profile, url: url) }
    return ["-n", "-a", a, "--args", engineStartFlag] + engineArguments(siteID: siteID, profile: profile, url: url)
}

enum EngineTables {
    /// `CalendarDesk --engine-table`: one line per case.
    static func table() -> [String] {
        func line(_ name: String, _ f: EngineFacts) -> String {
            let r = engineRoute(f)
            return "\(name): \(r.useEngine ? "engine" : "firefoxpwa") | \(r.reason)"
        }
        var ready = EngineFacts(); ready.installed = true; ready.version = "150.0"; ready.profileVersion = "149.0.2"
        var out = ["# which program starts the Calendar window, and why"]
        out.append(line("no engine", EngineFacts()))
        out.append(line("ready", ready))
        var older = ready; older.profileVersion = "151.0"; out.append(line("older than profile", older))
        var failed = ready; failed.failedVersion = "150.0"; out.append(line("failed marker for this version", failed))
        var failedOld = ready; failedOld.failedVersion = "149.0"; out.append(line("failed marker for an older version", failedOld))
        var unver = ready; unver.problem = "Team ID is not 43AQ936H96"; out.append(line("unverified", unver))
        var nextRun = ready; nextRun.nextVersion = "151.0"; nextRun.windowRunning = true; out.append(line(".next waiting, window running", nextRun))
        var nextIdle = ready; nextIdle.nextVersion = "151.0"; out.append(line(".next waiting, window not running", nextIdle))
        var nextOnly = EngineFacts(); nextOnly.nextVersion = "151.0"; out.append(line(".next waiting, no engine yet, window not running", nextOnly))
        return out
    }

    /// `CalendarDesk --engine-start-table`: how the engine is started so the Dock shows the Calendar app, not Firefox.
    static func startTable() -> [String] {
        var out = ["# the app file's starter, with the engine"]
        out += engineLoaderScript(siteID: "SITE", firefoxpwa: "/test/bin/firefoxpwa", bundleID: "com.manlybeachlabs.calendar",
                                  engine: "/e/Firefox.app/Contents/MacOS/firefox").split(separator: "\n").map(String.init)
        out.append("# an apostrophe in the engine's path")
        out += engineLoaderScript(siteID: "SITE", firefoxpwa: "/test/bin/firefoxpwa", bundleID: "com.manlybeachlabs.calendar",
                                  engine: "/Users/o'neil/E/Firefox.app/Contents/MacOS/firefox").split(separator: "\n").filter { $0.contains("exec '/Users") }.map(String.init)
        out.append("# does the starter run this engine? (else Calendar Desk writes it again, or starts Firefox.app)")
        let eng = "/Users/o'neil/E/Firefox.app/Contents/MacOS/firefox"
        let ours = engineLoaderScript(siteID: "SITE", firefoxpwa: "/test/bin/firefoxpwa", bundleID: "com.manlybeachlabs.calendar", engine: eng)
        let noEngine = engineLoaderScript(siteID: "SITE", firefoxpwa: "/test/bin/firefoxpwa", bundleID: "com.manlybeachlabs.calendar")
        for (name, text, e) in [("our starter, this engine", ours, eng), ("our starter, another engine path", ours, "/other/Firefox.app/Contents/MacOS/firefox"),
                                ("our starter without the engine line", noEngine, eng), ("firefoxpwa's own starter", "#!/bin/sh\nexec firefoxpwa site launch SITE\n", eng),
                                ("the line without our marker", "[ \"$1\" = --calendar-desk-engine ] && shift && exec '/x' \"$@\"\n", "/x")] {
            out.append("\(name): \(starterRunsEngine(text, engine: e) ? "runs the engine" : "does not")")
        }
        out.append("# does the starter also start firefoxpwa's engine? (no engine of ours yet)")
        let fp = "/test/bin/firefoxpwa"
        let bundledEnv = ["FFPWA_SYSDATA": "/A/Calendar Desk.app/Contents/Resources/firefoxpwa", "FFPWA_EXECUTABLES": "/A/Calendar Desk.app/Contents/Helpers"]
        let withEnv = engineLoaderScript(siteID: "SITE", firefoxpwa: fp, bundleID: "com.manlybeachlabs.calendar", env: bundledEnv, engine: eng)
        for (name, text, bin, env, site) in [("our starter with the engine line", ours, fp, [:], "SITE"), ("our starter without it", noEngine, fp, [:], "SITE"),
                                             ("firefoxpwa's own starter", "#!/bin/sh\nexec firefoxpwa site launch SITE\n", fp, [:], "SITE"),
                                             ("written for another firefoxpwa", ours, "/opt/homebrew/bin/firefoxpwa", [:], "SITE"),
                                             ("written without the variables the bundled one needs", ours, fp, bundledEnv, "SITE"),
                                             ("written with the variables, asked with them", withEnv, fp, bundledEnv, "SITE"),
                                             ("written for another site", ours, fp, [:], "OTHER")] as [(String, String, String, [String: String], String)] {
            out.append("\(name): \(starterRunsFirefoxPWA(text, siteID: site, firefoxpwa: bin, env: env) ? "starts firefoxpwa" : "does not")")
        }
        out.append(firefoxPWAViaAppFileArguments(appFile: "/A/Calendar Desk.app", url: nil).joined(separator: " "))
        out.append(firefoxPWAViaAppFileArguments(appFile: "/A/Calendar Desk.app", url: nil, background: true).joined(separator: " "))
        out.append(firefoxPWAViaAppFileArguments(appFile: "/A/Calendar Desk.app", url: URL(string: "https://meet.google.com/abc-defg-hij")).joined(separator: " "))
        out.append("# open arguments: through the app file when its starter runs the engine, else Firefox.app (0.2.1)")
        let u = URL(string: "https://meet.google.com/abc-defg-hij")
        out.append(engineSpawnArguments(appFile: "/A/Calendar Desk.app", engineApp: "/e/Firefox.app", siteID: "SITE", profile: "/p/profiles/PROF", url: nil).joined(separator: " "))
        out.append(engineSpawnArguments(appFile: "/A/Calendar Desk.app", engineApp: "/e/Firefox.app", siteID: "SITE", profile: "/p/profiles/PROF", url: u).joined(separator: " "))
        out.append(engineSpawnArguments(appFile: nil, engineApp: "/e/Firefox.app", siteID: "SITE", profile: "/p/profiles/PROF", url: nil).joined(separator: " "))
        return out
    }

    /// `CalendarDesk --engine-pure-table`: version comparison, compatibility.ini, download address, fetch timing, loader, warm path.
    static func pureTable() -> [String] {
        var out = ["# versions"]
        for (a, b) in [("150.0", "150.0"), ("150.0", "149.0.2"), ("149.9", "150.0"), ("150.0.1", "150.0"), ("9.0", "10.0"), ("150", "150.0.0"), ("150.0b3", "150.0")] {
            out.append("\(a) vs \(b): \(compareVersions(a, b))")
        }
        out.append("# compatibility.ini")
        for ini in ["[Compatibility]\nLastVersion=149.0.2_20260101123456/20260101123456\nLastOSABI=Darwin_aarch64-gcc3\n", "LastVersion=150.0_x/y\r\n", "[Compatibility]\nLastOSABI=x\n", "LastVersion=_x\n"] {
            out.append("\(ini.replacingOccurrences(of: "\n", with: "|").replacingOccurrences(of: "\r", with: "")) -> \(compatibilityLastVersion(ini) ?? "none")")
        }
        out.append("# download address")
        for u in ["https://download-installer.cdn.mozilla.net/pub/firefox/releases/150.0.1/mac/en-US/Firefox%20150.0.1.dmg", "https://download.mozilla.org/?product=firefox-latest-ssl&os=osx", ""] {
            out.append("\(u.isEmpty ? "(empty)" : u) -> \(engineVersionFromURL(u) ?? "none")")
        }
        out.append("# codesign -dv text")
        let id = parseCodesignIdentity("Executable=/x/Firefox.app/Contents/MacOS/firefox\nIdentifier=org.mozilla.firefox\nTeamIdentifier=43AQ936H96\n")
        out.append("identifier \(id.identifier ?? "none"), team \(id.team ?? "none")")
        out.append("# background fetch (engine usable, last attempt, last check)")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        for (usable, att, chk) in [(false, nil, nil), (false, 600.0, nil), (false, 3700.0, nil), (true, nil, nil), (true, 4000.0, 4000.0), (true, 4000.0, 90000.0), (true, 90000.0, 90000.0)] as [(Bool, Double?, Double?)] {
            let d = engineFetchDue(engineUsable: usable, lastAttempt: att.map { t0.addingTimeInterval(-$0) }, lastCheck: chk.map { t0.addingTimeInterval(-$0) }, now: t0)
            out.append("usable \(usable ? "yes" : "no"), attempt \(att.map { "\(Int($0)) s ago" } ?? "never"), check \(chk.map { "\(Int($0)) s ago" } ?? "never"): \(d ? "fetch" : "wait")")
        }
        out.append("# background fetch after a failed attempt (engine usable, seconds since it, last check)")
        for (usable, att) in [(false, 600.0), (false, 7200.0), (false, 90000.0), (true, 7200.0), (true, 90000.0)] as [(Bool, Double)] {
            let d = engineFetchDue(engineUsable: usable, lastAttempt: t0.addingTimeInterval(-att), lastAttemptFailed: true, lastCheck: t0.addingTimeInterval(-att), now: t0)
            out.append("usable \(usable ? "yes" : "no"), failed attempt \(Int(att)) s ago: \(d ? "fetch" : "wait")")
        }
        out.append("# background fetch with no engine: a failed attempt waits an hour (0.2.1 waited a day), a cut-off one none")
        for (label, ago, failed, cut) in [("failed attempt 40 s ago", 40.0, true, false), ("failed attempt 2 h ago", 7200.0, true, false),
                                          ("cut-off attempt 17 s ago", 17.0, false, true), ("attempt running in another Calendar Desk, 17 s ago", 17.0, false, false)] as [(String, Double, Bool, Bool)] {
            let d = engineFetchDue(engineUsable: false, lastAttempt: t0.addingTimeInterval(-ago), lastAttemptFailed: failed, lastCheck: nil, now: t0, interrupted: cut)
            out.append("\(label): \(d ? "fetch" : "wait")")
        }
        out.append("# was the recorded attempt cut off? (recorded process, this process, the program under that number now)")
        for (rec, prog) in [(nil, nil), (Int32(500), nil), (Int32(500), "/Applications/Calendar Desk.app/Contents/MacOS/CalendarDesk"), (Int32(500), "/usr/libexec/other"), (Int32(42), "/x/CalendarDesk")] as [(Int32?, String?)] {
            out.append("recorded \(rec.map(String.init) ?? "none"), now \(prog ?? "nothing"): \(engineFetchInterrupted(recordedPID: rec, ownPID: 42, programAtPID: prog) ? "cut off: fetch again now" : "not cut off")")
        }
        out.append("# a download left running by an earlier Calendar Desk")
        let part = "/tmp/cd-settings/cache/firefox-161.0.1.dmg.part"
        let ps = " 101     1 /usr/bin/curl -fL -C - --retry 3 --connect-timeout 20 -o \(part) https://download-installer.cdn.mozilla.net/x.dmg\n 102 1 /usr/bin/curl -o /tmp/other https://x\n 103 1 /bin/zsh -c curl -o \(part) x\n 104 1 /usr/bin/curl -fL -o \(part)2 x\n 105 777 /usr/bin/curl -fL -C - -o \(part) https://x (its Calendar Desk still runs)\n"
        out.append("left running: \(orphanDownloadPIDs(ps, partial: part).map(String.init).joined(separator: ", "))")
        out.append("# Mozilla's image still attached from a cut-off install (hdiutil info -plist)")
        let info = #"<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>images</key><array><dict><key>image-path</key><string>/tmp/cd-settings/cache/firefox-161.0.1.dmg</string><key>system-entities</key><array><dict><key>dev-entry</key><string>/dev/disk12s1</string><key>mount-point</key><string>/private/var/folders/T/calendar-desk-engine-1</string></dict><dict><key>dev-entry</key><string>/dev/disk12</string></dict></array></dict><dict><key>image-path</key><string>/tmp/other.dmg</string><key>system-entities</key><array><dict><key>dev-entry</key><string>/dev/disk13</string></dict></array></dict></array></dict></plist>"#
        out.append("ours attached as: \(attachedImageDisks(info, imagePath: "/tmp/cd-settings/cache/firefox-161.0.1.dmg").joined(separator: ", "))")
        out.append("another image: \(attachedImageDisks(info, imagePath: "/tmp/none.dmg").count) disks; not a plist: \(attachedImageDisks("x", imagePath: "/x").count) disks")
        out.append("# why a download failed (curl's exit status)")
        for rc in [6, 7, 28, 56, 22, 23, 60, 130, 99] as [Int32] { out.append("curl \(rc): \(engineDownloadFailure(curlStatus: rc))") }
        out.append("# progress (bytes on disk, size Mozilla announced)")
        for (have, total) in [(0, 166986443), (75143899, 166986443), (166986443, 166986443), (10, nil), (10, 0)] as [(Int64, Int64?)] {
            out.append("\(have) of \(total.map(String.init) ?? "unknown"): \(engineDownloadProgress(have: have, total: total).map { String(format: "%.2f", $0) } ?? "unknown")")
        }
        out.append("# a version that was refused")
        for (v, r) in [("151.0", "151.0"), ("151.0.1", "151.0"), ("151.0", nil)] as [(String, String?)] {
            out.append("offered \(v), refused \(r ?? "none"): \(engineFetchSkips(version: v, refused: r) ? "do not download" : "download")")
        }
        for m in ["Mozilla's copy was not accepted: the signature does not verify as Mozilla's", "Mozilla's signature is not untouched: unexpected: x", "download failed", "copying the engine failed"] {
            out.append("\(m.prefix(40)): \(engineInstallRefused(m) ? "refused" : "not a refusal")")
        }
        out.append("# entitlement (plist)")
        func ent(_ v: String) -> String { "Executable=/x\n<?xml version=\"1.0\" encoding=\"UTF-8\"?><!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\"><plist version=\"1.0\"><dict>\(v)</dict></plist>\n" }
        let k = "<key>\(Engine.entitlement)</key>"
        for (name, text) in [("true", ent(k + "<true/>")), ("false", ent(k + "<false/>")), ("string true", ent(k + "<string>true</string>")), ("missing", ent("<key>other</key><true/>")), ("not a plist", "nothing")] {
            out.append("\(name): \(entitlementIsTrue(text) ? "yes" : "no")")
        }
        out.append("# the running Calendar window")
        let eng = "/tmp/e/Firefox.app/Contents/MacOS/firefox"
        for exe in [eng, "/opt/homebrew/Cellar/x/runtime/Firefox.app/Contents/MacOS/firefox", nil] as [String?] {
            out.append("\(exe ?? "(unknown)") -> \(runningIsEngine(executable: exe, engineExecutable: eng) ? "engine: open the page with the engine" : "firefoxpwa: --direct-launch")")
        }
        out.append("# profile files")
        let d = Date(timeIntervalSince1970: 1000)
        out.append("source newer: \(profileFilesNeedCopy(source: d.addingTimeInterval(5), profile: d)), same: \(profileFilesNeedCopy(source: d, profile: d)), profile has none: \(profileFilesNeedCopy(source: d, profile: nil)), no source: \(profileFilesNeedCopy(source: nil, profile: d))")
        out.append("# start arguments")
        out.append(engineArguments(siteID: "SITE", profile: "/p/profiles/PROF", url: URL(string: "https://docs.google.com/document/d/abc")).joined(separator: " "))
        out.append(engineArguments(siteID: "SITE", profile: "/p/profiles/PROF", url: nil).joined(separator: " "))
        out.append(engineOpenArguments(app: "/e/Firefox.app", siteID: "SITE", profile: "/p/profiles/PROF", url: nil).joined(separator: " "))
        return out
    }
}

// MARK: - Running tools

/// Runs a program to the end; its output goes through temporary files so a long codesign listing can never fill a pipe.
func runTool(_ path: String, _ args: [String]) -> (status: Int32, text: String) {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("calendar-desk-tool-\(UUID().uuidString)")
    FileManager.default.createFile(atPath: tmp.path, contents: nil)
    defer { try? FileManager.default.removeItem(at: tmp) }
    guard let out = try? FileHandle(forWritingTo: tmp) else { return (-1, "") }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path); p.arguments = args
    p.standardOutput = out; p.standardError = out   // codesign reports on stderr: one text holds both
    do { try p.run() } catch { try? out.close(); return (-1, "\(error)") }
    p.waitUntilExit(); try? out.close()
    return (p.terminationStatus, (try? String(contentsOf: tmp, encoding: .utf8)) ?? "")
}

func executablePath(pid: pid_t) -> String? {
    var buf = [CChar](repeating: 0, count: 4096)
    return proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 ? String(cString: buf) : nil
}

func bundleVersion(_ app: URL) -> String? {
    (NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String)
}

// MARK: - The installed engine

extension Engine {
    static var next: URL { Config.engineDir.appendingPathComponent("Firefox.app.next") }
    static var part: URL { Config.engineDir.appendingPathComponent("Firefox.app.part") }
    static var executable: String { Config.engineApp.appendingPathComponent("Contents/MacOS/firefox").path }

    static func log(_ line: String) {
        Config.ensureDir()
        appendOpenLog("\(ISO8601DateFormatter().string(from: Date())) \(Scrubber.line(line))", to: Config.dir.appendingPathComponent("engine.log"))
    }

    /// The quick check before a launch: fast, no deep verification. nil problem = fine.
    static func quickCheck(_ app: URL) -> (version: String?, problem: String?) {
        let version = bundleVersion(app)
        guard version != nil else { return (nil, "no version in Info.plist") }
        if !satisfiesMozillaRequirement(app) { return (version, "not signed by Mozilla (requirement not met)") }
        if let p = NativeArch.rosettaProblem(appleSilicon: NativeArch.isAppleSilicon, cpuTypes: MachO.cpuTypes(app.appendingPathComponent("Contents/MacOS/firefox").path)) {
            return (version, p)   // a Mozilla build for Intel Macs only: the window would show Firefox's Rosetta bar
        }
        for f in ourFiles where !FileManager.default.fileExists(atPath: app.appendingPathComponent("Contents/Resources/" + f.path).path) {
            return (version, "\(f.path) is missing")
        }
        return (version, nil)
    }

    /// Mozilla's signature on the program itself, against Apple's chain, without looking at the resource files (a copy with our
    /// three added files fails the seal on purpose; the seal is judged by `sealCheck`). False for an ad hoc or any other signature.
    static func satisfiesMozillaRequirement(_ app: URL) -> Bool {
        var code: SecStaticCode?, req: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let c = code,
              SecRequirementCreateWithString(requirement as CFString, [], &req) == errSecSuccess, let r = req else { return false }
        return SecStaticCodeCheckValidityWithErrors(c, SecCSFlags(rawValue: kSecCSDoNotValidateResources), r, nil) == errSecSuccess
    }

    static func failedMarkerVersion() -> String? {
        guard let t = try? String(contentsOf: Config.engineFailedMarker, encoding: .utf8) else { return nil }
        return t.split(separator: "\n").first.map(String.init) ?? ""
    }

    static func markFailed(version: String?) {
        try? FileManager.default.createDirectory(at: Config.engineDir, withIntermediateDirectories: true)
        try? "\(version ?? "unknown")\n\(ISO8601DateFormatter().string(from: Date()))\n".write(to: Config.engineFailedMarker, atomically: true, encoding: .utf8)
        log("the engine ended before a window showed (version \(version ?? "unknown")); the Calendar window opens through firefoxpwa until a new engine version is installed")
    }

    static func facts() -> EngineFacts {
        var f = EngineFacts()
        let fm = FileManager.default
        f.installed = fm.fileExists(atPath: Config.engineApp.path)
        if f.installed { let q = quickCheck(Config.engineApp); f.version = q.version; f.problem = q.problem }
        if fm.fileExists(atPath: next.path) { f.nextVersion = bundleVersion(next) }
        f.failedVersion = failedMarkerVersion()
        if let site = calendarSite() {
            f.profileVersion = (try? String(contentsOf: site.profile.appendingPathComponent("compatibility.ini"), encoding: .utf8)).flatMap(compatibilityLastVersion)
            f.windowRunning = runningPID(siteID: site.id) != nil
        }
        return f
    }

    /// Whether the engine would start the window now, without changing anything (a waiting update counts as ready).
    static func coldRouteUsesEngine() -> Bool { engineRoute(facts()).useEngine }

    /// The lock file: a start holds it shared from the route decision until its window is up; a swap needs it exclusively.
    static var swapLockPath: String { Config.engineDir.appendingPathComponent(".install.lock").path }

    /// The route for a cold start. `swapped`: a waiting update was swapped in (or none waits); when it could not be (the lock is held
    /// by another start), the update does not count.
    static func coldRoute(swapped: Bool) -> (useEngine: Bool, reason: String) {
        var f = facts()
        if !swapped { f.nextVersion = nil }
        return engineRoute(f)
    }

    // MARK: install

    /// Moves a verified copy in place of Firefox.app (the old one is set aside first and put back if this fails).
    @discardableResult
    static func swapIn(_ new: URL) -> Bool {
        let fm = FileManager.default
        let old = Config.engineDir.appendingPathComponent("Firefox.app.old")
        try? fm.removeItem(at: old)
        let hadOld = fm.fileExists(atPath: Config.engineApp.path)
        do {
            if hadOld { try fm.moveItem(at: Config.engineApp, to: old) }
            do { try fm.moveItem(at: new, to: Config.engineApp) }
            catch { if hadOld { try? fm.moveItem(at: old, to: Config.engineApp) }; throw error }
        } catch { log("could not put the new engine in place: \(error.localizedDescription)"); return false }
        try? fm.removeItem(at: old)
        try? fm.removeItem(at: Config.engineFailedMarker)   // a new version gets its own chance
        return true
    }

    static func swapNextIfWaiting() {
        guard FileManager.default.fileExists(atPath: next.path) else { return }
        if swapIn(next) { log("the prepared engine update is in use now (\(bundleVersion(Config.engineApp) ?? "?"))") }
    }

    /// Checks Mozilla's untouched copy: its signature, who signed it and the passkey entitlement. nil = good, else what is wrong.
    static func verifyPristine(_ app: URL) -> String? {
        guard FileManager.default.fileExists(atPath: app.appendingPathComponent("Contents/Info.plist").path) else { return "no Firefox.app there" }
        if runTool("/usr/bin/codesign", ["--verify", "--deep", "--strict", "-R=" + requirement, app.path]).status != 0 { return "the signature does not verify as Mozilla's" }
        if !entitlementIsTrue(runTool("/usr/bin/codesign", ["-d", "--entitlements", "-", "--xml", app.path]).text) { return "the passkey entitlement is missing" }
        return nil
    }

    /// Installs from a disk image or a Firefox.app folder. Any failure: the partial copy is deleted, one line goes to engine.log, the old engine stays.
    static func install(from source: URL) -> (ok: Bool, message: String) {
        func fail(_ m: String) -> (Bool, String) { log("install failed: \(m)"); try? FileManager.default.removeItem(at: part); return (false, m) }
        let fm = FileManager.default
        do { try fm.createDirectory(at: Config.engineDir, withIntermediateDirectories: true) } catch { return fail("cannot create the engine folder") }
        // one install at a time (the install script, the background fetch and the command line may meet)
        let lockFD = open(Config.engineDir.appendingPathComponent(".installing.lock").path, O_CREAT | O_RDWR, 0o600)
        defer { if lockFD >= 0 { flock(lockFD, LOCK_UN); close(lockFD) } }
        if lockFD >= 0, flock(lockFD, LOCK_EX | LOCK_NB) != 0 { return (false, "another engine install is running") }

        var app = source
        var mount: URL?
        defer {
            if let m = mount {
                if runTool("/usr/bin/hdiutil", ["detach", m.path, "-quiet"]).status != 0 { _ = runTool("/usr/bin/hdiutil", ["detach", "-force", m.path, "-quiet"]) }
                try? fm.removeItem(at: m)
            }
        }
        if source.pathExtension.lowercased() == "dmg" {
            var buf = [CChar](repeating: 0, count: Int(PATH_MAX))
            let real = realpath(source.path, &buf) != nil ? String(cString: buf) : source.path
            for disk in attachedImageDisks(runTool("/usr/bin/hdiutil", ["info", "-plist"]).text, imagePath: real) + (real == source.path ? [] : attachedImageDisks(runTool("/usr/bin/hdiutil", ["info", "-plist"]).text, imagePath: source.path)) {
                log("Mozilla's image was still open from an install that was cut off; closing it first")
                if runTool("/usr/bin/hdiutil", ["detach", disk, "-quiet"]).status != 0 { _ = runTool("/usr/bin/hdiutil", ["detach", "-force", disk, "-quiet"]) }
            }
            let m = fm.temporaryDirectory.appendingPathComponent("calendar-desk-engine-\(UUID().uuidString)")
            try? fm.createDirectory(at: m, withIntermediateDirectories: true)
            mount = m
            if runTool("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-noverify", "-noautoopen", "-mountpoint", m.path, source.path]).status != 0 { mount = nil; try? fm.removeItem(at: m); return fail("the disk image could not be opened") }
            app = m.appendingPathComponent("Firefox.app")
        }
        if let p = verifyPristine(app) { return fail("Mozilla's copy was not accepted: \(p)") }
        guard let version = bundleVersion(app) else { return fail("no version in Mozilla's copy") }
        let current = quickCheck(Config.engineApp)
        if fm.fileExists(atPath: Config.engineApp.path), current.problem == nil, current.version == version { return (true, "already installed, version \(version)") }

        try? fm.removeItem(at: part)
        if runTool("/usr/bin/ditto", [app.path, part.path]).status != 0 { return fail("copying the engine failed") }
        for f in ourFiles {
            let u = part.appendingPathComponent("Contents/Resources/" + f.path)
            do { try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try Data(f.content.utf8).write(to: u) }
            catch { return fail("could not write \(f.path)") }
        }
        // macOS checks a program the first time it runs (measured on a fresh Mac: 3 to 4 seconds, which 0.3.0 spent after the click
        // on Sign In). The check stays with the copy when it is moved into place, so the copy runs once here (it only prints its
        // version), while its seal is checked.
        let firstRun = firstRunCheck(part)
        var seal = sealCheck(part)
        finishFirstRunCheck(firstRun)
        if !seal.ok, firstRun != nil { seal = sealCheck(part) }   // a refused seal blocks that version for good: never judged while the copy ran
        guard seal.ok else { return fail("Mozilla's signature is not untouched: \(seal.why)") }

        // the swap needs the exclusive lock: a Calendar start holds it shared while it decides and starts the engine
        let swapFD = open(swapLockPath, O_CREAT | O_RDWR, 0o600)
        defer { if swapFD >= 0 { flock(swapFD, LOCK_UN); close(swapFD) } }
        let running = calendarSite().map { runningPID(siteID: $0.id) != nil } ?? false
        if running || swapFD < 0 || flock(swapFD, LOCK_EX | LOCK_NB) != 0 {   // never under a running window or a starting one: swapped in at the next start
            try? fm.removeItem(at: next)
            do { try fm.moveItem(at: part, to: next) } catch { return fail("could not prepare the update") }
            log("engine \(version) prepared (Firefox.app.next); it is used at the next start of the Calendar window")
            return (true, "engine \(version) prepared; it is used at the next start")
        }
        try? fm.removeItem(at: next)
        guard swapIn(part) else { return fail("could not put the engine in place") }
        log("engine \(version) installed")
        return (true, "installed, version \(version)")
    }

    /// Starts `firefox --version` of a copy: the program runs once and macOS does its first-launch check of it now. nil when it
    /// could not be started (nothing depends on it: the check then happens at the first start of the window, as before).
    static func firstRunCheck(_ app: URL) -> Process? {
        let p = Process()
        p.executableURL = app.appendingPathComponent("Contents/MacOS/firefox")
        p.arguments = ["--version"]
        NativeArch.prefer(p)   // macOS's first-launch check of the part that will run
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        return (try? p.run()) != nil ? p : nil
    }
    /// Waits for it (at most 30 seconds; a copy that hangs is stopped).
    static func finishFirstRunCheck(_ p: Process?) {
        guard let p = p else { return }
        let deadline = Date().addingTimeInterval(30)
        while p.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        if p.isRunning { p.terminate() }
    }

    /// The deep verification of a copy that carries our files (also what --engine-status shows).
    static func sealCheck(_ app: URL) -> SealResult {
        var buf = [CChar](repeating: 0, count: Int(PATH_MAX))
        let path = realpath(app.path, &buf) != nil ? String(cString: buf) : app.path   // codesign prints the real path (/private/var...)
        return engineSealCheck(runTool("/usr/bin/codesign", ["--verify", "--deep", "--strict", "-vvvv", path]).text, appPath: path)
    }

    // MARK: start

    /// `<prefix>/share/firefoxpwa/userchrome` or `<prefix>/opt/firefoxpwa/share/userchrome`, found from firefoxpwa's path (a Homebrew link or its real place).
    /// The firefoxpwa inside Calendar Desk keeps them in Contents/Resources/firefoxpwa/userchrome (its FFPWA_SYSDATA).
    static func userchromeDir(firefoxpwa: String) -> URL? {
        let fm = FileManager.default
        var found: URL?
        if let data = BundledFirefoxPWA.environment(bin: firefoxpwa)["FFPWA_SYSDATA"] {
            let u = URL(fileURLWithPath: data).appendingPathComponent("userchrome")
            return fm.fileExists(atPath: u.appendingPathComponent("profile/chrome/pwa/chrome.sys.mjs").path) ? u : nil
        }
        for path in [firefoxpwa, URL(fileURLWithPath: firefoxpwa).resolvingSymlinksInPath().path] {
            let prefix = URL(fileURLWithPath: path).deletingLastPathComponent().deletingLastPathComponent()
            for c in ["share/firefoxpwa/userchrome", "opt/firefoxpwa/share/userchrome", "share/userchrome"] {
                let u = prefix.appendingPathComponent(c)
                if found == nil, fm.fileExists(atPath: u.appendingPathComponent("profile/chrome/pwa/chrome.sys.mjs").path) { found = u }
            }
        }
        return found
    }

    /// Copies firefoxpwa's profile files into the profile when they are newer, as firefoxpwa does before it starts.
    static func syncProfileFiles(profile: URL, firefoxpwa: String) {
        guard let src = userchromeDir(firefoxpwa: firefoxpwa)?.appendingPathComponent("profile") else { return }
        func mtime(_ u: URL) -> Date? { (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date }
        let rel = "chrome/pwa/chrome.sys.mjs"
        guard profileFilesNeedCopy(source: mtime(src.appendingPathComponent(rel)), profile: mtime(profile.appendingPathComponent(rel))) else { return }
        if runTool("/usr/bin/ditto", [src.path, profile.path]).status != 0 { log("could not copy firefoxpwa's profile files") }
    }

    /// The app file when its starter runs the engine now (the starter written for this engine path), else nil.
    static func appFileStartingEngine(siteName: String) -> URL? {
        guard let app = calendarAppFile(name: siteName),
              let text = try? String(contentsOf: loaderURL(app), encoding: .utf8) else { return nil }
        return starterRunsEngine(text, engine: executable) ? app : nil
    }

    /// Starts the engine on the Calendar app's profile. nil when it could not be started.
    static func spawn(site: (id: String, profile: URL, name: String), url: URL?, throughAppFile: Bool = true) -> Bool {
        // Through LaunchServices (`open -n -a`), not as our child: macOS then treats Firefox as its own app, so its passkey
        // permission prompt names Firefox and the permission is Firefox's. Started as a child, macOS asked on behalf of the
        // parent program instead (measured 3 Dec: "Allow <parent> to access your accounts with saved passkeys?").
        // Through the app file, whose starter runs the engine's program: macOS shows the app file's icon (today's date) and
        // name on the Dock and in Cmd-Tab from the start, never Firefox's (measured 3 Dec; the passkey prompt is unchanged).
        // -n: a new copy of this bundle even when the person's own Firefox (same bundle id) is running.
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = engineSpawnArguments(appFile: throughAppFile ? appFileStartingEngine(siteName: site.name)?.path : nil, engineApp: Config.engineApp.path,
                                           siteID: site.id, profile: site.profile.path, url: url)
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    /// Waits for the window of a just-started engine. false = no engine process came up, or it ended before any window was on
    /// screen (within the usual deadline).
    static func watch(siteID: String) -> Bool {
        let deadline = Date().addingTimeInterval(CalendarApp.windowDeadline)
        var seen = false
        while Date() < deadline {
            if let p = runningPID(siteID: siteID) { seen = true; if calendarWindowState(pid: p) == .visible { return true } }
            else if seen { return false }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return seen   // still running, only slow: the caller's own deadline note covers it
    }

    /// A cold start (nothing runs): the engine when the route says so, else firefoxpwa's own start. Blocking; `hide` hides the window once it shows.
    /// The swap lock is held shared from the route decision until the window is up, so an install cannot swap the engine under it.
    static func coldStart(site: (id: String, profile: URL, name: String), bin: String, url: URL?, hide: Bool = false) {
        try? FileManager.default.createDirectory(at: Config.engineDir, withIntermediateDirectories: true)
        let fd = open(swapLockPath, O_CREAT | O_RDWR, 0o600)
        defer { if fd >= 0 { flock(fd, LOCK_UN); close(fd) } }
        var swapped = false
        if fd >= 0, flock(fd, LOCK_EX | LOCK_NB) == 0 { swapNextIfWaiting(); swapped = true }   // nobody else holds it: swap, then share
        if fd >= 0 { flock(fd, LOCK_SH) }
        let route = coldRoute(swapped: swapped)
        if route.useEngine {
            let version = bundleVersion(Config.engineApp)   // read before the start: it is what is marked if this start fails
            if !DateIconKeeper.iconIsCurrent() { _ = try? DateIcon.updateCalendarAppIcon() }   // it opens showing today's date
            if appFileStartingEngine(siteName: site.name) == nil { applyStarter() }   // started through the app file: its icon on the Dock
            syncProfileFiles(profile: site.profile, firefoxpwa: bin)
            let page = (url != nil && !calendarURLIsStartPage(url)) ? url : nil   // the start page opens by itself
            let viaAppFile = appFileStartingEngine(siteName: site.name) != nil
            if spawn(site: site, url: page), watch(siteID: site.id) {
                if hide, let p = runningPID(siteID: site.id) { NSRunningApplication(processIdentifier: p)?.hide() }
                return
            }
            // it ended with no window: but another start (the app file, a second click) may have brought one up meanwhile
            Thread.sleep(forTimeInterval: 2)
            if runningPID(siteID: site.id) != nil { return }
            // the app file may be what failed (firefoxpwa rewrote its starter just then): once more as Firefox.app, as in 0.2.1,
            // before the engine itself is marked failed
            if viaAppFile {
                log("the start through the app file showed no window; trying Firefox.app itself")
                if spawn(site: site, url: page, throughAppFile: false), watch(siteID: site.id) {
                    if hide, let p = runningPID(siteID: site.id) { NSRunningApplication(processIdentifier: p)?.hide() }
                    return
                }
                Thread.sleep(forTimeInterval: 2)
                if runningPID(siteID: site.id) != nil { return }
            }
            markFailed(version: version)
        } else if runningPID(siteID: site.id) != nil { return }
        // firefoxpwa's engine, through the app file when its starter can (the Dock shows the app file's date icon and name, as in
        // 0.2.0); else as Calendar Desk's child, the way it was before. The profile may last have been used by the newer engine,
        // hence --allow-downgrade (the starter's line has it too).
        if let app = calendarAppFile(name: site.name) {
            let env = BundledFirefoxPWA.environment(bin: bin)
            func readsFlag() -> Bool {
                starterRunsFirefoxPWA((try? String(contentsOf: loaderURL(app), encoding: .utf8)) ?? "", siteID: site.id, firefoxpwa: bin, env: env)
            }
            if !readsFlag() { applyStarter() }
            if readsFlag() {
                if !DateIconKeeper.iconIsCurrent() { _ = try? DateIcon.updateCalendarAppIcon() }
                let o = Process()
                o.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                o.arguments = firefoxPWAViaAppFileArguments(appFile: app.path, url: url, background: hide)
                o.standardOutput = FileHandle.nullDevice; o.standardError = FileHandle.nullDevice
                if (try? o.run()) != nil {
                    o.waitUntilExit()
                    // `open` only says the starter ran: the window's program must show up (firefoxpwa may have rewritten the
                    // starter just then, and its own would refuse the flag); else the start below, as before
                    if o.terminationStatus == 0 {
                        for _ in 0..<50 where runningPID(siteID: site.id) == nil { Thread.sleep(forTimeInterval: 0.2) }
                        if runningPID(siteID: site.id) != nil { return }
                        log("the start of firefoxpwa through the app file showed no window program; starting it directly")
                    }
                }
            }
        }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: bin)
        proc.arguments = calendarLaunchArguments(siteID: site.id, url: url, allowDowngrade: true)
        NativeArch.prefer(proc)   // on Apple silicon, never through Rosetta
        proc.standardOutput = FileHandle.nullDevice; proc.standardError = FileHandle.nullDevice
        try? proc.run()
    }

    // MARK: the app file's starter

    static func loaderURL(_ appFile: URL) -> URL { appFile.appendingPathComponent("Contents/MacOS/loader") }

    /// True when the app file's starter is ours (then the app file must never be used to start the window: it would loop back here).
    static func starterIsOurs(_ appFile: URL) -> Bool {
        ((try? String(contentsOf: loaderURL(appFile), encoding: .utf8)) ?? "").contains(engineLoaderMarker)
    }

    /// With the engine ready, or with the firefoxpwa inside Calendar Desk (its own starter would not find its files when started from
    /// Spotlight or the Dock), the app file's starter opens Calendar Desk (which starts the window); otherwise the app file is left alone.
    static func applyStarter() {
        guard let site = calendarSite(), let bin = firefoxPWAPath(), let app = calendarAppFile(name: site.name) else { return }
        let env = BundledFirefoxPWA.environment(bin: bin)
        guard engineRoute(facts()).useEngine || !env.isEmpty else { return }
        let loader = loaderURL(app)
        let script = engineLoaderScript(siteID: site.id, firefoxpwa: bin, bundleID: Requirements.bundleID, env: env, engine: executable)
        let current = try? String(contentsOf: loader, encoding: .utf8)
        if current == script { return }
        let fm = FileManager.default
        let original = loader.appendingPathExtension("firefoxpwa")
        if !fm.fileExists(atPath: original.path), fm.fileExists(atPath: loader.path), !starterIsOurs(app) { try? fm.copyItem(at: loader, to: original) }   // kept once
        do {   // written aside and renamed: a start that reads the file never sees half of it
            let tmp = loader.deletingLastPathComponent().appendingPathComponent(".loader.\(UUID().uuidString)")
            try Data(script.utf8).write(to: tmp)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmp.path)
            if rename(tmp.path, loader.path) != 0 { try? fm.removeItem(at: tmp); throw CocoaError(.fileWriteUnknown) }
        } catch { log("could not write the app file's starter: \(error.localizedDescription)") }
    }

    static func applyStarterAsync() { DispatchQueue.global(qos: .utility).async { applyStarter() } }
}

// MARK: - Fetching Mozilla's Firefox for people who already have Calendar Desk

enum EngineUpdater {
    static var stateFile: URL { Config.dir.appendingPathComponent("engine-fetch.txt") }
    static var cacheDir: URL { Config.dir.appendingPathComponent("cache") }

    /// Never in tests (NEXTCAL_HOME set) unless NEXTCAL_ENGINE_FETCH=1.
    static var allowed: Bool {
        let e = ProcessInfo.processInfo.environment
        return e["NEXTCAL_HOME"] == nil || e["NEXTCAL_ENGINE_FETCH"] == "1"
    }

    /// The disk image Mozilla's link points to now: its address and version. Reads the redirect only (a few hundred bytes).
    static func latest() -> (url: String, version: String)? {
        let r = runTool("/usr/bin/curl", ["-sIL", "-o", "/dev/null", "-w", "%{url_effective}\n%header{content-length}", "--connect-timeout", "15", "--max-time", "60", Engine.mozURL])
        let lines = r.text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard r.status == 0, let url = lines.first, let v = engineVersionFromURL(url) else { lastFailure = r.status == 0 ? "Mozilla's answer had no version" : engineDownloadFailure(curlStatus: r.status); return nil }
        expectedSize = lines.count > 1 ? Int64(lines[1]) : nil
        return (url, v)
    }

    /// While a download runs: the size Mozilla announced, the partial file, and the plain reason of the last failure.
    /// Written by the fetch thread, read by the status refresh and at quit: every one behind `stateLock`.
    private static let stateLock = NSLock()
    private static func locked<T>(_ f: () -> T) -> T { stateLock.lock(); defer { stateLock.unlock() }; return f() }
    private static var _expectedSize: Int64?, _downloading: URL?, _lastFailure: String?, _installing = false, _download: Process?, _stopping = false
    static var expectedSize: Int64? { get { locked { _expectedSize } } set { locked { _expectedSize = newValue } } }
    static var downloading: URL? { get { locked { _downloading } } set { locked { _downloading = newValue } } }
    static var lastFailure: String? { get { locked { _lastFailure } } set { locked { _lastFailure = newValue } } }
    /// The download now, 0...1 (nil: none runs, or its size is unknown and `isDownloading` tells).
    static var progress: Double? {
        if installing { return 1 }   // downloaded: being checked and copied
        guard let p = downloading else { return nil }
        let have = ((try? FileManager.default.attributesOfItem(atPath: p.path))?[.size] as? NSNumber)?.int64Value ?? 0
        return engineDownloadProgress(have: have, total: expectedSize)
    }
    static var isDownloading: Bool { downloading != nil || installing }
    static var installing: Bool { get { locked { _installing } } set { locked { _installing = newValue } } }
    /// The running download, so a quit can end it (else it goes on alone and nobody installs what it fetched).
    static var download: Process? { get { locked { _download } } set { locked { _download = newValue } } }
    static func stopDownload() { stopping = true; if let d = download, d.isRunning { d.terminate() } }
    /// Set when Calendar Desk quits: the attempt then stays marked running, so the next start sees it cut off (not failed).
    static var stopping: Bool { get { locked { _stopping } } set { locked { _stopping = newValue } } }

    /// Downloads (resumable) and installs. Blocking. The disk image is deleted after a good install or a refused copy.
    static func downloadAndInstall(_ l: (url: String, version: String)) -> (ok: Bool, message: String) {
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let dmg = cacheDir.appendingPathComponent("firefox-\(l.version).dmg"), partial = dmg.appendingPathExtension("part")
        if !FileManager.default.fileExists(atPath: dmg.path) {
            // a download an earlier Calendar Desk left running writes the same file: it is stopped, this one resumes from its bytes
            let orphans = orphanDownloadPIDs(runTool("/bin/ps", ["-axo", "pid=,ppid=,command="]).text, partial: partial.path)
            if !orphans.isEmpty { Engine.log("stopping a download left by an earlier Calendar Desk (\(orphans.count))"); orphans.forEach { kill($0, SIGTERM) }; Thread.sleep(forTimeInterval: 1) }
            downloading = partial
            defer { downloading = nil }
            // a stall of a minute ends the try (curl 28) instead of hanging; -C - resumes what is on disk, also a complete file
            let common = ["-fL", "--retry", "3", "--retry-delay", "5", "--connect-timeout", "20", "--speed-limit", "1024", "--speed-time", "60"]
            var rc = runDownload(common + ["-C", "-", "-o", partial.path, l.url])
            if rc == 33 || rc == 36 { try? FileManager.default.removeItem(at: partial); rc = runDownload(common + ["-o", partial.path, l.url]) }
            guard rc == 0 else {
                let why = engineDownloadFailure(curlStatus: rc)
                lastFailure = why
                Engine.log("download failed: \(why) (curl \(rc)); it resumes at the next try"); return (false, "download failed: " + why)
            }
            try? FileManager.default.moveItem(at: partial, to: dmg)
        }
        installing = true; changed?()
        defer { installing = false }
        let r = Engine.install(from: dmg)
        if r.ok { warmUp(prepared: r.message.contains("prepared")) }
        if r.ok || engineInstallRefused(r.message) { try? FileManager.default.removeItem(at: dmg) }
        if !r.ok { lastFailure = r.message }
        return r
    }

    /// Runs the new Firefox once (`--version`, no window): macOS checks a newly copied app at its first start, which took 86 to 141 s
    /// for Mozilla's Firefox on a Mac mini (3 Dec). Done here, in the background, the window's restart afterwards takes seconds;
    /// the check stays valid when Firefox.app.next is moved into place.
    static func warmUp(prepared: Bool) {
        let app = prepared ? Engine.next : Config.engineApp
        let t0 = Date()
        let p = Process()
        p.executableURL = app.appendingPathComponent("Contents/MacOS/firefox"); p.arguments = ["--version"]
        NativeArch.prefer(p)
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return }
        let deadline = Date().addingTimeInterval(600)
        while p.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        if p.isRunning { p.terminate() }
        Engine.log(String(format: "macOS's first-start check of the new Firefox took %.0f s", Date().timeIntervalSince(t0)))
    }

    /// curl, as a child this program can stop when it quits (runTool would leave it running alone).
    private static func runDownload(_ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/curl"); p.arguments = args
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        download = p
        p.waitUntilExit()
        download = nil
        return p.terminationReason == .uncaughtSignal ? 130 : p.terminationStatus
    }

    /// The state file: line 1 the last attempt (epoch), 2 the last good check (0 = none yet; not a progress), 3 "1" when the last attempt
    /// failed, 4 a refused version, 5 the process number of the Calendar Desk whose attempt is running (empty when none runs), 6 why
    /// the last attempt failed, in plain words. Files written by 0.2.1 have lines 1 to 4 only.
    struct State { var attempt: Date?; var check: Date?; var failed = false; var refused: String?; var pid: Int32?; var why: String?; var legacy = false }
    static func load() -> State {
        let l = ((try? String(contentsOf: stateFile, encoding: .utf8)) ?? "").components(separatedBy: "\n")
        func d(_ i: Int) -> Date? { i < l.count ? TimeInterval(l[i]).flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil } : nil }
        func t(_ i: Int) -> String? { l.count > i && !l[i].isEmpty ? l[i] : nil }
        return State(attempt: d(0), check: d(1), failed: l.count > 2 && l[2] == "1", refused: t(3), pid: t(4).flatMap { Int32($0) }, why: t(5),
                     legacy: d(0) != nil && l.count < 6)
    }
    private static func save(_ s: State) {
        Config.ensureDir()
        let why = (s.why ?? "").replacingOccurrences(of: "\n", with: " ")
        try? "\(s.attempt?.timeIntervalSince1970 ?? 0)\n\(s.check?.timeIntervalSince1970 ?? 0)\n\(s.failed ? "1" : "0")\n\(s.refused ?? "")\n\(s.pid.map(String.init) ?? "")\n\(why)\n".write(to: stateFile, atomically: true, encoding: .utf8)
    }
    /// True when the recorded attempt was cut off (its Calendar Desk is gone). A "failed" in a file of 0.2.1 counts too: 0.2.1 wrote
    /// it before every attempt, so it cannot tell a failure from a quit (the owner's Mac on 3 Dec); it is tried once more at once.
    static func interrupted(_ st: State) -> Bool {
        if st.legacy, st.failed { return true }
        return engineFetchInterrupted(recordedPID: st.pid, ownPID: getpid(), programAtPID: st.pid.flatMap { executablePath(pid: $0) })
    }
    /// The plain reason of the last failed attempt, when the last attempt failed (for the menu and the passkey popup).
    static func failureNow() -> String? { let st = load(); return st.failed ? (st.why ?? "the download did not finish") : nil }


    private static let busy = NSLock()
    /// Called when anything the passkey status depends on changed (download start, end, failure): the menu and the window's note.
    static var changed: (() -> Void)?
    /// One round: when due, looks at Mozilla's link and fetches a missing or newer engine. Blocking (call it off the main thread).
    /// `force`: the person asked (Try Again): no waiting rule.
    static func round(force: Bool = false) {
        // not while the install script runs: it downloads the same engine (and the Calendar app now exists during it, CalendarPrep.swift)
        guard allowed, calendarAppIsSetUp(), !CalendarPrep.installRunning(), busy.try() else { return }
        defer { busy.unlock() }
        let f = Engine.facts()
        let usable = f.installed && f.problem == nil
        var st = load()
        let cut = interrupted(st)
        guard force || engineFetchDue(engineUsable: usable, lastAttempt: st.attempt, lastAttemptFailed: st.failed, lastCheck: st.check, now: Date(), interrupted: cut) else { return }
        if cut { Engine.log("the last fetch was cut off (Calendar Desk quit during it); trying again now") }
        // the attempt is marked running (with this process's number), not failed: a quit during it is seen as cut off at the next start
        st.attempt = Date(); st.failed = false; st.pid = getpid(); st.why = nil; save(st)
        lastFailure = nil
        changed?()
        defer { if !stopping { st.pid = nil; save(st); changed?() } }
        func failed(_ why: String) { st.failed = true; st.why = why }
        guard let l = latest() else { Engine.log("could not read the version Mozilla offers: \(lastFailure ?? "")"); failed(lastFailure ?? "Mozilla could not be reached"); return }
        if engineFetchSkips(version: l.version, refused: st.refused) { failed("Mozilla's copy of \(l.version) did not pass the signature check; a newer version is tried when Mozilla offers one"); return }   // refused before: not downloaded again
        let have = [f.version, f.nextVersion].compactMap { $0 }.max { compareVersions($0, $1) < 0 }
        if usable || f.nextVersion != nil, let h = have, compareVersions(l.version, h) <= 0 { st.check = Date(); return }
        let r = downloadAndInstall(l)
        if r.ok { st.check = Date(); Engine.applyStarterAsync() }
        else if engineInstallRefused(r.message) { st.refused = l.version; failed(r.message) }
        else { failed(lastFailure ?? r.message) }
    }

    private static var timer: Timer?
    /// At the app's real launch: one round now, then every hour and after the Mac wakes (the due rule keeps it to one try an hour, then once a day).
    static func start() {
        guard allowed else { return }
        func go() { DispatchQueue.global(qos: .background).async { round() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { go() }
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in go() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { go() }
        }
    }
}

// MARK: - Command line

enum EngineCommands {
    /// `--engine-status`
    static func status() -> [String] {
        let f = Engine.facts()
        var out = ["path: \(Config.engineApp.path)"]
        out.append("version: \(f.version ?? (f.installed ? "unknown" : "not installed"))")
        out.append("quick check: " + (!f.installed ? "no engine" : f.problem ?? "ok"))
        if f.installed { let s = Engine.sealCheck(Config.engineApp); out.append("seal check: \(s.ok ? "ok" : "FAILED") (\(s.why))") }
        if let n = f.nextVersion { out.append("prepared update: \(n)") }
        if let m = f.failedVersion { out.append("failed marker: version \(m)") }
        let r = engineRoute(f)
        out.append("route: \(r.useEngine ? "engine" : "firefoxpwa")")
        out.append("reason: \(r.reason)")
        return out
    }

    /// `--engine-fetch-due`: whether the background fetch would try now, from the real state file and engine folder (NEXTCAL_NOW sets now).
    static func fetchDue() -> [String] {
        let f = Engine.facts()
        let usable = f.installed && f.problem == nil
        let st = EngineUpdater.load()
        let cut = EngineUpdater.interrupted(st)
        let due = engineFetchDue(engineUsable: usable, lastAttempt: st.attempt, lastAttemptFailed: st.failed, lastCheck: st.check, now: now(), interrupted: cut)
        let iso = ISO8601DateFormatter()
        return ["engine usable: \(usable ? "yes" : "no")", "last attempt: \(st.attempt.map { iso.string(from: $0) } ?? "never")\(st.failed ? ", failed" : "")\(cut ? ", cut off" : "")",
                "why: \(st.why ?? "(not recorded)")", "fetch now: \(due ? "yes" : "no")"]
    }

    /// `--install-engine [--from <dmg or Firefox.app>]`; returns the exit status.
    static func install(args: [String]) -> Int32 {
        let r: (ok: Bool, message: String)
        if let i = args.firstIndex(of: "--from"), let p = args.dropFirst(i + 1).first {
            r = Engine.install(from: URL(fileURLWithPath: (p as NSString).expandingTildeInPath))
        } else if let l = EngineUpdater.latest() { r = EngineUpdater.downloadAndInstall(l) }
        else { r = (false, "could not read the version Mozilla offers"); Engine.log("install failed: " + r.message) }
        if r.ok { Engine.applyStarter() }
        print((r.ok ? "ok: " : "failed: ") + r.message)
        return r.ok ? 0 : 1
    }

    /// `--engine-seal-check <file with codesign output> [app path]`
    static func sealFile(args: [String]) -> [String] {
        guard let f = args.first, let t = try? String(contentsOfFile: f, encoding: .utf8) else { return ["usage: --engine-seal-check <file> [app path]"] }
        let r = engineSealCheck(t, appPath: args.dropFirst().first ?? "/Applications/Firefox.app")
        return ["\(r.ok ? "pass" : "FAIL"): \(r.why)"]
    }
}

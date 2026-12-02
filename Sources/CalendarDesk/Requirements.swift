import Cocoa

// MARK: - Requirements of the Calendar app
// The Calendar app needs four things on the Mac: Apple's Command Line Tools and Homebrew (to install the next one), the
// `firefoxpwa` program, and the Firefox engine that `firefoxpwa runtime install` downloads. Calendar Desk only LOOKS for them
// (files that exist; nothing is run or installed by the app). To install what is missing it writes a small script,
// Calendar Desk Setup.command, and opens it: macOS then opens a NEW Terminal window that runs it in plain sight. The app
// never sees a password and never installs anything in the background.
//
// The window shows exactly what is missing as a row of tiles, and the script's header lists the same items, both built
// from the same check result, so what the user read is what runs.

enum Requirement: String, CaseIterable {
    case clt, brew, firefoxpwa, runtime

    /// The tile of the Welcome window: a name and a caption of at most four words. No sizes.
    var name: String {
        switch self {
        case .brew: return "Homebrew"
        case .clt: return "Apple Developer Tools"
        case .firefoxpwa: return "Firefox PWA"
        case .runtime: return "Firefox engine"
        }
    }
    var caption: String {
        switch self {
        case .brew: return "Installs Mac tools"
        case .clt: return "From Apple"
        case .firefoxpwa: return "Calendar window"
        case .runtime: return "From Mozilla"
        }
    }
    /// One line for the header of the install script: the same name and caption as the tile.
    var sentence: String { "\(name): \(caption)" }

    /// The picture on the tile. Drawn by us from SF Symbols on a coloured rounded square; never a real logo.
    var symbol: String {
        switch self {
        case .brew: return "shippingbox.fill"
        case .clt: return "hammer.fill"
        case .firefoxpwa: return "macwindow"
        case .runtime: return "globe"
        }
    }
    var tileColor: NSColor {
        switch self {
        case .brew: return NSColor(srgbRed: 0.96, green: 0.62, blue: 0.16, alpha: 1)
        case .clt: return NSColor(srgbRed: 0.35, green: 0.40, blue: 0.48, alpha: 1)
        case .firefoxpwa: return NSColor(srgbRed: 0.10, green: 0.62, blue: 0.62, alpha: 1)
        case .runtime: return NSColor(srgbRed: 0.85, green: 0.26, blue: 0.18, alpha: 1)   // not the brand purple: the button alone carries the accent
        }
    }
}

/// Free space on the system volume. NEXTCAL_FAKE_FREE_SPACE=low|ok (tests).
enum FreeSpace {
    static let minimumBytes: Int64 = 5_000_000_000
    static func isLow() -> Bool {
        switch ProcessInfo.processInfo.environment["NEXTCAL_FAKE_FREE_SPACE"] {
        case "low": return true
        case "ok": return false
        default: break
        }
        let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = v?.volumeAvailableCapacityForImportantUsage else { return false }   // unknown: do not block
        return free < minimumBytes
    }
}

/// Pure. A step line of the Terminal script, numbered from the list of what is missing ("Step 1 of 2: ..."), like the Welcome window;
/// a step that is not on the list has no number.
func installStepLine(_ r: Requirement, items: [Requirement], _ text: String) -> String {
    guard let i = items.firstIndex(of: r) else { return text.prefix(1).uppercased() + text.dropFirst() }
    return "Step \(i + 1) of \(items.count): " + text
}

/// Pure. True when the app runs from a mounted disk image (a read-only volume under /Volumes) or from a translocated path
/// (macOS runs an app that was never moved from a copy under .../AppTranslocation/): in both it should be moved to Applications first.
func runsFromDiskImage(path: String, volumeReadOnly: Bool) -> Bool {
    path.contains("/AppTranslocation/") || (path.hasPrefix("/Volumes/") && volumeReadOnly)
}

/// Pure. Two copies of the app are running (same bundle id): the one started from Applications takes over from a copy that runs from
/// the disk image (that one can only say "drag me first"); in every other case the new copy hands over to the one already running.
enum LaunchHandover: String { case takeOver, handOver }
func launchHandover(otherFromDiskImage: Bool, selfFromDiskImage: Bool) -> LaunchHandover {
    otherFromDiskImage && !selfFromDiskImage ? .takeOver : .handOver
}

extension Requirements {
    /// Brings Apple's "Install Command Line Developer Tools" window forward; false when it is not running (the caller shows Terminal).
    @discardableResult
    static func showAppleInstaller() -> Bool {
        let app = NSWorkspace.shared.runningApplications.first {
            $0.bundleIdentifier == "com.apple.dt.CommandLineTools.installondemand" || $0.localizedName == "Install Command Line Developer Tools"
        }
        guard let a = app else { return false }
        return a.activate(options: [.activateIgnoringOtherApps])
    }
    /// NEXTCAL_FAKE_LOCATION=dmg|applications (tests) overrides where the app is believed to run from.
    static func runsFromDiskImageNow() -> Bool {
        switch ProcessInfo.processInfo.environment["NEXTCAL_FAKE_LOCATION"] {
        case "dmg": return true
        case "applications": return false
        default: break
        }
        let url = Bundle.main.bundleURL
        let ro = (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true
        return runsFromDiskImage(path: url.path, volumeReadOnly: ro)
    }
}

enum Requirements {
    static let scriptName = "Calendar Desk Setup.command"
    static let bundleID = "com.manlybeachlabs.calendar"

    static var scriptURL: URL { Config.dir.appendingPathComponent(scriptName) }
    /// Exists while the script runs in Terminal (the script removes it when it ends, however it ends).
    static var runningMarker: URL { Config.dir.appendingPathComponent("CalendarDesk-install.running") }
    /// Created when the script starts and kept after it ends (the window removes it at each click), so even a script that finishes
    /// between two checks of the window is known to have run.
    static var startedMarker: URL { Config.dir.appendingPathComponent("CalendarDesk-install.started") }
    /// The script writes the raw value of the step it starts (`clt`, `brew`, `firefoxpwa`, `runtime`); the window reads it.
    static var stepMarker: URL { Config.dir.appendingPathComponent("CalendarDesk-install.step") }
    /// `stop()` in the script writes one reason word: admin, network, clt-cancelled, brew, pwa, runtime (clt-timeout when Apple's tools never finish).
    static var failedMarker: URL { Config.dir.appendingPathComponent("CalendarDesk-install.failed") }
    static var runtimeApp: URL { Config.pwaBase.appendingPathComponent("runtime/Firefox.app") }

    static func commandLineToolsInstalled() -> Bool {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select"); p.arguments = ["-p"]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    /// What is missing. NEXTCAL_FAKE_DEPS (tests): `ready`, `missing` (everything) or `missing:brew,clt,firefoxpwa,runtime` (a subset).
    static func missing() -> [Requirement] {
        // NEXTCAL_FAKE_DEPS_FILE=<file> (tests): like NEXTCAL_FAKE_DEPS, read again at every check, so a test can "finish the install"
        let fromFile = Config.envPath("NEXTCAL_FAKE_DEPS_FILE").flatMap { try? String(contentsOf: $0, encoding: .utf8) }?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let fake = fromFile ?? ProcessInfo.processInfo.environment["NEXTCAL_FAKE_DEPS"], !fake.isEmpty {
            if fake == "ready" { return [] }
            if fake == "missing" { return Requirement.allCases }
            if fake.hasPrefix("missing:") { let some = fake.dropFirst(8).split(separator: ",").compactMap { Requirement(rawValue: String($0)) }; return Requirement.allCases.filter(some.contains) }
        }
        var m: [Requirement] = []
        let brew = homebrewPath() != nil, pwa = firefoxPWAPath() != nil
        if !brew || !pwa, !commandLineToolsInstalled() { m.append(.clt) }   // Homebrew needs them; nothing to ask for when only the engine is missing
        if !brew { m.append(.brew) }
        if !pwa { m.append(.firefoxpwa) }
        if !FileManager.default.fileExists(atPath: runtimeApp.path) { m.append(.runtime) }
        return Requirement.allCases.filter(m.contains)
    }

    /// The reason the last script run stopped, or nil when there is none.
    static func lastFailure() -> String? {
        guard let t = try? String(contentsOf: failedMarker, encoding: .utf8) else { return nil }
        let w = t.trimmingCharacters(in: .whitespacesAndNewlines)
        return w.isEmpty ? nil : w
    }

    /// Deletes the step, failed and started markers. Called before the script is opened, so none of them is left from an earlier run.
    static func clearMarkers() {
        for u in [stepMarker, failedMarker, startedMarker] { try? FileManager.default.removeItem(at: u) }
    }

    static func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// The script. Its header lists the same items as the window; every step first checks whether it is already done
    /// and skips itself then, so it can be run again. Its last line brings Calendar Desk back to the front.
    static func installScript(items: [Requirement]) -> String {
        let runtime = shellQuote(runtimeApp.path)
        let marker = shellQuote(runningMarker.path)
        let script = shellQuote(scriptURL.path)
        let started = shellQuote(startedMarker.path)
        let step = shellQuote(stepMarker.path)
        let failed = shellQuote(failedMarker.path)
        let list = items.map { "#   - " + $0.sentence }.joined(separator: "\n")
        let say = { (r: Requirement, text: String) in installStepLine(r, items: items, text) }
        let skip = { (r: Requirement) in "\(r.name): already installed. Skipping." }
        return """
        #!/bin/bash
        # Calendar Desk: installs what the Calendar window needs. Written by Calendar Desk and opened in a new Terminal window.
        # It installs only this:
        \(list.isEmpty ? "#   (nothing: everything is already there)" : list)
        # Nothing else is installed. Terminal may ask for your password.
        # Safe to run again: steps that are already done are skipped.
        SETUP=\(script)
        MARKER=\(marker)
        STEP=\(step)
        FAILED=\(failed)
        trap 'rm -f "$MARKER"' EXIT
        rm -f "$STEP" "$FAILED"
        touch "$MARKER" \(started)
        export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"

        stop() {
          echo "$1" > "$FAILED"
          echo
          echo "$2"
          echo "Close this window, then press Install in Terminal in Calendar Desk to try again."
          echo
          echo "(For experts: bash \"$SETUP\")"
          exit 1
        }

        echo \(shellQuote(Strings.terminalWelcome))
        echo

        id -Gn | grep -qw admin || stop admin "This needs a Mac administrator account."
        curl -fsI https://github.com >/dev/null || stop network "No internet connection. Connect and try again."

        echo clt > "$STEP"
        if xcode-select -p >/dev/null 2>&1; then
          echo \(shellQuote(skip(.clt)))
        else
          echo \(shellQuote(say(.clt, "Apple Developer Tools (Apple's command line tools). macOS opens its own installer window: click Install (not Get Xcode) and wait.")))
          echo "Not visible? It can hide behind this window: click its icon in the Dock."
          xcode-select --install >/dev/null 2>&1
          # Apple's dialog opens behind Terminal; asking its app to open again brings it to the front (it is already running: no second install)
          sleep 2; open -b com.apple.dt.CommandLineTools.installondemand >/dev/null 2>&1 || true
          waited=0; gone=0
          until xcode-select -p >/dev/null 2>&1; do
            sleep 5; waited=$((waited + 5))
            # closed without installing: no installer process for 15 seconds in a row
            if pgrep -f "Install Command Line Developer Tools" >/dev/null 2>&1 || pgrep -x installondemand >/dev/null 2>&1; then gone=0; else gone=$((gone + 5)); fi
            if [ "$gone" -ge 15 ] && ! xcode-select -p >/dev/null 2>&1; then stop clt-cancelled "Apple's installer was closed before it finished."; fi
            [ "$waited" -ge 1800 ] && stop clt-timeout "Apple's Command Line Tools did not finish installing."
          done
        fi

        echo brew > "$STEP"
        if command -v brew >/dev/null 2>&1; then
          echo \(shellQuote(skip(.brew)))
        else
          echo "Type your Mac password and press Return. Nothing shows while you type; that is normal."
          sudo -v || stop admin "This needs a Mac administrator account and its password."
          echo \(shellQuote(say(.brew, "installing Homebrew with Homebrew's own installer.")))
          NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" || stop brew "Homebrew did not install."
          if ! command -v brew >/dev/null 2>&1; then
            for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)"; done
          fi
          command -v brew >/dev/null 2>&1 || stop brew "Homebrew did not install."
          echo 'Calendar Desk does not need the "Next steps" or the note above. You can ignore them.'
        fi

        echo firefoxpwa > "$STEP"
        if command -v firefoxpwa >/dev/null 2>&1; then
          echo \(shellQuote(skip(.firefoxpwa)))
        else
          echo \(shellQuote(say(.firefoxpwa, "installing Firefox PWA with Homebrew.")))
          brew install firefoxpwa || stop pwa "Firefox PWA did not install."
          echo 'Calendar Desk does not need the "Next steps" or the note above. You can ignore them.'
        fi

        echo runtime > "$STEP"
        if [ -d \(runtime) ]; then
          echo \(shellQuote(skip(.runtime)))
        else
          echo \(shellQuote(say(.runtime, "downloading the Firefox engine from Mozilla.")))
          firefoxpwa runtime install || stop runtime "The Firefox engine did not download."
        fi

        echo
        echo "All set. You can close this Terminal window. Returning to Calendar Desk…"
        open -b \(bundleID)

        """
    }

    /// Writes the script (mode 755) and opens it with the default handler (a new Terminal window). With NEXTCAL_OPEN_LOG
    /// the path is recorded instead (tests). Returns false when the file could not be written.
    @discardableResult
    static func writeAndOpenInstaller() -> Bool {
        Config.ensureDir()
        do {
            try installScript(items: missing()).write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        } catch { logDetail("install script: \(error.localizedDescription)"); return false }
        if let log = openLogFile() { appendOpenLog("terminal-script " + scriptURL.path, to: log) }
        else { NSWorkspace.shared.open(scriptURL) }
        return true
    }
}

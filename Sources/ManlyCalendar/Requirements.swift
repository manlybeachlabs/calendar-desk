import Cocoa

// MARK: - Requirements of the Calendar app
// The Calendar app needs four things on the Mac: Apple's Command Line Tools and Homebrew (to install the next one), the
// `firefoxpwa` program, and the Firefox engine that `firefoxpwa runtime install` downloads. Manly Calendar only LOOKS for them
// (files that exist; nothing is run or installed by the app). To install what is missing it writes a small script,
// ManlyCalendar-install.command, and opens it: macOS then opens a NEW Terminal window that runs it in plain sight. The app
// never sees a password and never installs anything in the background.
//
// The window shows exactly what is missing as a row of tiles, and the script's header lists the same items, both built
// from the same check result, so what the user read is what runs.

enum Requirement: String, CaseIterable {
    case brew, clt, firefoxpwa, runtime

    /// The tile of the Welcome window: a name and a caption of at most four words. No sizes.
    var name: String {
        switch self {
        case .brew: return "Homebrew"
        case .clt: return "Apple Developer Tools"
        case .firefoxpwa: return "Firefox PWA"
        case .runtime: return "Firefox"
        }
    }
    var caption: String {
        switch self {
        case .brew: return "Installs Mac tools"
        case .clt: return "From Apple"
        case .firefoxpwa: return "Calendar as an app"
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
        case .runtime: return NSColor(srgbRed: 0.45, green: 0.32, blue: 0.80, alpha: 1)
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

enum Requirements {
    static let scriptName = "ManlyCalendar-install.command"
    static let bundleID = "com.manlybeachlabs.calendar"

    static var scriptURL: URL { Config.dir.appendingPathComponent(scriptName) }
    /// Exists while the script runs in Terminal (the script removes it when it ends, however it ends).
    static var runningMarker: URL { Config.dir.appendingPathComponent("ManlyCalendar-install.running") }
    /// Created when the script starts and kept after it ends (the window removes it at each click), so even a script that finishes
    /// between two checks of the window is known to have run.
    static var startedMarker: URL { Config.dir.appendingPathComponent("ManlyCalendar-install.started") }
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
            if fake.hasPrefix("missing:") { return fake.dropFirst(8).split(separator: ",").compactMap { Requirement(rawValue: String($0)) } }
        }
        var m: [Requirement] = []
        let brew = homebrewPath() != nil, pwa = firefoxPWAPath() != nil
        if !brew || !pwa, !commandLineToolsInstalled() { m.append(.clt) }   // Homebrew needs them; nothing to ask for when only the engine is missing
        if !brew { m.append(.brew) }
        if !pwa { m.append(.firefoxpwa) }
        if !FileManager.default.fileExists(atPath: runtimeApp.path) { m.append(.runtime) }
        return Requirement.allCases.filter(m.contains)
    }

    static func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// The script. Its header lists the same items as the window; every step first checks whether it is already done
    /// and skips itself then, so it can be run again. Its last line brings Manly Calendar back to the front.
    static func installScript(items: [Requirement]) -> String {
        let runtime = shellQuote(runtimeApp.path)
        let marker = shellQuote(runningMarker.path)
        let script = shellQuote(scriptURL.path)
        let started = shellQuote(startedMarker.path)
        let list = items.map { "#   - " + $0.sentence }.joined(separator: "\n")
        return """
        #!/bin/bash
        # Manly Calendar: installs what the Calendar window needs. Written by Manly Calendar and opened in a new Terminal window.
        # It installs only this:
        \(list.isEmpty ? "#   (nothing: everything is already there)" : list)
        # Nothing else is installed. Terminal may ask for your password.
        # Safe to run again: steps that are already done are skipped.
        MARKER=\(marker)
        trap 'rm -f "$MARKER"' EXIT
        touch "$MARKER" \(started)
        export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"

        stop() {
          echo
          echo "$1"
          echo "To try again: bash \(script)"
          echo "Close this window and press Install in Terminal again."
          exit 1
        }

        echo \(shellQuote(Strings.terminalWelcome))
        echo

        if xcode-select -p >/dev/null 2>&1; then
          echo "Step 1 of 4: Apple's Command Line Tools are already installed. Skipping."
        else
          echo "Step 1 of 4: Apple's Command Line Tools. macOS opens its own installer window: click Install and wait."
          echo "Not visible? It can hide behind this window: click its icon in the Dock."
          xcode-select --install >/dev/null 2>&1
          # Apple's dialog opens behind Terminal; asking its app to open again brings it to the front (it is already running: no second install)
          sleep 2; open -b com.apple.dt.CommandLineTools.installondemand >/dev/null 2>&1 || true
          waited=0
          until xcode-select -p >/dev/null 2>&1; do
            sleep 5; waited=$((waited + 5))
            [ "$waited" -ge 1800 ] && stop "Apple's Command Line Tools did not finish installing."
          done
        fi

        if command -v brew >/dev/null 2>&1; then
          echo "Step 2 of 4: Homebrew is already installed. Skipping."
        else
          echo "Step 2 of 4: installing Homebrew with its official installer (it asks for your Mac password)."
          /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" || stop "Homebrew did not install."
          if ! command -v brew >/dev/null 2>&1; then
            for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)"; done
          fi
          command -v brew >/dev/null 2>&1 || stop "Homebrew did not install."
        fi

        if command -v firefoxpwa >/dev/null 2>&1; then
          echo "Step 3 of 4: Firefox PWA is already installed. Skipping."
        else
          echo "Step 3 of 4: brew install firefoxpwa"
          brew install firefoxpwa || stop "Firefox PWA did not install."
        fi

        if [ -d \(runtime) ]; then
          echo "Step 4 of 4: the Firefox engine is already installed. Skipping."
        else
          echo "Step 4 of 4: firefoxpwa runtime install"
          firefoxpwa runtime install || stop "The Firefox engine did not download."
        fi

        echo
        echo "All set. Returning to Manly Calendar…"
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

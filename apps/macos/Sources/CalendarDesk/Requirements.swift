import Cocoa

// MARK: - Requirements of the Calendar app
// The Calendar app needs the `firefoxpwa` program and the Firefox engine (Mozilla's Firefox). Calendar Desk carries its own
// firefoxpwa (Contents/Helpers, see BundledFirefoxPWA), so on a normal install only the engine is missing: one download from
// Mozilla, no administrator, no Mac password. Apple's Command Line Tools and Homebrew (the 0.2.0 way to get firefoxpwa) are
// asked for only by a build of the app without its own firefoxpwa (a developer build). Calendar Desk only LOOKS for them
// (files that exist; nothing is run or installed by the app). To install what is missing it writes a small script,
// Calendar Desk Setup.command, and runs it inside the Welcome window (a built-in console on a pseudo-terminal, see SetupConsole.swift);
// "Open in Terminal instead" opens the same script in a Terminal window. The app passes a password straight to sudo and keeps nothing.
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
    /// Mozilla's disk image (about 170 MB), the engine (about 530 MB) and the profile, with room to spare.
    static let minimumBytes: Int64 = 2_000_000_000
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
        guard let a = appleInstallerApp() else { return false }
        return a.activate(options: [.activateIgnoringOtherApps])
    }
    /// Apple's "Install Command Line Developer Tools" window, when it is open.
    static func appleInstallerApp() -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first {
            $0.bundleIdentifier == "com.apple.dt.CommandLineTools.installondemand" || $0.localizedName == "Install Command Line Developer Tools"
        }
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
    /// This copy's own id (a test copy built with another id must never reach the installed Calendar Desk); the command-line binary has none.
    static var bundleID: String { Bundle.main.bundleIdentifier ?? "com.manlybeachlabs.calendar" }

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
    /// True when firefoxpwa's Firefox is built for Intel Macs only on a Mac with Apple silicon (its window would show the Rosetta
    /// bar): `missing()` lists it and the install script removes it before its runtime step (that step skips an existing folder),
    /// so it is installed again from Mozilla, whose current release has both parts.
    static var runtimeRunsThroughRosetta: Bool {
        let exe = runtimeApp.appendingPathComponent("Contents/MacOS/firefox").path
        guard FileManager.default.fileExists(atPath: exe), let p = NativeArch.rosettaProblem(appleSilicon: NativeArch.isAppleSilicon, cpuTypes: MachO.cpuTypes(exe)) else { return false }
        logDetail("firefoxpwa's Firefox: \(p); it is installed again")
        return true
    }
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
        // Our own firefoxpwa (or a Homebrew one from 0.2.0) is there: nothing but the engine can be missing. Without any firefoxpwa
        // (a developer build), the 0.2.0 way: Homebrew installs it, and Homebrew needs Apple's tools.
        let pwa = firefoxPWAPath() != nil
        let brew = pwa || homebrewPath() != nil
        if !pwa, !commandLineToolsInstalled() { m.append(.clt) }
        if !brew { m.append(.brew) }
        if !pwa { m.append(.firefoxpwa) }
        if !FileManager.default.fileExists(atPath: runtimeApp.path) || runtimeRunsThroughRosetta { m.append(.runtime) }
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

    /// An isolated copy (NEXTCAL_HOME points at a scratch folder: tests, evidence pictures): its downloads stay in that folder and
    /// it never opens the setup script in Terminal (Terminal's shell has the real home folder and caches).
    static var isolated: Bool { ProcessInfo.processInfo.environment["NEXTCAL_HOME"] != nil }

    /// Downloads of the setup (the Firefox engine, Homebrew's installer package): the user's Caches folder; an isolated copy's own folder.
    static var cacheDir: URL {
        isolated ? Config.dir.appendingPathComponent("Caches", isDirectory: true)
                 : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/CalendarDesk")
    }

    /// How Install goes. Pure. With NEXTCAL_FAKE_SETUP_FAIL set it fails at its start with that step's made-up failure and runs
    /// nothing; an isolated copy never uses Terminal.
    enum InstallRoute: Equatable { case fakeFailure(SetupStep), window, terminal, refusedTerminal }
    static func installRoute(fake: SetupStep?, isolated: Bool, terminal: Bool) -> InstallRoute {
        if let f = fake { return .fakeFailure(f) }
        if terminal { return isolated ? .refusedTerminal : .terminal }
        return .window
    }

    static func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// The script. Its header lists the same items as the window; every step first checks whether it is already done
    /// and skips itself then, so it can be run again. It runs inside the Welcome window (on a pseudo-terminal, machine lines on
    /// descriptor 3) or, as the fallback, in Terminal (descriptor 3 closed: the machine lines are skipped). Its last line brings Calendar Desk back to the front.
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
        let done = { (r: Requirement) in "\(r.name): installed." }
        let q = shellQuote
        // Apple's tools, Homebrew and a Homebrew firefoxpwa: only a build without its own firefoxpwa ever lists them
        let needsTools = items.contains(.clt) || items.contains(.brew) || items.contains(.firefoxpwa)
        // the firefoxpwa to fall back on for the engine: ours (with the two variables it needs, also in Terminal), else the one on PATH
        let ours = firefoxPWAPath().flatMap { BundledFirefoxPWA.environment(bin: $0).isEmpty ? nil : $0 }   // ours only when it is the one in use
        let pwaCall = ours.map { b in "env " + BundledFirefoxPWA.environment(bin: b).sorted { $0.key < $1.key }.map { "\($0.key)=\(q($0.value)) " }.joined() + q(b) } ?? "firefoxpwa"
        return #"""
        #!/bin/bash
        # Calendar Desk: installs what the Calendar window needs. Written by Calendar Desk; it runs in the Welcome window (or in Terminal).
        # It installs only this:
        \#(list.isEmpty ? "#   (nothing: everything is already there)" : list)
        # Nothing else is installed. The Firefox engine is Mozilla's own Firefox, downloaded from Mozilla and checked against Mozilla's
        # signature before use (only if that file cannot be used twice, firefoxpwa downloads Firefox itself, without that check); it
        # goes into your user folder, so no password is needed for it. Apple's tools and Homebrew (only when listed
        # above): in the Welcome window macOS asks for your password in its own window (Calendar Desk never sees it); in Terminal, sudo asks.
        # Safe to run again: steps that are already done are skipped.
        # The Apple tools step follows the softwareupdate route of Homebrew's install.sh (BSD 2-Clause, Copyright Homebrew contributors;
        # the notice is in THIRD-PARTY-NOTICES.md).
        SETUP=\#(script)
        MARKER=\#(marker)
        STEP=\#(step)
        FAILED=\#(failed)
        trap 'exit 130' INT TERM HUP
        trap cleanup EXIT
        rm -f "$STEP" "$FAILED"
        touch "$MARKER" \#(started)
        export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
        export HOMEBREW_DOWNLOAD_CONCURRENCY=auto HOMEBREW_CURL_RETRIES=5 HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_ASK=1 HOMEBREW_NO_COLOR=1

        CACHE=\#(shellQuote(cacheDir.path))
        DMG="$CACHE/firefox.dmg"
        PART="$DMG.part"
        PARTURL="$PART.url"
        SIZEFILE="$PART.size"
        MOZ_URL='https://download.mozilla.org/?product=firefox-latest-ssl&os=osx'
        MOZ_TEAM=43AQ936H96
        MOZ_REQ=\#(q(Engine.requirement))
        RUNTIME_APP=\#(runtime)
        RUNTIME_DIR=$(dirname "$RUNTIME_APP")
        ENGINE_APP=\#(q(Config.engineApp.path))
        APP_BIN=\#(q(Bundle.main.executablePath ?? "CalendarDesk"))
        NEED_TOOLS=\#(needsTools ? "1" : "0")   # 1 only when Apple's tools, Homebrew or firefoxpwa are listed above
        DL_PID=""; MON_PID=""; KEEP_PID=""; ENGINE_MNT=""; CLT_PLACEHOLDER=""
        BREW_PKG=\#(q(AdminSteps.packageURL.path))
        BREW_PKG_URL='https://github.com/Homebrew/brew/releases/latest/download/Homebrew.pkg'
        ADMIN_LOG=\#(q(AdminSteps.logURL.path))
        ADMIN_RESULT=\#(q(AdminSteps.resultURL.path))
        PKG_ROUTE=0   # Homebrew's package (Apple silicon only) through macOS's password window, in the Welcome window
        if { true >&3; } 2>/dev/null && [ "$(uname -m)" = arm64 ]; then PKG_ROUTE=1; fi

        # Descriptor 3 carries the machine lines to the Welcome window. In Terminal it is closed: they are skipped.
        if { true >&3; } 2>/dev/null; then FD3=1; else FD3=0; fi
        emit() { if [ "$FD3" = 1 ]; then { printf '@@%s\n' "$*" >&3; } 2>/dev/null; fi; return 0; }

        cleanup() {
          local rc=$?
          for p in $DL_PID $MON_PID $KEEP_PID ${PKG_PID:-}; do
            [ -n "$p" ] || continue
            pkill -P "$p" 2>/dev/null
            kill "$p" 2>/dev/null
          done
          # stopped half way: the Firefox disk image still attached, Apple's placeholder file still there
          [ -n "${ENGINE_MNT:-}" ] && { hdiutil detach -force "$ENGINE_MNT" -quiet >/dev/null 2>&1; rmdir "$ENGINE_MNT" 2>/dev/null; }
          # Calendar Desk's own engine install, stopped half way (only after a failed or stopped run): its disk image and its half copy
          [ "$rc" != 0 ] && hdiutil info 2>/dev/null | awk -F'\t' '/calendar-desk-engine-/ {print $NF}' | while IFS= read -r m; do hdiutil detach -force "$m" -quiet >/dev/null 2>&1; rmdir "$m" 2>/dev/null; done
          [ "$rc" != 0 ] && rm -rf "$(dirname "$ENGINE_APP")/Firefox.app.part" 2>/dev/null
          [ -n "${CLT_PLACEHOLDER:-}" ] && sudo -n /bin/rm -f "$CLT_PLACEHOLDER" 2>/dev/null
          rm -f "$MARKER"
        }

        free_kb() { df -k "$HOME" 2>/dev/null | awk 'NR==2 {print $4}'; }
        stop() {
          # a network step that failed for want of a network (or of room on the disk) says so, whatever it was
          case "$1" in brew|pwa)
            curl -fsI https://github.com --connect-timeout 10 >/dev/null 2>&1 || set -- network "No internet connection. Connect and try again." ;;
          runtime)
            if [ "$(free_kb)" -lt 1000000 ] 2>/dev/null; then set -- disk "Your Mac is out of space. Free some space and try again."
            elif ! curl -fsI "$MOZ_URL" --connect-timeout 10 >/dev/null 2>&1; then
              if curl -fsI https://captive.apple.com --connect-timeout 10 >/dev/null 2>&1; then set -- mozilla "Mozilla's download site did not answer. Try again later."
              else set -- network "No internet connection. Connect and try again."; fi
            fi ;;
          esac
          echo "$1" > "$FAILED"
          emit "fail $1"
          echo
          echo "$2"
          echo "In Calendar Desk, press Install to try again."
          echo
          echo "(For experts: bash \"$SETUP\")"
          exit 1
        }
        # pause_for N: the waits between tries, 5 s, then 15 s
        pause_for() { case "$1" in 1) sleep 5 ;; *) sleep 15 ;; esac; }

        # ---- the Firefox engine download: in the background, resumed after a drop, retried ----
        engine_percent() {
          local size have
          size=$(cat "$SIZEFILE" 2>/dev/null); have=0
          [ -f "$DMG" ] && { echo 100; return; }
          [ -f "$PART" ] && have=$(stat -f %z "$PART" 2>/dev/null || echo 0)
          if [ -n "$size" ] && [ "$size" -gt 0 ] 2>/dev/null; then
            local p=$((have * 100 / size)); [ "$p" -gt 99 ] && p=99; echo "$p"
          else echo 0; fi
        }
        engine_download() {   # exit 0: the whole file is at $DMG
          mkdir -p "$CACHE" || return 1
          [ -f "$DMG" ] && return 0
          local url="" size="" have after code fails=0 n=0 delays="2 4 8 15 30" d
          # resolve the address once (so every resume asks for the same file); a different file than last time starts over
          while [ -z "$url" ] && [ "$n" -lt 6 ]; do
            url=$(curl -sIL -o /dev/null -w '%{url_effective}' --connect-timeout 15 --max-time 60 "$MOZ_URL" 2>/dev/null)
            case "$url" in https://*) ;; *) url=""; n=$((n + 1)); set -- $delays; shift $(( n > 4 ? 4 : n - 1 )); sleep "${1:-2}" ;; esac
          done
          [ -n "$url" ] || return 1
          if [ "$(cat "$PARTURL" 2>/dev/null)" != "$url" ]; then rm -f "$PART" "$SIZEFILE"; printf '%s' "$url" > "$PARTURL"; fi
          n=0
          while [ -z "$size" ] && [ "$n" -lt 6 ]; do
            size=$(curl -sIL --connect-timeout 15 --max-time 60 "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:" {v=$2} END {print v}')
            case "$size" in ''|*[!0-9]*) size=""; n=$((n + 1)); sleep 2 ;; esac
          done
          [ -n "$size" ] || return 1
          printf '%s' "$size" > "$SIZEFILE"
          while :; do
            have=0; [ -f "$PART" ] && have=$(stat -f %z "$PART")
            [ "$have" -gt "$size" ] && { rm -f "$PART"; have=0; }
            if [ "$have" -eq "$size" ]; then mv -f "$PART" "$DMG"; rm -f "$PARTURL" "$SIZEFILE"; return 0; fi
            curl -fsSL -C - --connect-timeout 15 --speed-limit 2048 --speed-time 30 -o "$PART" "$url" 2>/dev/null
            code=$?
            after=0; [ -f "$PART" ] && after=$(stat -f %z "$PART")
            if [ "$code" -eq 33 ] || [ "$after" -gt "$size" ]; then rm -f "$PART"; after=0; fi   # the server refused the range: start over
            if [ "$after" -eq "$size" ]; then mv -f "$PART" "$DMG"; rm -f "$PARTURL" "$SIZEFILE"; return 0; fi
            if [ "$after" -gt "$have" ]; then fails=0; else fails=$((fails + 1)); fi
            [ "$fails" -ge 6 ] && return 1
            set -- $delays; shift $(( fails > 4 ? 4 : fails )); sleep "$1"
          done
        }
        engine_monitor() {   # reports the percent of the download once a second
          local last=-1 p
          while :; do
            p=$(engine_percent)
            [ "$p" != "$last" ] && { emit "percent runtime $p"; last=$p; }
            [ "$p" = 100 ] && return 0
            sleep 1
          done
        }
        start_engine_download() {
          engine_download & DL_PID=$!
          engine_monitor & MON_PID=$!
        }
        wait_engine_download() {   # in Terminal: a one-line text bar while the download goes on
          local shown=0
          while kill -0 "$DL_PID" 2>/dev/null; do
            if [ "$FD3" = 0 ]; then printf '\r  Downloading the Firefox engine… %s %%   ' "$(engine_percent)"; shown=1; fi
            sleep 1
          done
          [ "$shown" = 1 ] && printf '\n'
          wait "$DL_PID"; local rc=$?
          DL_PID=""
          [ -n "$MON_PID" ] && { kill "$MON_PID" 2>/dev/null; MON_PID=""; }
          return $rc
        }
        # Calendar Desk installs Mozilla's Firefox from the downloaded file (checked against Mozilla's signature) as its own engine, then
        # firefoxpwa's engine is made as a clone of it: on the Mac's usual disk format (APFS) a clone shares the space of the first copy,
        # so Firefox is on the disk once. 0 = done, 1 = not done (the caller falls back to the copy below).
        engine_then_clone() {
          "$APP_BIN" --install-engine --from "$DMG" >/dev/null 2>&1 || return 1
          [ -d "$ENGINE_APP" ] || return 1
          mkdir -p "$RUNTIME_DIR" && find "$RUNTIME_DIR" -mindepth 1 -maxdepth 1 -exec rm -rf {} + || return 1
          if ! cp -cR "$ENGINE_APP" "$RUNTIME_DIR/Firefox.app.part" 2>/dev/null; then
            rm -rf "$RUNTIME_DIR/Firefox.app.part"
            ditto "$ENGINE_APP" "$RUNTIME_DIR/Firefox.app.part" || { rm -rf "$RUNTIME_DIR/Firefox.app.part"; return 1; }
          fi
          mv "$RUNTIME_DIR/Firefox.app.part" "$RUNTIME_APP" && [ -d "$RUNTIME_APP" ]
        }
        # The fallback: installs firefoxpwa's engine from the downloaded file the way `firefoxpwa runtime install` does: attach read-only,
        # empty the runtime folder, copy Firefox.app, detach. 0 = done, 2 = the file is broken or not Mozilla's, 1 = anything else.
        install_engine_from_file() {
          local mnt rc=1
          mnt=$(mktemp -d "${TMPDIR:-/tmp}/calendar-desk-firefox.XXXXXX") || return 1
          if hdiutil attach -readonly -nobrowse -noverify -noautoopen -mountpoint "$mnt" "$DMG" >/dev/null 2>&1; then
            ENGINE_MNT=$mnt
            if [ -d "$mnt/Firefox.app" ] && codesign --verify --deep --strict -R="$MOZ_REQ" "$mnt/Firefox.app" >/dev/null 2>&1 \
               && codesign -dv "$mnt/Firefox.app" 2>&1 | grep -q "^TeamIdentifier=$MOZ_TEAM\$"; then
              if mkdir -p "$RUNTIME_DIR" && find "$RUNTIME_DIR" -mindepth 1 -maxdepth 1 -exec rm -rf {} + \
                 && ditto "$mnt/Firefox.app" "$RUNTIME_DIR/Firefox.app.part" && mv "$RUNTIME_DIR/Firefox.app.part" "$RUNTIME_APP" && [ -d "$RUNTIME_APP" ]; then rc=0
              else rm -rf "$RUNTIME_DIR/Firefox.app.part"; fi
            else rc=2; fi
            hdiutil detach "$mnt" -quiet >/dev/null 2>&1 || hdiutil detach -force "$mnt" -quiet >/dev/null 2>&1
            ENGINE_MNT=""
          else rc=2; fi
          rmdir "$mnt" 2>/dev/null
          return $rc
        }
        engine_from_download() {
          # the background download may have given up (offline for minutes while Apple's tools installed): one more resumable go
          wait_engine_download || { start_engine_download; wait_engine_download || return 1; }
          local rc=0
          engine_then_clone || { install_engine_from_file; rc=$?; }
          if [ "$rc" = 2 ]; then   # a broken file: delete it and download once more
            rm -f "$DMG"
            start_engine_download
            wait_engine_download || return 1
            rc=0; engine_then_clone || { install_engine_from_file; rc=$?; }
          fi
          [ "$rc" = 0 ] && rm -f "$DMG" "$PARTURL" "$SIZEFILE"
          return $rc
        }
        # Homebrew's signed installer package, for the administrator steps of the Welcome window: resumed after a drop, retried
        brew_pkg_download() {
          [ -f "$BREW_PKG" ] && return 0
          mkdir -p "$CACHE" || return 1
          local url="" size="" have after fails=0 n=0
          while [ -z "$url" ] && [ "$n" -lt 6 ]; do
            url=$(curl -sIL -o /dev/null -w '%{url_effective}' --connect-timeout 15 --max-time 60 "$BREW_PKG_URL" 2>/dev/null)
            case "$url" in https://*) ;; *) url=""; n=$((n + 1)); sleep 3 ;; esac
          done
          [ -n "$url" ] || return 1
          size=$(curl -sIL --connect-timeout 15 --max-time 60 "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:" {v=$2} END {print v}')
          case "$size" in ''|*[!0-9]*) return 1 ;; esac
          printf '%s' "$size" > "$BREW_PKG.size"
          while :; do
            have=0; [ -f "$BREW_PKG.part" ] && have=$(stat -f %z "$BREW_PKG.part")
            [ "$have" -gt "$size" ] && { rm -f "$BREW_PKG.part"; have=0; }
            [ "$have" -eq "$size" ] && { mv -f "$BREW_PKG.part" "$BREW_PKG"; rm -f "$BREW_PKG.size"; return 0; }
            curl -fsSL -C - --connect-timeout 15 --speed-limit 2048 --speed-time 30 -o "$BREW_PKG.part" "$url" 2>/dev/null
            after=0; [ -f "$BREW_PKG.part" ] && after=$(stat -f %z "$BREW_PKG.part")
            if [ "$after" -gt "$have" ]; then fails=0; else fails=$((fails + 1)); fi
            [ "$fails" -ge 6 ] && return 1
            sleep $(( fails > 3 ? 15 : 3 ))
          done
        }
        # Asks the window for macOS's own password window; shows what the administrator steps print, waits for their result.
        admin_steps() {
          rm -f "$ADMIN_RESULT" "$ADMIN_LOG"; : > "$ADMIN_LOG"
          echo "macOS asks for your Mac password in its own window. Calendar Desk never sees it."
          emit "admin"
          local shown=0 total line
          while :; do
            total=$(wc -l < "$ADMIN_LOG" 2>/dev/null | tr -d ' '); total=${total:-0}
            if [ "$total" -gt "$shown" ]; then
              sed -n "$((shown + 1)),${total}p" "$ADMIN_LOG" | while IFS= read -r line; do
                case "$line" in @@*) emit "${line#@@}" ;; *) printf '%s\n' "$line" ;; esac
              done
              shown=$total
            fi
            [ -f "$ADMIN_RESULT" ] && break
            # Homebrew's package still downloading: its percent goes to the Homebrew line of the window
            if [ -f "$BREW_PKG.part" ] && [ -s "$BREW_PKG.size" ]; then
              emit "percent brew $(( $(stat -f %z "$BREW_PKG.part" 2>/dev/null || echo 0) * 99 / $(cat "$BREW_PKG.size") ))"
            fi
            sleep 1
          done
          case "$(cat "$ADMIN_RESULT")" in
            cancelled) stop admin-cancelled "You did not allow it in the macOS window." ;;
            failed) stop admin "macOS did not run the administrator steps." ;;
          esac
          return 0
        }
        engine_with_firefoxpwa() {   # the old way, up to 3 tries
          local n=1
          while [ "$n" -le 3 ]; do
            \#(pwaCall) runtime install && [ -d "$RUNTIME_APP" ] && return 0
            [ "$n" -lt 3 ] && pause_for "$n"
            n=$((n + 1))
          done
          return 1
        }

        echo \#(q(Strings.onlyEngine(items) ? Strings.terminalWelcomeEngineOnly : Strings.terminalWelcome))
        echo

        if [ "$NEED_TOOLS" = 1 ]; then
          id -Gn | grep -qw admin || stop admin "This needs a Mac administrator account."
          curl -fsI https://github.com --connect-timeout 15 >/dev/null || stop network "No internet connection. Connect and try again."
        elif [ ! -d "$RUNTIME_APP" ]; then
          [ "$(free_kb)" -lt 1000000 ] 2>/dev/null && stop disk "Your Mac is out of space. Free some space and try again."
          # Mozilla is asked only when the file is not downloaded yet (a retry after a failed copy works offline)
          [ -f "$DMG" ] || curl -fsI "$MOZ_URL" --connect-timeout 15 >/dev/null 2>&1 || stop runtime "The Firefox engine did not download."
        fi

        # what was there before this run (the administrator steps may install Apple's tools and Homebrew before their own steps)
        CLT_AT_START=0; xcode-select -p >/dev/null 2>&1 && CLT_AT_START=1
        BREW_AT_START=0; command -v brew >/dev/null 2>&1 && BREW_AT_START=1

        # The Firefox engine downloads in the background while the other steps run.
        [ -d "$RUNTIME_APP" ] || start_engine_download

        # Apple's tools, Homebrew and firefoxpwa: only for a build of Calendar Desk without its own firefoxpwa (NEED_TOOLS=1)
        if [ "$NEED_TOOLS" = 1 ]; then
        # Apple's tools and Homebrew need an administrator. In the Welcome window: macOS's own password window, once (the app asks
        # for it); Homebrew's installer package is downloaded first. In Terminal: the password, once, for sudo, kept alive.
        if ! xcode-select -p >/dev/null 2>&1 || ! command -v brew >/dev/null 2>&1; then
          if [ "$FD3" = 1 ]; then
            if [ "$PKG_ROUTE" = 1 ] && ! command -v brew >/dev/null 2>&1; then
              # Homebrew's package downloads while Apple's tools install; the administrator steps wait for it
              rm -f "$BREW_PKG.failed"; ( brew_pkg_download || : > "$BREW_PKG.failed" ) & PKG_PID=$!
            fi
            admin_steps
          fi
          # Terminal, or an Intel Mac (Homebrew's package is for Apple silicon): Homebrew's install.sh needs sudo
          if [ "$FD3" = 0 ] || { [ "$PKG_ROUTE" = 0 ] && ! command -v brew >/dev/null 2>&1; }; then
            echo "Type your Mac password and press Return. Nothing shows while you type; that is normal."
            sudo -v || stop admin "This needs a Mac administrator account and its password."
            ( while :; do sleep 50; sudo -n -v 2>/dev/null || exit 0; done ) & KEEP_PID=$!
          fi
        fi

        emit "step clt"; echo clt > "$STEP"
        if xcode-select -p >/dev/null 2>&1; then
          if [ "$CLT_AT_START" = 1 ]; then
            echo \#(q(skip(.clt)))
          else
            echo \#(q(done(.clt)))
          fi
        else
          echo \#(q(say(.clt, "Apple Developer Tools (Apple's command line tools).")))
          # Homebrew's own route (softwareupdate), without Apple's window (in the Welcome window the administrator steps did it)
          if [ "$FD3" = 0 ]; then
            CLT_PLACEHOLDER=/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
            sudo -n /usr/bin/touch "$CLT_PLACEHOLDER" 2>/dev/null
            CLT_LABEL=$(/usr/sbin/softwareupdate -l 2>&1 | grep -B 1 -E 'Command Line Tools' | awk -F'*' '/^ *\*/ {print $2}' | sed -e 's/^ *Label: //' -e 's/^ *//' | sort -V | tail -n1)
            if [ -n "$CLT_LABEL" ]; then
              echo "Installing $CLT_LABEL"
              sudo -n /usr/sbin/softwareupdate -i --verbose "$CLT_LABEL"
              sudo -n /usr/bin/xcode-select --switch /Library/Developer/CommandLineTools 2>/dev/null
            fi
            sudo -n /bin/rm -f "$CLT_PLACEHOLDER" 2>/dev/null; CLT_PLACEHOLDER=""
          fi
          if ! xcode-select -p >/dev/null 2>&1; then
            echo clt-window > "$STEP"   # the window and the Terminal fallback say "Apple's installer" only now
            echo "macOS opens its own installer window: click Install (not Get Xcode) and wait."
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
        fi
        emit "done clt"

        emit "step brew"; echo brew > "$STEP"
        if command -v brew >/dev/null 2>&1; then
          if [ "$BREW_AT_START" = 1 ]; then
            echo \#(q(skip(.brew)))
          else
            echo \#(q(done(.brew)))
          fi
        else
          echo \#(q(say(.brew, "installing Homebrew with Homebrew's own installer.")))
          if [ "$PKG_ROUTE" = 1 ]; then
            # Apple's tools came from Apple's window after the administrator steps: Homebrew's package needs one more OK
            [ -n "${PKG_PID:-}" ] && { wait "$PKG_PID"; PKG_PID=""; }
            [ -f "$BREW_PKG" ] || brew_pkg_download || stop brew "Homebrew's installer did not download."
            admin_steps
            for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)"; done
            command -v brew >/dev/null 2>&1 || stop brew "Homebrew did not install."
          fi
        fi
        if ! command -v brew >/dev/null 2>&1; then
          BREW_INSTALLER=$(mktemp "${TMPDIR:-/tmp}/calendar-desk-brew.XXXXXX") || stop brew "Homebrew did not install."
          curl -fsSL --retry 5 --retry-all-errors --connect-timeout 15 -o "$BREW_INSTALLER" https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh \
            || { rm -f "$BREW_INSTALLER"; stop brew "Homebrew did not install."; }
          NONINTERACTIVE=1 /bin/bash "$BREW_INSTALLER" || { rm -f "$BREW_INSTALLER"; stop brew "Homebrew did not install."; }
          rm -f "$BREW_INSTALLER"
          if ! command -v brew >/dev/null 2>&1; then
            for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)"; done
          fi
          command -v brew >/dev/null 2>&1 || stop brew "Homebrew did not install."
          export HOMEBREW_NO_AUTO_UPDATE=1   # Homebrew was just installed: it is up to date
          echo 'Calendar Desk does not need the "Next steps" or the note above. You can ignore them.'
        fi
        rm -f "$BREW_PKG" "$BREW_PKG.part" "$BREW_PKG.size" "$BREW_PKG.failed"
        emit "done brew"

        emit "step firefoxpwa"; echo firefoxpwa > "$STEP"
        if command -v firefoxpwa >/dev/null 2>&1; then
          echo \#(q(skip(.firefoxpwa)))
        else
          echo \#(q(say(.firefoxpwa, "installing Firefox PWA with Homebrew.")))
          n=1
          until brew install firefoxpwa; do
            [ "$n" -ge 3 ] && stop pwa "Firefox PWA did not install."
            pause_for "$n"; n=$((n + 1))
          done
          echo 'Calendar Desk does not need the "Next steps" or the note above. You can ignore them.'
        fi
        emit "done firefoxpwa"
        fi   # NEED_TOOLS

        emit "step runtime"; echo runtime > "$STEP"
        \#(runtimeRunsThroughRosetta ? "rm -rf \"$RUNTIME_APP\"; " : "")if [ -d "$RUNTIME_APP" ]; then
          echo \#(q(skip(.runtime)))
        else
          echo \#(q(say(.runtime, "downloading the Firefox engine from Mozilla.")))
          [ -n "$DL_PID" ] || start_engine_download
          # the last way out, when Mozilla's file could not be used twice: firefoxpwa's own download (from the same Mozilla link;
          # it is not checked against Mozilla's signature, and Calendar Desk's passkey engine is not made from it)
          engine_from_download || engine_with_firefoxpwa || stop runtime "The Firefox engine did not download."
        fi
        [ -d "$RUNTIME_APP" ] || stop runtime "The Firefox engine did not download."
        emit "percent runtime 100"
        emit "done runtime"

        echo
        echo "All set. Returning to Calendar Desk…"
        open -b \#(bundleID)

        """#
    }

    /// Writes the script (mode 755) into the settings folder. False when the file could not be written.
    @discardableResult
    static func writeInstaller() -> Bool {
        Config.ensureDir()
        do {
            try installScript(items: missing()).write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
            return true
        } catch { logDetail("install script: \(error.localizedDescription)"); return false }
    }

    /// The script the window runs in its own pane: NEXTCAL_FAKE_SETUP=<path> (tests and pictures) replaces it with another one.
    static func scriptToRun() -> String { Config.envPath("NEXTCAL_FAKE_SETUP")?.path ?? scriptURL.path }

    /// The fallback: writes the script and opens it with the default handler (a new Terminal window). With NEXTCAL_OPEN_LOG
    /// the path is recorded instead (tests). Returns false when the file could not be written.
    @discardableResult
    static func writeAndOpenInstaller() -> Bool {
        guard writeInstaller() else { return false }
        if let log = openLogFile() { appendOpenLog("terminal-script " + scriptURL.path, to: log) }
        else { NSWorkspace.shared.open(scriptURL) }
        return true
    }
}

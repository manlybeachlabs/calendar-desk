import Foundation
import Darwin
import AppKit

// MARK: - The setup inside the Welcome window
// Calendar Desk runs its own setup script in a pseudo-terminal and shows the output in a read-only pane. Three pure parts (text
// handling, the machine lines, the progress weights) and one small runner (openpty + posix_spawn, no third-party code).
// The password never passes through this file except as one line written to the pty for sudo; nothing is stored or logged.

// MARK: Text of the pane (pure)

/// What a terminal would show, kept as text: `\r` returns to the start of the line (curl and Homebrew progress rewrite it), `\n` ends the
/// line, escape sequences are removed, backspace steps back, and only the last 2000 lines are kept. Bytes may arrive split anywhere
/// (a UTF-8 character or an escape sequence cut between two reads).
struct ConsoleBuffer {
    static let maxLines = 2000
    private(set) var lines: [String] = []
    private var current: [Character] = []
    private var column = 0
    private var pending: [UInt8] = []
    private enum Esc { case none, escape, skipOne, csi, osc, oscEscape }
    private var esc = Esc.none
    private var csiParams = ""
    /// Grows with every change, so a view knows when to redraw.
    private(set) var revision = 0

    /// The whole text: finished lines, then the line being written.
    var text: String { (lines + [String(current)]).joined(separator: "\n") }

    mutating func feed(_ data: Data) {
        pending.append(contentsOf: data)
        // keep an incomplete UTF-8 sequence at the end for the next read
        var cut = pending.count
        var back = 0
        while back < 4, cut - 1 - back >= 0 {
            let b = pending[cut - 1 - back]
            if b & 0xC0 == 0x80 { back += 1; continue }                       // continuation byte: look further back
            let need = b >= 0xF0 ? 4 : (b >= 0xE0 ? 3 : (b >= 0xC0 ? 2 : 1))
            if need > back + 1 { cut = cut - 1 - back }                       // the lead byte lacks its tail
            break
        }
        let ready = Array(pending[0..<cut]); pending = Array(pending[cut...])
        for scalar in String(decoding: ready, as: UTF8.self).unicodeScalars { put(scalar) }
        revision += 1
    }
    mutating func feed(_ s: String) { feed(Data(s.utf8)) }

    private mutating func put(_ u: Unicode.Scalar) {
        switch esc {
        case .escape:
            if u == "[" { esc = .csi; csiParams = "" } else if u == "]" { esc = .osc }
            else if "()*+#".unicodeScalars.contains(u) { esc = .skipOne } else { esc = .none }
            return
        case .skipOne: esc = .none; return
        case .csi:
            if u.value >= 0x40 && u.value <= 0x7E { endCSI(final: u); esc = .none } else { csiParams.unicodeScalars.append(u) }
            return
        case .osc:
            if u.value == 7 { esc = .none } else if u.value == 0x1B { esc = .oscEscape }
            return
        case .oscEscape: esc = .none; return
        case .none: break
        }
        switch u {
        case "\u{1B}": esc = .escape
        case "\n": endLine()
        case "\r": column = 0
        case "\u{08}": column = max(0, column - 1)
        case "\t": let n = 8 - column % 8; for _ in 0..<n { write(" ") }
        default:
            if u.value < 0x20 || u.value == 0x7F { return }                  // other control characters: nothing to show
            write(Character(u))
        }
    }
    private mutating func write(_ c: Character) {
        if column < current.count { current[column] = c } else { current.append(c) }
        column += 1
    }
    private mutating func endLine() {
        lines.append(String(current)); current = []; column = 0
        if lines.count > Self.maxLines { lines.removeFirst(lines.count - Self.maxLines) }
    }
    private mutating func endCSI(final: Unicode.Scalar) {
        let n = Int(csiParams.filter { $0.isNumber }) ?? 0
        switch final {
        case "K":                                                           // erase in line: to the end (0), all (2)
            if n == 2 { current = []; column = 0 } else if column < current.count { current.removeSubrange(column...) }
        case "D": column = max(0, column - max(1, n))
        case "G": column = max(0, n - 1)
        default: break
        }
    }
}

// MARK: Machine lines (pure)

/// What the script says to the window on file descriptor 3.
enum SetupEvent: Equatable {
    case step(Requirement), percent(Requirement, Int), done(Requirement), fail(String)
    /// The script needs an administrator's OK (Apple's tools, Homebrew): the app asks macOS with its own password window.
    case admin
}

/// Pure. `@@step <item>`, `@@percent <item> <0-100>`, `@@done <item>`, `@@fail <reason>`; anything else is nil.
func parseMachineLine(_ line: String) -> SetupEvent? {
    guard line.hasPrefix("@@") else { return nil }
    let w = line.dropFirst(2).split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\r" }).map(String.init)
    guard let kind = w.first else { return nil }
    switch (kind, w.count) {
    case ("step", 2): return Requirement(rawValue: w[1]).map { .step($0) }
    case ("done", 2): return Requirement(rawValue: w[1]).map { .done($0) }
    case ("percent", 3):
        guard let r = Requirement(rawValue: w[1]), let n = Int(w[2]), n >= 0 else { return nil }
        return .percent(r, min(n, 100))
    case ("fail", 2): return w[1].allSatisfy({ $0.isLetter || $0 == "-" }) ? .fail(w[1]) : nil
    case ("admin", 1): return .admin
    default: return nil
    }
}

/// Pure. Cuts a byte stream into lines (a line may arrive in pieces).
struct LineSplitter {
    private var buffer = Data()
    mutating func feed(_ data: Data) -> [String] {
        buffer.append(data)
        var out: [String] = []
        while let i = buffer.firstIndex(of: 10) {
            out.append(String(decoding: buffer[buffer.startIndex..<i], as: UTF8.self))
            buffer = Data(buffer[buffer.index(after: i)...])
        }
        return out
    }
}

// MARK: Progress (pure)

/// The state the window shows, built only from the script's machine lines.
struct SetupState: Equatable {
    var items: [Requirement]
    var done: Set<Requirement> = []
    var current: Requirement?
    var percents: [Requirement: Int] = [:]
    var failure: String?
    /// True from `@@admin` until the next step: macOS's password window is (about to be) on screen.
    var waitingForAdmin = false

    static let weights: [Requirement: Int] = [.clt: 35, .brew: 25, .firefoxpwa: 15, .runtime: 25]

    mutating func apply(_ e: SetupEvent) {
        switch e {
        case .step(let r): if items.contains(r) { current = r }; waitingForAdmin = false
        case .percent(let r, let n): percents[r] = n
        case .done(let r): done.insert(r); percents[r] = 100; waitingForAdmin = false
        case .fail(let reason): failure = reason; waitingForAdmin = false
        case .admin: waitingForAdmin = true
        }
    }

    /// 0 to 100 for the whole setup: the weights of the items that are missing, scaled to 100. Inside the current item the bar follows its own
    /// percent when the script reported one; otherwise it stays where the item started.
    var overallPercent: Int {
        let total = items.reduce(0) { $0 + (Self.weights[$1] ?? 0) }
        guard total > 0 else { return 0 }
        var sum = 0.0
        for r in items {
            let w = Double(Self.weights[r] ?? 0)
            if done.contains(r) { sum += w } else if r == current, let p = percents[r] { sum += w * Double(p) / 100 }
        }
        return Int((sum / Double(total) * 100).rounded(.down))
    }

    enum ItemState: String { case waiting, working, done, failed }
    func state(of r: Requirement) -> ItemState {
        if done.contains(r) { return .done }
        if r == current { return failure != nil ? .failed : .working }
        return .waiting
    }
}

extension Strings {
    /// The one plain status line under the bar. `appleWindow`: Apple's own installer window is open. No file sizes, only a percent.
    static func installStatus(item: Requirement?, percent: Int?, appleWindow: Bool) -> String {
        guard let item = item else { return "Getting started…" }
        switch item {
        case .clt: return appleWindow ? appleOwnWindowLine : "Installing Apple's developer tools…"
        case .brew:
            if let p = percent, p < 100 { return "Downloading Homebrew… \(p) %" }
            return "Installing Homebrew…"
        case .firefoxpwa: return "Installing Firefox PWA…"
        case .runtime:
            if let p = percent, p >= 100 { return "Installing the Firefox engine…" }
            return "Downloading the Firefox engine…" + (percent.map { " \($0) %" } ?? "")
        }
    }
}

// MARK: The runner (pseudo-terminal)

/// The setup pane: shows the terminal's text and, like Terminal, sends what is typed into it to the terminal.
final class TerminalPaneView: NSTextView {
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with e: NSEvent) {
        let runner = SetupRunner.shared
        guard runner.running else { return super.keyDown(with: e) }
        switch e.keyCode {
        case 36, 76: runner.type([13])                      // Return, Enter
        case 51: runner.type([127])                         // Delete (backspace)
        case 53, 123, 124, 125, 126: return                 // Esc and arrows: nothing
        default:
            if e.modifierFlags.contains(.command) { return super.keyDown(with: e) }   // ⌘C, ⌘A keep working
            if e.modifierFlags.contains(.control), let c = e.charactersIgnoringModifiers?.lowercased().unicodeScalars.first,
               c.value >= 97, c.value <= 122 { runner.type([UInt8(c.value - 96)]); return }   // Ctrl-letter
            if let s = e.characters, !s.isEmpty { runner.type(Array(s.utf8)) }
        }
    }
}

final class SetupRunner {
    static let shared = SetupRunner()

    private(set) var running = false
    private(set) var console = ConsoleBuffer()
    private(set) var state = SetupState(items: [])
    private(set) var cancelled = false
    /// Called on the main queue when the script ended: its exit status, and whether Cancel (or the switch to Terminal) stopped it.
    var onExit: ((Int32, Bool) -> Void)?

    private var master: Int32 = -1
    private var events: Int32 = -1
    private var pid: pid_t = 0
    private var readSource: DispatchSourceRead?
    private var eventSource: DispatchSourceRead?
    private var procSource: DispatchSourceProcess?
    private var lines = LineSplitter()

    /// True while the script waits for a line with the typing hidden (a password prompt): the pty has echo off and line mode on.
    var wantsHiddenLine: Bool {
        guard running, master >= 0 else { return false }
        var t = termios()
        guard tcgetattr(master, &t) == 0 else { return false }
        return (t.c_lflag & tcflag_t(ECHO)) == 0 && (t.c_lflag & tcflag_t(ICANON)) != 0
    }

    /// Starts `bash <script>` in a new session with a pseudo-terminal as its terminal and a pipe on descriptor 3 for the machine lines.
    func start(script: String, items: [Requirement]) throws {
        guard !running else { return }
        console = ConsoleBuffer(); state = SetupState(items: items); cancelled = false; lines = LineSplitter()
        var m: Int32 = -1, s: Int32 = -1
        var size = winsize(ws_row: 24, ws_col: 100, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&m, &s, nil, nil, &size) == 0 else { throw NSError(domain: "SetupRunner", code: Int(errno)) }
        guard let slavePath = ttyname(s).map({ String(cString: $0) }) else { close(m); close(s); throw NSError(domain: "SetupRunner", code: 1) }
        var pipeFDs: [Int32] = [0, 0]
        guard pipe(&pipeFDs) == 0 else { close(m); close(s); throw NSError(domain: "SetupRunner", code: Int(errno)) }
        // keep the ends well away from 0...3, so the file actions below cannot mix them up
        let readEnd = fcntl(pipeFDs[0], F_DUPFD_CLOEXEC, 20), writeEnd = fcntl(pipeFDs[1], F_DUPFD_CLOEXEC, 20)
        close(pipeFDs[0]); close(pipeFDs[1])
        _ = fcntl(m, F_SETFD, FD_CLOEXEC); _ = fcntl(s, F_SETFD, FD_CLOEXEC)

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawn_file_actions_addopen(&actions, 0, slavePath, O_RDWR, 0)       // opened by path in the new session: it becomes the terminal (/dev/tty)
        posix_spawn_file_actions_adddup2(&actions, 0, 1)
        posix_spawn_file_actions_adddup2(&actions, 0, 2)
        posix_spawn_file_actions_adddup2(&actions, writeEnd, 3)
        posix_spawn_file_actions_addchdir_np(&actions, NSHomeDirectory())
        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        var defaults = sigset_t(), mask = sigset_t()
        sigfillset(&defaults); sigemptyset(&mask)
        posix_spawnattr_setsigdefault(&attr, &defaults); posix_spawnattr_setsigmask(&attr, &mask)
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_CLOEXEC_DEFAULT))

        var env = ProcessInfo.processInfo.environment
        env["TERM"] = "dumb"; env["NO_COLOR"] = "1"
        if env["LANG"] == nil { env["LANG"] = "en_US.UTF-8" }
        let argv = ["bash", script], envp = env.map { "\($0.key)=\($0.value)" }
        var cargv = argv.map { strdup($0) } + [nil], cenvp = envp.map { strdup($0) } + [nil]
        defer { cargv.forEach { free($0) }; cenvp.forEach { free($0) } }
        var child: pid_t = 0
        let rc = posix_spawn(&child, "/bin/bash", &actions, &attr, cargv, cenvp)
        posix_spawn_file_actions_destroy(&actions); posix_spawnattr_destroy(&attr)
        close(s); close(writeEnd)
        guard rc == 0 else { close(m); close(readEnd); throw NSError(domain: "SetupRunner", code: Int(rc)) }

        master = m; events = readEnd; pid = child; running = true
        _ = fcntl(m, F_SETFL, fcntl(m, F_GETFL) | O_NONBLOCK); _ = fcntl(readEnd, F_SETFL, fcntl(readEnd, F_GETFL) | O_NONBLOCK)
        let rs = DispatchSource.makeReadSource(fileDescriptor: m, queue: .main)
        rs.setEventHandler { [weak self] in self?.drainOutput() }
        rs.resume(); readSource = rs
        let es = DispatchSource.makeReadSource(fileDescriptor: readEnd, queue: .main)
        es.setEventHandler { [weak self] in self?.drainEvents() }
        es.resume(); eventSource = es
        let ps = DispatchSource.makeProcessSource(identifier: child, eventMask: .exit, queue: .main)
        ps.setEventHandler { [weak self] in self?.processEnded() }
        ps.resume(); procSource = ps
    }

    /// Everything there is to read now, and whether the other side is gone: end of file, or an error other than "nothing yet"
    /// (EAGAIN) or "interrupted" (EINTR). The pty reports the end of the script with EIO.
    private func readAll(_ fd: Int32) -> (data: Data, ended: Bool) {
        var out = Data(), buf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = read(fd, &buf, buf.count)
            if n > 0 { out.append(buf, count: n); continue }
            if n == 0 { return (out, true) }
            let e = errno
            if e == EINTR { continue }
            return (out, e != EAGAIN && e != EWOULDBLOCK)
        }
    }
    private func drainOutput() {
        guard master >= 0 else { return }
        let r = readAll(master)
        if !r.data.isEmpty { console.feed(r.data) }
        if r.ended { readSource?.cancel(); readSource = nil }
    }
    private func drainEvents() {
        guard events >= 0 else { return }
        let r = readAll(events)
        for l in lines.feed(r.data) {
            guard let e = parseMachineLine(l) else { continue }
            state.apply(e)
            if e == .admin { DispatchQueue.main.async { FirstRunWindow.adminAsked() } }   // the window says what and why first
        }
        if r.ended { eventSource?.cancel(); eventSource = nil }
    }

    private func processEnded() {
        var status: Int32 = 0
        waitpid(pid, &status, 0)
        killpg(pid, SIGTERM)   // anything the script left behind in its group (a download, a sleep)
        drainOutput(); drainEvents()
        readSource?.cancel(); eventSource?.cancel(); procSource?.cancel(); readSource = nil; eventSource = nil; procSource = nil
        close(master); close(events); master = -1; events = -1
        running = false
        let code: Int32 = (status & 0x7F) == 0 ? (status >> 8) & 0xFF : 128 + (status & 0x7F)
        onExit?(code, cancelled)
    }

    /// Keystrokes typed into the pane go straight to the script's terminal, as in Terminal: macOS's own prompt ("Password:")
    /// reads them, and while it hides the typing nothing is shown. Calendar Desk keeps no copy.
    func type(_ bytes: [UInt8]) {
        guard running, master >= 0, !bytes.isEmpty else { return }
        _ = bytes.withUnsafeBufferPointer { write(master, $0.baseAddress, $0.count) }
    }
    /// Tests: one line typed into the terminal.
    func send(_ line: String) { type(Array((line + "\r").utf8)) }

    /// Ctrl-C to the script; if it is still there after 2 seconds, SIGTERM to its whole group; after 2 more, SIGKILL.
    func cancel() {
        guard running, !cancelled else { return }
        cancelled = true
        let target = pid
        var ctrlC: UInt8 = 3
        _ = write(master, &ctrlC, 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self = self, self.running, self.pid == target else { return }
            killpg(target, SIGTERM)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self = self, self.running, self.pid == target else { return }
                killpg(target, SIGKILL)
            }
        }
    }
}


// MARK: The administrator steps (macOS's own password window)

/// Apple's tools and Homebrew need an administrator. In the Welcome window nobody types a password into Calendar Desk: the script
/// says `@@admin`, and the app asks macOS to run a short, fixed script as an administrator (`do shell script ... with administrator
/// privileges`). macOS shows its own window ("Calendar Desk wants to make changes"), takes the password or Touch ID itself and
/// never gives it to the app. The root script installs Apple's tools with `softwareupdate` and Homebrew from Homebrew's signed
/// installer package (downloaded, resumably, by the script beforehand), writes its output to a log the script shows in the pane,
/// and its result to a file the script waits for. In Terminal (the fallback) the script uses `sudo` as before.
enum AdminSteps {
    static var logURL: URL { Config.dir.appendingPathComponent("CalendarDesk-admin.log") }
    static var resultURL: URL { Config.dir.appendingPathComponent("CalendarDesk-admin.result") }
    static var packageURL: URL { Requirements.cacheDir.appendingPathComponent("Homebrew.pkg") }
    /// Homebrew signs its installer package with this Developer ID team. The package is for Apple silicon only: on an Intel Mac
    /// the script installs Homebrew with Homebrew's install.sh, which asks for the password with sudo in the setup pane.
    static let homebrewTeam = "927JGANW46"   // read from Homebrew.pkg 7.0.18 with pkgutil --check-signature (notarized)

    /// The script run as root. Fixed text: only the paths and the user's short name go in, all quoted.
    static func rootScript(user: String = NSUserName()) -> String {
        let q = Requirements.shellQuote
        return #"""
        #!/bin/bash
        # Calendar Desk: the administrator steps, run by macOS after you allowed them in its own password window.
        # Installs only Apple's Command Line Tools (softwareupdate, the route of Homebrew's install.sh, BSD 2-Clause) and Homebrew
        # (Homebrew's signed installer package). Nothing else.
        LOG=\#(q(logURL.path)); RESULT=\#(q(resultURL.path)); PKG=\#(q(packageURL.path)); OWNER=\#(q(user))
        exec >>"$LOG" 2>&1
        rc=0
        if ! /usr/bin/xcode-select -p >/dev/null 2>&1; then
          echo "@@step clt"
          echo "Installing Apple's developer tools with softwareupdate…"
          P=/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
          /usr/bin/touch "$P"
          L=$(/usr/sbin/softwareupdate -l 2>&1 | grep -B 1 -E 'Command Line Tools' | awk -F'*' '/^ *\*/ {print $2}' | sed -e 's/^ *Label: //' -e 's/^ *//' | sort -V | tail -n1)
          if [ -n "$L" ]; then
            echo "Installing $L"
            /usr/sbin/softwareupdate -i --verbose "$L" && /usr/bin/xcode-select --switch /Library/Developer/CommandLineTools
          fi
          /bin/rm -f "$P"
        fi
        if [ ! -x /opt/homebrew/bin/brew ] && [ ! -x /usr/local/bin/brew ] && /usr/bin/xcode-select -p >/dev/null 2>&1 \
           && { [ -f "$PKG" ] || [ -f "$PKG.part" ]; }; then
          echo "@@step brew"
          # the package may still be downloading (Calendar Desk does that as you, at the same time): wait for it, at most an hour
          [ -f "$PKG" ] || echo "Waiting for Homebrew's installer to finish downloading…"
          w=0; until [ -f "$PKG" ] || [ -f "$PKG.failed" ] || [ "$w" -ge 3600 ]; do sleep 2; w=$((w + 2)); done
        fi
        if [ ! -x /opt/homebrew/bin/brew ] && [ ! -x /usr/local/bin/brew ] && [ -f "$PKG" ]; then
          echo "Installing Homebrew from Homebrew's installer package…"
          if /usr/sbin/pkgutil --check-signature "$PKG" | grep -q "(\#(homebrewTeam))"; then
            /usr/sbin/installer -pkg "$PKG" -target / || rc=2
          else
            echo "Homebrew's installer package is not signed by Homebrew. Not installed."; rc=3
          fi
        fi
        echo "$rc" > "$RESULT.tmp"
        /usr/sbin/chown "$OWNER" "$LOG" "$RESULT.tmp"
        /bin/mv -f "$RESULT.tmp" "$RESULT"

        """#
    }

    /// Asks macOS to run the root script. Returns at once: the script runs in the background and writes its result file.
    /// No OK (Cancel in macOS's window): the result file says "cancelled".
    static func request() {
        try? FileManager.default.removeItem(at: resultURL)
        if ProcessInfo.processInfo.environment["NEXTCAL_FAKE_ADMIN"] == "cancel" { writeResult("cancelled"); return }
        let b64 = Data(rootScript().utf8).base64EncodedString()
        // Tests in a virtual machine whose account has sudo without a password: the same root script, run with `sudo -n` instead of
        // macOS's password window (nobody can type a password there). Without such sudo it fails like a cancelled window.
        if ProcessInfo.processInfo.environment["NEXTCAL_FAKE_ADMIN"] == "sudo" {
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", "/bin/echo \(b64) | /usr/bin/base64 -D | /usr/bin/sudo -n /bin/bash >/dev/null 2>&1 &"]
            do { try p.run(); p.waitUntilExit() } catch { writeResult("failed") }
            return
        }
        let source = "do shell script \"/bin/echo \(b64) | /usr/bin/base64 -D | /bin/bash >/dev/null 2>&1 &\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let e = error {
            let n = (e[NSAppleScript.errorNumber] as? Int) ?? 0
            logDetail("setup: administrator steps not started (\(n))")
            writeResult(n == -128 ? "cancelled" : "failed")
        }
    }
    private static func writeResult(_ s: String) { try? Data((s + "\n").utf8).write(to: resultURL, options: .atomic) }
}

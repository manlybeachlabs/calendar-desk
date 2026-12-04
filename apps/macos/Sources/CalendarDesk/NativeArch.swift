import Foundation

// On a Mac with Apple silicon, Calendar Desk and the Calendar window always run natively, never through Rosetta.
//
// Every program Calendar Desk ships (itself, its firefoxpwa, Mozilla's Firefox) is universal. A universal program started by a
// program that runs through Rosetta runs through Rosetta as well, so a Calendar Desk opened through Rosetta (installed from a
// Terminal that runs through Rosetta, "Open using Rosetta" ticked, or started by an Intel-only program) started its Calendar window
// through Rosetta too, and Firefox showed its "Firefox is running using Rosetta" bar. Three guards:
//   1. Calendar Desk starts itself again natively, once, when it finds it runs through Rosetta (`relaunchNativelyIfTranslated`).
//   2. Firefox and firefoxpwa started directly by Calendar Desk are started natively all the same (`NativeArch.prefer`).
//   3. The app file's starter (a shell script) starts itself again natively when it runs through Rosetta (`nativeStarterLine`).
// Info.plist also carries LSRequiresNativeExecution, so macOS offers no "Open using Rosetta" for Calendar Desk. On an Intel Mac
// nothing runs through Rosetta, so none of this changes anything there.
enum NativeArch {
    /// Set in the environment of the native start (1.), so a start that is still translated never tries again.
    static let triedVariable = "CALENDAR_DESK_NATIVE_TRIED"
    /// Set by the starter's line (3.) for the same reason.
    static let starterVariable = "CALENDAR_DESK_NATIVE"

    /// True when this process runs through Rosetta (`sysctl.proc_translated` is 1). On an Intel Mac the name does not exist: false.
    static var isTranslated: Bool {
        if let fake = ProcessInfo.processInfo.environment["NEXTCAL_FAKE_TRANSLATED"] { return fake == "1" }   // tests
        var v: Int32 = 0; var size = MemoryLayout<Int32>.size
        return sysctlbyname("sysctl.proc_translated", &v, &size, nil, 0) == 0 && v == 1
    }

    /// Pure. What Calendar Desk does at its start.
    enum StartAction: Equatable { case runAsIs, relaunchNatively, stayTranslated }
    static func startAction(translated: Bool, alreadyTried: Bool) -> StartAction {
        guard translated else { return .runAsIs }
        return alreadyTried ? .stayTranslated : .relaunchNatively
    }

    /// Pure. The program and arguments that start `executable` natively: unchanged unless this process runs through Rosetta, then
    /// through `/usr/bin/arch -arm64` (which replaces itself with the program: the process id stays the same).
    /// A program with no Apple silicon part (an Intel-only Homebrew firefoxpwa) is left as it is: `arch` would refuse it.
    static func nativeCommand(executable: String, arguments: [String], translated: Bool, hasAppleSiliconPart: Bool = true) -> (executable: String, arguments: [String]) {
        translated && hasAppleSiliconPart ? ("/usr/bin/arch", ["-arm64", executable] + arguments) : (executable, arguments)
    }

    /// Makes `p` start its program natively when this process runs through Rosetta (guard 2). Call after setting
    /// `executableURL` and `arguments`, before `run()`.
    static func prefer(_ p: Process) {
        guard isTranslated, let exe = p.executableURL?.path else { return }
        let c = nativeCommand(executable: exe, arguments: p.arguments ?? [], translated: true, hasAppleSiliconPart: MachO.hasAppleSiliconPart(exe))
        p.executableURL = URL(fileURLWithPath: c.executable); p.arguments = c.arguments
    }

    /// True on a Mac with Apple silicon, also when this process runs through Rosetta (`hw.optional.arm64`).
    static var isAppleSilicon: Bool {
        if let fake = ProcessInfo.processInfo.environment["NEXTCAL_FAKE_APPLE_SILICON"] { return fake == "1" }   // tests
        var v: Int32 = 0; var size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.optional.arm64", &v, &size, nil, 0) == 0 && v == 1
    }

    /// Pure. On a Mac with Apple silicon, a program with no Apple silicon part (it would run through Rosetta), else nil.
    static func rosettaProblem(appleSilicon: Bool, cpuTypes: Set<cpu_type_t>?) -> String? {
        guard appleSilicon, let t = cpuTypes else { return nil }   // unreadable: the other checks judge the file
        return t.contains(CPU_TYPE_ARM64) ? nil : "it is built for Intel Macs only, so it would run through Rosetta"
    }

    /// Guard 1: when Calendar Desk runs through Rosetta, it replaces itself with its own native part (same process id, same
    /// arguments, same environment plus `triedVariable`), once. If that fails it goes on as it is and says so in its log.
    static func relaunchNativelyIfTranslated() {
        let env = ProcessInfo.processInfo.environment
        switch startAction(translated: isTranslated, alreadyTried: env[triedVariable] != nil) {
        case .runAsIs:
            unsetenv(triedVariable)   // the programs it starts never see it
            return
        case .stayTranslated:
            FileHandle.standardError.write(Data("Calendar Desk runs through Rosetta: the native start did not take\n".utf8))
            return
        case .relaunchNatively: break
        }
        guard let exe = Bundle.main.executablePath ?? CommandLine.arguments.first else { return }
        setenv(triedVariable, "1", 1)
        // Through `/usr/bin/arch -arm64`, which replaces this process (same process id) and then itself with the native part.
        // Measured 4 Dec: replacing this process with its native part directly (posix_spawn with an arm64 binary preference) ran
        // Calendar Desk natively, but the programs it started still ran through Rosetta.
        guard MachO.hasAppleSiliconPart(exe) else { return }   // a build for Intel Macs only (a developer build): nothing to switch to
        let c = nativeCommand(executable: exe, arguments: Array(CommandLine.arguments.dropFirst()), translated: true)
        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETEXEC))
        let argv: [UnsafeMutablePointer<CChar>?] = ([c.executable] + c.arguments).map { strdup($0) } + [nil]
        var pid: pid_t = 0
        let rc = posix_spawn(&pid, c.executable, nil, &attr, argv, environ)   // returns only when it failed
        argv.forEach { free($0) }
        FileHandle.standardError.write(Data("Calendar Desk runs through Rosetta: the native start failed (\(rc))\n".utf8))
    }

    /// Pure. The starter's line (guard 3): run through Rosetta, the script starts itself again natively, once, so the program it
    /// starts (Firefox, firefoxpwa) runs natively too. `sysctl.proc_translated` does not exist on an Intel Mac: nothing happens.
    static let nativeStarterLine = "[ -z \"$\(starterVariable)\" ] && [ \"$(/usr/sbin/sysctl -n sysctl.proc_translated 2>/dev/null)\" = 1 ] && "
        + "\(starterVariable)=1 && export \(starterVariable) && exec /usr/bin/arch -arm64 /bin/sh \"$0\" \"$@\"\nunset \(starterVariable)"

    /// `CalendarDesk --native-arch-table`: what each guard does.
    static func table() -> [String] {
        var out = ["# at the start of Calendar Desk"]
        for (t, a) in [(false, false), (true, false), (true, true), (false, true)] {
            out.append("through Rosetta: \(t ? "yes" : "no"), native start tried: \(a ? "yes" : "no") -> \(startAction(translated: t, alreadyTried: a))")
        }
        out.append("# Firefox or firefoxpwa started directly")
        for t in [false, true] {
            let c = nativeCommand(executable: "/e/Firefox.app/Contents/MacOS/firefox", arguments: ["--profile", "/p"], translated: t)
            out.append("through Rosetta: \(t ? "yes" : "no") -> \(([c.executable] + c.arguments).joined(separator: " "))")
        }
        out.append("# a program with no Apple silicon part (an Intel-only Homebrew firefoxpwa) is started as it is")
        let x = nativeCommand(executable: "/usr/local/bin/firefoxpwa", arguments: ["site", "launch"], translated: true, hasAppleSiliconPart: false)
        out.append("through Rosetta: yes -> \(([x.executable] + x.arguments).joined(separator: " "))")
        out.append("# the engine and firefoxpwa's Firefox: their parts (Mach-O header), and the check on each kind of Mac")
        let arm = Set([CPU_TYPE_ARM64]), intel = Set([CPU_TYPE_X86_64]), both = arm.union(intel)
        for (name, types) in [("universal", both as Set<cpu_type_t>?), ("Apple silicon only", arm), ("Intel only", intel), ("unreadable", nil)] {
            for a in [true, false] {
                out.append("\(name) on \(a ? "Apple silicon" : "Intel"): " + (rosettaProblem(appleSilicon: a, cpuTypes: types) ?? "ok"))
            }
        }
        out.append("# the parts read from a program's first bytes")
        func fat(_ types: [UInt32]) -> Data { Data([0xca, 0xfe, 0xba, 0xbe, 0, 0, 0, UInt8(types.count)] + types.flatMap { t in (0..<20).map { i in i < 4 ? UInt8(t >> (24 - 8 * UInt32(i)) & 0xff) : 0 } }) }
        func names(_ t: Set<cpu_type_t>?) -> String {
            guard let t else { return "not a program" }
            return t.map { $0 == CPU_TYPE_ARM64 ? "arm64" : $0 == CPU_TYPE_X86_64 ? "x86_64" : "\($0)" }.sorted().joined(separator: " ")
        }
        for (name, d) in [("universal", fat([0x01000007, 0x0100000c])), ("thin arm64", Data([0xcf, 0xfa, 0xed, 0xfe, 0x0c, 0, 0, 0x01])),
                          ("thin x86_64", Data([0xcf, 0xfa, 0xed, 0xfe, 0x07, 0, 0, 0x01])), ("a shell script", Data("#!/bin/sh\n".utf8)),
                          ("a Java class file", Data([0xca, 0xfe, 0xba, 0xbe, 0, 0, 0, 0x34])), ("empty", Data())] {
            out.append("\(name): \(names(MachO.cpuTypes(header: d)))")
        }
        out.append("# the app file's starter, first lines")
        out += engineLoaderScript(siteID: "SITE", firefoxpwa: "/test/bin/firefoxpwa", bundleID: "com.manlybeachlabs.calendar",
                                  engine: "/e/Firefox.app/Contents/MacOS/firefox").split(separator: "\n").prefix(4).map(String.init)
        return out
    }
}

/// Reads which processors a program is built for from its Mach-O header (no `lipo`: it needs Apple's developer tools).
enum MachO {
    /// The CPU types of the program at `path` (one for a thin program, each part of a universal one); nil when it is not a program.
    static func cpuTypes(_ path: String) -> Set<cpu_type_t>? {
        guard let h = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? h.close() }
        return cpuTypes(header: h.readData(ofLength: 4096))
    }
    /// Pure. The same, from the first bytes of the file.
    static func cpuTypes(header d: Data) -> Set<cpu_type_t>? {
        let b = [UInt8](d)
        func be32(_ o: Int) -> UInt32? { o + 4 <= b.count ? b[o..<o + 4].reduce(0) { $0 << 8 | UInt32($1) } : nil }
        func le32(_ o: Int) -> UInt32? { be32(o).map { $0.byteSwapped } }
        guard let magic = be32(0) else { return nil }
        switch magic {
        case 0xcafebabe, 0xcafebabf:   // universal (fat, fat 64): big-endian header, one entry per part
            let entry = magic == 0xcafebabe ? 20 : 32
            guard let n = be32(4), n > 0, n < 32 else { return nil }   // 0xcafebabe with a large count is a Java class file
            var out = Set<cpu_type_t>()
            for i in 0..<Int(n) { guard let t = be32(8 + i * entry) else { return nil }; out.insert(cpu_type_t(bitPattern: t)) }
            return out
        case 0xcffaedfe, 0xcefaedfe:   // thin, little-endian (MH_MAGIC_64, MH_MAGIC as stored)
            return le32(4).map { [cpu_type_t(bitPattern: $0)] }
        default: return nil
        }
    }
    static func hasAppleSiliconPart(_ path: String) -> Bool { cpuTypes(path)?.contains(CPU_TYPE_ARM64) ?? false }
}

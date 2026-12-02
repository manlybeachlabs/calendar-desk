import Foundation

// MARK: - Today's date on the Dock icon while the Calendar app runs
// A running app's Dock icon can only be changed by the app itself (Apple Calendar and ChatGPT do it from inside their own
// process: NSApplication.applicationIconImage). The Calendar app is a Firefox engine, so Calendar Desk puts one small script
// into the Calendar app's own Firefox profile, in the place firefoxpwa documents for user code (`chrome/user/boot.sys.mjs`).
// The script runs inside the Calendar app, looks at `dock-icon.icns` next to it every few seconds and, when that file has
// changed, sets it as the app's Dock icon. Calendar Desk rewrites `dock-icon.icns` with today's date (DateIcon), at the start,
// at midnight and when the Mac wakes. No permission is needed: both sides only touch files in the Calendar app's own profile.

enum DockIcon {
    /// The script. Plain words in the comments: it is the one piece of code Calendar Desk puts inside another program.
    static let script = #"""
    // Calendar Desk: puts today's date on the Dock icon of this Calendar app.
    // Installed and refreshed by Calendar Desk; it is safe to delete (the icon then only changes when the app is opened).
    // It runs inside this app and sets this app's own Dock icon from dock-icon.icns next to it (the way Apple Calendar does).
    // It reads one file every few seconds, uses no network and changes nothing else.
    let timer = null;
    try {
      let ct = typeof ctypes !== "undefined" ? ctypes : null;
      if (!ct) ct = ChromeUtils.importESModule("resource://gre/modules/ctypes.sys.mjs").ctypes;
      const { setInterval } = ChromeUtils.importESModule("resource://gre/modules/Timer.sys.mjs");
      const objc = ct.open("/usr/lib/libobjc.A.dylib");
      const D = ct.default_abi, P = ct.voidptr_t;
      const getClass = objc.declare("objc_getClass", D, P, ct.char.ptr);
      const sel = objc.declare("sel_registerName", D, P, ct.char.ptr);
      const send0 = objc.declare("objc_msgSend", D, P, P, P);
      const send1 = objc.declare("objc_msgSend", D, P, P, P, P);
      const sendStr = objc.declare("objc_msgSend", D, P, P, P, ct.char.ptr);
      const iconFile = PathUtils.join(Services.dirsvc.get("ProfD", Ci.nsIFile).path, "chrome", "user", "dock-icon.icns");
      let last = 0;
      const apply = async () => {
        try {
          const info = await IOUtils.stat(iconFile);
          if (info.lastModified === last) return;
          const path = sendStr(getClass("NSString"), sel("stringWithUTF8String:"), iconFile);
          const image = send1(send0(getClass("NSImage"), sel("alloc")), sel("initWithContentsOfFile:"), path);
          if (image.isNull()) return;
          send1(send0(getClass("NSApplication"), sel("sharedApplication")), sel("setApplicationIconImage:"), image);
          last = info.lastModified;
        } catch (_) {}
      };
      timer = setInterval(apply, 5000);
    } catch (_) {}
    """#

    /// `<profile>/chrome/user`: where firefoxpwa looks for user code.
    static func folder(profile: URL) -> URL { profile.appendingPathComponent("chrome/user") }

    /// Puts the script and the icon into the Calendar app's profile. Writes a file only when its content differs (so a run
    /// that changes nothing leaves the files alone). Returns the names of the files it wrote.
    @discardableResult
    static func install(profile: URL, icns: Data) throws -> [String] {
        let fm = FileManager.default
        let dir = folder(profile: profile)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var wrote: [String] = []
        let body = Data((script + "\n").utf8)
        let boot = dir.appendingPathComponent("boot.sys.mjs")
        if (try? Data(contentsOf: boot)) != body { try body.write(to: boot, options: .atomic); wrote.append("boot.sys.mjs") }
        let icon = dir.appendingPathComponent("dock-icon.icns")
        if (try? Data(contentsOf: icon)) != icns { try icns.write(to: icon, options: .atomic); wrote.append("dock-icon.icns") }
        return wrote
    }

    /// True when the script is in place and the icon was written today.
    static func isCurrent(profile: URL, today: Date) -> Bool {
        let dir = folder(profile: profile)
        guard (try? Data(contentsOf: dir.appendingPathComponent("boot.sys.mjs"))) == Data((script + "\n").utf8),
              let m = (try? FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent("dock-icon.icns").path))?[.modificationDate] as? Date
        else { return false }
        return m >= Calendar.current.startOfDay(for: today)
    }

    /// `CalendarDesk --dock-hook-test`: installs into a scratch profile and reports what was written (nothing of the real Mac is touched).
    static func selfTest() -> [String] {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("calendar-desk-dock-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        var out: [String] = []
        let a = Data("icon-A".utf8), b = Data("icon-B".utf8)
        out.append("first install: " + ((try? install(profile: tmp, icns: a))?.joined(separator: ", ") ?? "failed"))
        out.append("same again: " + ((try? install(profile: tmp, icns: a))?.joined(separator: ", ")).map { $0.isEmpty ? "nothing written" : $0 }!)
        out.append("next day's icon: " + ((try? install(profile: tmp, icns: b))?.joined(separator: ", ") ?? "failed"))
        out.append("script is current: \(isCurrent(profile: tmp, today: Date()))")
        out.append("files: " + ((try? FileManager.default.contentsOfDirectory(atPath: folder(profile: tmp).path))?.sorted().joined(separator: ", ") ?? "none"))
        return out
    }
}

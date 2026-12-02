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
    // Calendar Desk: makes this Calendar app feel like its own app.
    // Installed and refreshed by Calendar Desk; it is safe to delete (the app then looks like Firefox again).
    // It runs inside this app and does three things, without any network:
    //   1. shows today's date on the Dock icon, from dock-icon.icns next to this file (the way Apple Calendar does);
    //   2. puts "Calendar Desk Settings…" first in the app menu and the Dock menu; it opens Calendar Desk's Settings & About;
    //   3. trims the browser menus to what a calendar needs, so the Firefox settings are not mistaken for the app's settings.
    const { setInterval, setTimeout } = ChromeUtils.importESModule("resource://gre/modules/Timer.sys.mjs");
    const SETTINGS = "Calendar Desk Settings…";
    const BUNDLE_ID = "com.manlybeachlabs.calendar";

    // Calendar Desk's own program is a second app in the menu bar. Started with --show-settings it opens Settings & About (a copy
    // that finds another one running hands over to it and quits); started with --background it only makes sure the menu bar item
    // is there.
    const calendarDeskArgs = (extra) => ["-g", "-b", BUNDLE_ID, "--args", extra];
    const settingsOpenArgs = () => ["-b", BUNDLE_ID, "--args", "--show-settings"];
    const runOpen = (args) => {
      try {
        const file = Cc["@mozilla.org/file/local;1"].createInstance(Ci.nsIFile);
        file.initWithPath("/usr/bin/open");
        const proc = Cc["@mozilla.org/process/util;1"].createInstance(Ci.nsIProcess);
        proc.init(file);
        proc.runAsync(args, args.length);
      } catch (_) {}
    };
    function openSettings() { runOpen(settingsOpenArgs()); }
    function startCalendarDesk() { runOpen(calendarDeskArgs("--background")); }

    // ---- Cocoa through ctypes: the Dock icon and the native application menu
    let cocoa = null;
    try {
      const ct = typeof ctypes !== "undefined" ? ctypes : ChromeUtils.importESModule("resource://gre/modules/ctypes.sys.mjs").ctypes;
      const objc = ct.open("/usr/lib/libobjc.A.dylib");
      const D = ct.default_abi, P = ct.voidptr_t;
      cocoa = {
        getClass: objc.declare("objc_getClass", D, P, ct.char.ptr),
        sel: objc.declare("sel_registerName", D, P, ct.char.ptr),
        send0: objc.declare("objc_msgSend", D, P, P, P),
        send1: objc.declare("objc_msgSend", D, P, P, P, P),
        sendStr: objc.declare("objc_msgSend", D, P, P, P, ct.char.ptr),
        sendRetStr: objc.declare("objc_msgSend", D, ct.char.ptr, P, P),
        sendAt: objc.declare("objc_msgSend", D, P, P, P, ct.long),
        sendLong: objc.declare("objc_msgSend", D, ct.long, P, P),
        sendBool: objc.declare("objc_msgSend", D, P, P, P, ct.int8_t),
        sendIsTrue: objc.declare("objc_msgSend", D, ct.int8_t, P, P),
      };
    } catch (_) {}
    const nsstr = (s) => cocoa.sendStr(cocoa.getClass("NSString"), cocoa.sel("stringWithUTF8String:"), s);
    const jsstr = (ns) => { try { return cocoa.sendRetStr(ns, cocoa.sel("UTF8String")).readString(); } catch (_) { return ""; } };

    const appName = () => { try { return jsstr(cocoa.send1(cocoa.send0(cocoa.getClass("NSBundle"), cocoa.sel("mainBundle")), cocoa.sel("objectForInfoDictionaryKey:"), nsstr("CFBundleName"))); } catch (_) { return ""; } };

    let lastIcon = 0;
    async function applyDockIcon() {
      if (!cocoa) return;
      try {
        const file = PathUtils.join(Services.dirsvc.get("ProfD", Ci.nsIFile).path, "chrome", "user", "dock-icon.icns");
        const info = await IOUtils.stat(file);
        if (info.lastModified === lastIcon) return;
        const { getClass, sel, send0, send1, sendStr } = cocoa;
        const path = sendStr(getClass("NSString"), sel("stringWithUTF8String:"), file);
        const image = send1(send0(getClass("NSImage"), sel("alloc")), sel("initWithContentsOfFile:"), path);
        if (image.isNull()) return;
        send1(send0(getClass("NSApplication"), sel("sharedApplication")), sel("setApplicationIconImage:"), image);
        lastIcon = info.lastModified;
      } catch (_) {}
    }

    // The application menu is native. Firefox puts the original items back each time the menu opens, so this checks four times a
    // second (a handful of calls when nothing is to be done) and changes it again through Cocoa.
    let appMenuName = "";
    function fixAppMenu() {
      if (!cocoa) return;
      try {
        const { getClass, sel, send0, send1, sendAt, sendLong, sendBool, sendIsTrue } = cocoa;
        const app = send0(getClass("NSApplication"), sel("sharedApplication"));
        // Asking Cocoa for an item that is not there raises an exception that closes Firefox, so every step is checked first.
        const mainMenu = send0(app, sel("mainMenu"));
        if (mainMenu.isNull() || sendLong(mainMenu, sel("numberOfItems")) < 1) return;
        const appItem = sendAt(mainMenu, sel("itemAtIndex:"), 0);
        if (appItem.isNull()) return;
        const sub = send0(appItem, sel("submenu"));
        if (sub.isNull() || sendLong(sub, sel("numberOfItems")) < 1) return;
        if (sendIsTrue(sendAt(sub, sel("itemAtIndex:"), 0), sel("isHidden"))) return;   // already done: the first item (About) stays hidden
        if (!appMenuName) appMenuName = appName();
        const n = sendLong(sub, sel("numberOfItems"));
        for (let i = 0; i < n; i++) {
          const item = sendAt(sub, sel("itemAtIndex:"), i);
          const title = jsstr(send0(item, sel("title")));
          if (/^About |Default Browser|^Share Firefox|Touch Bar/.test(title)) sendBool(item, sel("setHidden:"), 1);
          else if (title === "Settings…" || title === "Preferences…") send1(item, sel("setTitle:"), nsstr(SETTINGS));
          else if (title.includes("Firefox") && appMenuName) send1(item, sel("setTitle:"), nsstr(title.replace("Firefox", appMenuName)));
        }
      } catch (_) {}
    }

    // ---- the menus of the window
    // Keeps only `keepIds` visible in a menu (Firefox shows some items again when a menu opens, so this watches them).
    function trim(d, menuId, keepIds) {
      const menu = d.getElementById(menuId);
      const pop = menu && menu.querySelector("menupopup");
      if (!pop) return;
      const apply = () => {
        const kids = Array.from(pop.children);
        for (const it of kids) {
          if (it.localName === "menuseparator") continue;
          const want = keepIds.includes(it.id);
          if (it.hidden === want) it.hidden = !want;
        }
        let before = false;   // a separator shows only between two visible items
        kids.forEach((it, i) => {
          if (it.localName !== "menuseparator") { if (!it.hidden) before = true; return; }
          const after = kids.slice(i + 1).some((k) => k.localName !== "menuseparator" && !k.hidden);
          const show = before && after;
          if (it.hidden === show) it.hidden = !show;
          if (show) before = false;
        });
      };
      apply();
      new d.defaultView.MutationObserver(apply).observe(pop, { attributes: true, attributeFilter: ["hidden"], subtree: true, childList: true });
    }
    function hideMenu(d, id) {
      const m = d.getElementById(id);
      if (!m) return;
      m.hidden = true;
      new d.defaultView.MutationObserver(() => { if (!m.hidden) m.hidden = true; }).observe(m, { attributes: true, attributeFilter: ["hidden"] });
    }

    function tweak(win) {
      try {
        const d = win.document;
        if (!d || d.documentURI !== "chrome://browser/content/browser.xhtml" || d.getElementById("calendar-desk-marker")) return;
        const marker = d.createXULElement("box"); marker.id = "calendar-desk-marker"; marker.hidden = true; d.documentElement.appendChild(marker);
        // the application menu's Settings… is Calendar Desk's; the Firefox settings move to Tools, named "advanced"
        // (the native menu is built from these, so they are changed before it is built; fixAppMenu is the second line)
        const name = appName();
        const setLabel = (id, label) => {
          const m = d.getElementById(id);
          if (m) { m.removeAttribute("data-l10n-id"); m.removeAttribute("data-l10n-args"); m.setAttribute("label", label); }
        };
        for (const id of ["menu_settings", "menu_preferences"]) setLabel(id, SETTINGS);
        for (const id of ["menu_setAsDefault", "menu_referralsPage", "menu_mac_touch_bar", "aboutName"]) { const m = d.getElementById(id); if (m) m.remove(); }
        if (name) { setLabel("menu_mac_hide_app", "Hide " + name); setLabel("menu_FileQuitItem", "Quit " + name); }
        win.addEventListener("command", (e) => {
          const id = e.target && e.target.id;
          if (id === "menu_settings" || id === "menu_preferences" || id === "key_preferencesCmdMac") {
            e.stopImmediatePropagation(); e.preventDefault(); openSettings();
          }
        }, true);
        const tools = d.getElementById("tools-menu");
        const pop = tools && tools.querySelector("menupopup");
        if (pop) {
          const adv = d.createXULElement("menuitem");
          adv.id = "calendar-desk-browser-settings";
          adv.setAttribute("label", "Browser Settings (advanced)…");
          adv.addEventListener("command", () => { try { win.calendarDeskAdvancedSettings(); } catch (_) {} });
          pop.appendChild(adv);
        }
        for (const id of ["history-menu", "bookmarksMenu", "profiles-menu", "helpMenu"]) hideMenu(d, id);
        trim(d, "file-menu", ["menu_newNavigatorTab", "menu_newNavigator", "menu_close", "menu_closeWindow", "menu_print"]);
        trim(d, "view-menu", ["viewFullZoomMenu", "enterFullScreenItem", "exitFullScreenItem"]);
        trim(d, "tools-menu", ["menu_openDownloads", "menu_pageInfo", "calendar-desk-browser-settings"]);
      } catch (_) {}
    }

    // Firefox's own settings page (about:preferences) never opens by itself: whatever asks for it (the application menu's
    // Settings…, a shortcut) gets Calendar Desk's Settings instead. Only "Browser Settings (advanced)…" in the Tools menu reaches it.
    function guardPreferences(win) {
      try {
        const gb = win.gBrowser;
        if (!gb || win.calendarDeskGuard) return;
        win.calendarDeskGuard = true;
        let allow = false;
        win.calendarDeskAdvancedSettings = () => {
          allow = true;
          win.openPreferences();
          setTimeout(() => { allow = false; }, 5000);
        };
        gb.addTabsProgressListener({
          onLocationChange(browser, webProgress, request, location) {
            try {
              if (!webProgress.isTopLevel || !location || !location.spec.startsWith("about:preferences")) return;
              const tab = gb.getTabForBrowser(browser);
              if (!tab || tab._calendarDeskAllowed) return;
              if (allow) { tab._calendarDeskAllowed = true; allow = false; return; }
              gb.removeTab(tab);
              openSettings();
            } catch (_) {}
          },
        });
      } catch (_) {}
    }

    function dockMenu() {
      try {
        const d = Services.appShell.hiddenDOMWindow.document;
        const menu = d.getElementById("menu_mac_dockmenu");
        if (!menu || d.getElementById("calendar-desk-dock-settings")) return;
        const item = d.createXULElement("menuitem");
        item.id = "calendar-desk-dock-settings";
        item.setAttribute("label", SETTINGS);
        item.addEventListener("command", openSettings);
        menu.insertBefore(item, menu.firstChild);
        const priv = d.getElementById("macDockMenuNewPrivateWindow");
        if (priv) priv.hidden = true;
      } catch (_) {}
    }

    // The application menu is built when a window has loaded, so the window is changed at DOMContentLoaded, before that.
    Services.ww.registerNotification({
      observe(subject, topic) {
        if (topic === "domwindowopened") subject.addEventListener("DOMContentLoaded", () => tweak(subject), { once: true });
      },
    });
    Services.obs.addObserver({ observe(subject) { setTimeout(() => { tweak(subject); guardPreferences(subject); dockMenu(); startTimers(); startCalendarDesk(); }, 1500); } }, "browser-delayed-startup-finished");
    for (const win of Services.wm.getEnumerator("navigator:browser")) setTimeout(() => { tweak(win); guardPreferences(win); startTimers(); }, 500);
    setTimeout(dockMenu, 8000);
    let timersStarted = false;
    function startTimers() {   // not before the window is up: the menu bar does not exist yet
      if (timersStarted) return;
      timersStarted = true;
      setInterval(fixAppMenu, 250);
      setInterval(applyDockIcon, 5000);
    }
    """#

    /// Makes the browser's own settings page (about:preferences) short and plain: only what a calendar app may need, and a line that
    /// says where Calendar Desk's own settings are. Lives in the Calendar app's profile as chrome/userContent.css.
    static let styles = #"""
    /* Calendar Desk: a shorter page for the browser's own settings (safe to delete). */
    @-moz-document url-prefix("about:preferences") {
      #category-sync, #category-home, #category-search, #category-passwords-autofill, #category-languages,
      #category-ai-features, #category-experimental, #category-more-from-mozilla, #category-about,
      moz-page-nav-button[view="paneSync"], moz-page-nav-button[view="paneHome"], moz-page-nav-button[view="paneSearch"],
      moz-page-nav-button[view="panePasswordsAutofill"], moz-page-nav-button[view="paneLanguages"], moz-page-nav-button[view="paneAi"],
      moz-page-nav-button[view="paneExperimental"], moz-page-nav-button[view="paneMoreFromMozilla"], moz-page-nav-button[view="paneAbout"] {
        display: none !important;
      }
      moz-page-nav-button:not([view]) { display: none !important; }   /* the links at the bottom: Extensions and themes, Firefox support */
      body { padding-top: 38px !important; }
      body::before {
        content: "Advanced browser settings. Calendar Desk's own settings: Google Calendar menu, then Calendar Desk Settings…";
        position: fixed; top: 0; left: 0; right: 0; z-index: 100000; box-sizing: border-box;
        padding: 9px 16px; background: #fff3cd; color: #3d3200; font: 13px system-ui, sans-serif; text-align: center;
      }
    }
    """#
    /// Takes the browser's buttons out of the Calendar window (site information, tracking, extensions, the menu button, the list of
    /// tabs): what is left is the tab strip, so the window looks like an app. Lives in the profile as chrome/userChrome.css.
    static let chromeStyles = #"""
    /* Calendar Desk: the Calendar window without the browser's buttons (safe to delete). */
    @namespace url("http://www.mozilla.org/keymaster/gatekeeper/there.is.only.xul");
    #alltabs-button, #permissions-button, #tracking-protection-button, #identity-button, #unified-extensions-button,
    #nav-bar-overflow-button, #PanelUI-menu-button, #identity-permission-box { display: none !important; }
    """#
    static let stylesMarker = "/* Calendar Desk:"
    static let stylesPref = "toolkit.legacyUserProfileCustomizations.stylesheets"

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
        // the settings page style (never over a file that is not ours) and the preference that lets Firefox read it
        for (name, text) in [("userContent.css", styles), ("userChrome.css", chromeStyles)] {
            let css = profile.appendingPathComponent("chrome/\(name)")
            let body = Data((text + "\n").utf8)
            let existing = try? String(contentsOf: css, encoding: .utf8)
            if existing == nil || existing!.contains(stylesMarker) {   // never over a file that is not ours
                if (existing.map { Data($0.utf8) }) != body { try body.write(to: css, options: .atomic); wrote.append(name) }
            }
        }
        let userJS = profile.appendingPathComponent("user.js")
        if !((try? String(contentsOf: userJS, encoding: .utf8)) ?? "").contains("\"\(stylesPref)\"") {
            try CalendarSetup.setPref(stylesPref, "true", in: userJS); wrote.append("user.js")
        }
        return wrote
    }

    /// True when the script is in place and the icon was written today.
    static func isCurrent(profile: URL, today: Date) -> Bool {
        let dir = folder(profile: profile)
        guard (try? Data(contentsOf: dir.appendingPathComponent("boot.sys.mjs"))) == Data((script + "\n").utf8),
              (try? Data(contentsOf: profile.appendingPathComponent("chrome/userContent.css"))) == Data((styles + "\n").utf8),
              (try? Data(contentsOf: profile.appendingPathComponent("chrome/userChrome.css"))) == Data((chromeStyles + "\n").utf8),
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
        func tree(_ root: URL) -> String {
            let fm = FileManager.default
            let names = (fm.enumerator(atPath: root.path)?.allObjects as? [String] ?? []).filter { var d: ObjCBool = false; fm.fileExists(atPath: root.appendingPathComponent($0).path, isDirectory: &d); return !d.boolValue }
            return names.sorted().joined(separator: ", ")
        }
        out.append("files: " + tree(tmp))
        out.append("user.js sets the stylesheet preference: " + (((try? String(contentsOf: tmp.appendingPathComponent("user.js"), encoding: .utf8)) ?? "").contains("\"\(stylesPref)\", true") ? "yes" : "no"))
        // a profile that already has a style file of its own: it is left alone
        let other = FileManager.default.temporaryDirectory.appendingPathComponent("calendar-desk-dock-test-other-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: other) }
        try? FileManager.default.createDirectory(at: other.appendingPathComponent("chrome"), withIntermediateDirectories: true)
        try? "body { color: red }\n".write(to: other.appendingPathComponent("chrome/userContent.css"), atomically: true, encoding: .utf8)
        _ = try? install(profile: other, icns: a)
        out.append("a style file that is not ours stays: " + (((try? String(contentsOf: other.appendingPathComponent("chrome/userContent.css"), encoding: .utf8)) ?? "") == "body { color: red }\n" ? "yes" : "no"))
        out.append("not ours, so the profile is not current: \(!isCurrent(profile: other, today: Date()))")
        return out
    }
}

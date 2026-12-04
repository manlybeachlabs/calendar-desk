import Cocoa

// MARK: - Today's date on the Dock icon while the Calendar app runs
// A running app's Dock icon can only be changed by the app itself (Apple Calendar and ChatGPT do it from inside their own
// process: NSApplication.applicationIconImage). The Calendar app is a Firefox engine, so Calendar Desk puts one small script
// into the Calendar app's own Firefox profile, in the place firefoxpwa documents for user code (`chrome/user/boot.sys.mjs`).
// The script runs inside the Calendar app, looks at `dock-icon.icns` next to it every few seconds and, when that file has
// changed, sets it as the app's Dock icon. Calendar Desk rewrites `dock-icon.icns` with today's date (DateIcon), at the start,
// at midnight and when the Mac wakes. No permission is needed: both sides only touch files in the Calendar app's own profile.

enum DockIcon {
    /// The script. Plain words in the comments: it is the one piece of code Calendar Desk puts inside another program.
    static var script: String { script(bundleID: Requirements.bundleID) }
    /// The script for one bundle id (a test copy with another id reaches only itself). Stops loudly if the line to change is gone.
    static func script(bundleID: String) -> String {
        let line = #"const BUNDLE_ID = "com.manlybeachlabs.calendar";"#
        precondition(scriptTemplate.contains(line), "the BUNDLE_ID line of the boot script is gone")
        return scriptTemplate.replacingOccurrences(of: line, with: "const BUNDLE_ID = \(jsonString(bundleID));")
    }
    static let scriptTemplate = #"""
    // Calendar Desk: makes this Calendar app feel like its own app.
    // Installed and refreshed by Calendar Desk; it is safe to delete (the app then looks like Firefox again).
    // It runs inside this app and does six things, without any network:
    //   1. shows today's date on the Dock icon, from dock-icon.icns next to this file (the way Apple Calendar does);
    //   2. puts "About Calendar Desk", "Check for Updates…" (right under it) and "Settings & More…" in the app menu and
    //      "Settings & More…" first in the Dock menu; About and Settings & More open Calendar Desk's Settings & More, and Check for
    //      Updates asks Calendar Desk's menu bar program to look for a new version (the item cannot call this script: AppKit
    //      cannot call a js-ctypes callback, it crashes; the item drops a note into a plain Cocoa array that this script reads);
    //   3. trims the browser menus to what a calendar needs, so the Firefox settings are not mistaken for the app's settings;
    //   4. names the window and the tab "Calendar Desk" (the tab keeps the date range of the week it shows), and the app itself
    //      "Calendar Desk" in the menu bar, the Dock and Cmd-Tab (the name macOS keeps for a running app, set from inside it);
    //   5. adds a short note inside the "Touch your security key" popup that says how to sign in without a security key, and what
    //      Calendar Desk is doing about passkeys (from passkey-note.txt next to this file, which Calendar Desk keeps current);
    //   6. at the start of a window, closes the extra copies of the calendar tab (see oneCalendarTab).
    const { setInterval, setTimeout } = ChromeUtils.importESModule("resource://gre/modules/Timer.sys.mjs");
    const APP = "Calendar Desk";
    const SETTINGS = "Settings & More…";
    const ABOUT = "About Calendar Desk";
    const UPDATES = "Check for Updates…";
    const CALENDAR_HOST = "calendar.google.com";
    const BUNDLE_ID = "com.manlybeachlabs.calendar";

    // Calendar Desk's own program is a second app in the menu bar. Started with --show-settings it opens Settings & More (a copy
    // that finds another one running hands over to it and quits); started with --background it only makes sure the menu bar item
    // is there.
    const calendarDeskArgs = (extra) => ["-g", "-b", BUNDLE_ID, "--args", extra];
    // -n: a running Calendar Desk would only be brought forward by a plain `open` (macOS passes no arguments to it, and that "reopen"
    // shows the Calendar window again, which looks like a reload); a short-lived new copy hands --show-settings over and quits.
    const settingsOpenArgs = () => ["-n", "-b", BUNDLE_ID, "--args", "--show-settings"];
    // Same hand-over for "Check for Updates…": a short-lived new copy tells the running one to check and quits.
    const updatesOpenArgs = () => ["-n", "-b", BUNDLE_ID, "--args", "--check-for-updates"];
    const REMOVAL_URL = "https://github.com/manlybeachlabs/calendar-desk/blob/main/docs/install.md#uninstall";
    // `onFail` runs when `open` ends with an error (for example, no program with that bundle id is left on this Mac).
    const runOpen = (args, onFail) => {
      try {
        const file = Cc["@mozilla.org/file/local;1"].createInstance(Ci.nsIFile);
        file.initWithPath("/usr/bin/open");
        const proc = Cc["@mozilla.org/process/util;1"].createInstance(Ci.nsIProcess);
        proc.init(file);
        if (!onFail) { proc.runAsync(args, args.length); return; }
        proc.runAsync(args, args.length, { observe(subject, topic) {
          try { if (topic === "process-failed" || (topic === "process-finished" && proc.exitValue !== 0)) onFail(); } catch (_) {}
        } });
      } catch (_) {}
    };
    // When the menu bar program is gone (the person trashed it and kept this window app), "Settings & More…" opens the steps for
    // removing the rest, on GitHub, in the default browser, instead of doing nothing.
    function openSettings() { runOpen(settingsOpenArgs(), () => runOpen([REMOVAL_URL])); }
    function openUpdates() { runOpen(updatesOpenArgs(), () => runOpen([REMOVAL_URL])); }
    function startCalendarDesk() { runOpen(calendarDeskArgs("--background")); }
    // One Quit: when this window app quits (Cmd-Q, Dock menu, Quit Calendar Desk), the menu bar program is told to quit too.
    // -n starts a short-lived copy that quits the running one; a plain `open` of a running program would only pass the arguments by.
    const quitArgs = () => ["-g", "-n", "-b", BUNDLE_ID, "--args", "--quit"];
    function quitCalendarDesk() { runOpen(quitArgs()); }

    // Signed out, Google sends calendar.google.com to its Workspace sales page ("Shareable online calendar", "Try Calendar for
    // work"). In this window that page is never what the person wants: it goes to Google's own sign-in for Calendar instead.
    const SIGN_IN_URL = "https://accounts.google.com/ServiceLogin?service=cl&continue=https%3A%2F%2Fcalendar.google.com%2Fcalendar%2Fu%2F0%2Fr&followup=https%3A%2F%2Fcalendar.google.com%2Fcalendar%2Fu%2F0%2Fr";
    function signInInsteadOf(url) {
      try {
        const u = new URL(String(url));
        return u.hostname === "workspace.google.com" && /\/products\/calendar\/?$/.test(u.pathname) ? SIGN_IN_URL : null;
      } catch (_) { return null; }
    }

    // ---- names (pure, so they can be tested without Firefox)
    const hostOf = (url) => { try { return new URL(String(url)).hostname; } catch (_) { return ""; } };
    // The window title: "Calendar Desk" on the calendar, "<page title> — Calendar Desk" on other pages (Meet, Docs).
    function windowTitleFor(url, pageTitle) {
      if (hostOf(url) === CALENDAR_HOST) return APP;
      const t = String(pageTitle || "").trim();
      if (!t || t === APP || t.endsWith(" — " + APP)) return APP;
      return t + " — " + APP;
    }
    // The tab label: the page's own words without the product name ("Week of November 30, 2026"); other hosts are left alone.
    function tabLabelFor(url, pageTitle) {
      if (hostOf(url) !== CALENDAR_HOST) return pageTitle;
      const m = /^(?:Google Calendar|.+? - Calendar|Calendar)\s+[-–]\s+(.+)$/.exec(String(pageTitle || ""));
      return m ? m[1] : "Calendar";
    }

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
        ct, objc, D, P,
      };
    } catch (_) {}
    // "Check for Updates…" must not call into this script. A menu item's target has to be an Objective-C object, and the first
    // design made one whose method was a js-ctypes callback. That crashes Firefox: when AppKit delivers the click from the native
    // event loop no JavaScript is running, so the callback finds no JavaScript global and reads address 0 (seen in Firefox 161.0.1,
    // EXC_BAD_ACCESS in js::ctypes::CClosure::ClosureStub). So no js-ctypes callback is used anywhere in this file.
    // Instead the item's target is one plain NSMutableArray (made once, kept in this variable for good, never released) and its
    // action is addObject:. A click makes AppKit run [array addObject:item], which is plain Cocoa and needs no JavaScript. Each
    // pass of fixAppMenu (four times a second) looks at [array count]; when a click is waiting it empties the array and asks for
    // the update check once, however many clicks were waiting.
    let updatesArray = null, updatesArrayTried = false, menuInit3 = null, menuInsert = null;
    function updatesTarget() {
      if (updatesArrayTried) return updatesArray;
      updatesArrayTried = true;
      try {
        if (!cocoa) return null;
        const { ct, objc, D, P, getClass, sel, send0 } = cocoa;
        menuInit3 = objc.declare("objc_msgSend", D, P, P, P, P, P, P);
        menuInsert = objc.declare("objc_msgSend", D, ct.void_t, P, P, P, ct.long);
        const made = send0(send0(getClass("NSMutableArray"), sel("alloc")), sel("init"));
        if (made.isNull()) return null;
        updatesArray = made;
      } catch (_) { updatesArray = null; }
      return updatesArray;
    }
    // A click waiting in the array becomes one request (an empty array does nothing).
    function takeUpdatesClicks() {
      if (!updatesArray) return;
      const { sel, send0, sendLong } = cocoa;
      if (Number(sendLong(updatesArray, sel("count"))) > 0) {
        send0(updatesArray, sel("removeAllObjects"));
        openUpdates();
      }
    }
    // The bold name in the menu bar (and the Dock and Cmd-Tab) is the name macOS keeps for the running app. It comes from the
    // program's Info.plist (Firefox), which cannot change without breaking Mozilla's signature, so it is set here, at the start,
    // through LaunchServices (the call Chromium uses to name its helper processes). Nothing is written to disk.
    function nameApp() {
      try {
        const ct = typeof ctypes !== "undefined" ? ctypes : ChromeUtils.importESModule("resource://gre/modules/ctypes.sys.mjs").ctypes;
        const cs = ct.open("/System/Library/Frameworks/CoreServices.framework/CoreServices");
        const cf = ct.open("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation");
        const D = ct.default_abi, P = ct.voidptr_t;
        const currentASN = cs.declare("_LSGetCurrentApplicationASN", D, P);
        const setItem = cs.declare("_LSSetApplicationInformationItem", D, ct.int32_t, ct.int, P, P, P, P);
        const displayNameKey = cs.declare("_kLSDisplayNameKey", P);
        const cfString = cf.declare("CFStringCreateWithCString", D, P, P, ct.char.ptr, ct.uint32_t);
        const asn = currentASN();
        if (!asn.isNull()) setItem(-2, asn, displayNameKey, cfString(null, APP, 0x08000100), null);   // -2: this session; UTF-8
      } catch (_) {}
    }
    nameApp();
    const nsstr = (s) => cocoa.sendStr(cocoa.getClass("NSString"), cocoa.sel("stringWithUTF8String:"), s);
    const jsstr = (ns) => { try { return cocoa.sendRetStr(ns, cocoa.sel("UTF8String")).readString(); } catch (_) { return ""; } };

    // The Dock icon: today's date. Firefox PWA sets the site's own icon (a letter) after the window starts, so each pass also checks that
    // the icon in place is still ours and puts it back if not (the file is read again only when it changed, at midnight).
    let lastIcon = 0, ourImage = null;
    async function applyDockIcon() {
      if (!cocoa) return;
      try {
        const { getClass, sel, send0, send1, sendStr } = cocoa;
        const app = send0(getClass("NSApplication"), sel("sharedApplication"));
        const file = PathUtils.join(Services.dirsvc.get("ProfD", Ci.nsIFile).path, "chrome", "user", "dock-icon.icns");
        const info = await IOUtils.stat(file);
        if (info.lastModified !== lastIcon || !ourImage) {
          const path = sendStr(getClass("NSString"), sel("stringWithUTF8String:"), file);
          const image = send1(send0(getClass("NSImage"), sel("alloc")), sel("initWithContentsOfFile:"), path);
          if (image.isNull()) return;
          ourImage = image; lastIcon = info.lastModified;
        }
        const current = send0(app, sel("applicationIconImage"));
        if (String(current) !== String(ourImage)) send1(app, sel("setApplicationIconImage:"), ourImage);
      } catch (_) {}
    }

    // The application menu is native. Firefox puts the original items back each time the menu opens, so this checks four times a
    // second (a handful of calls when nothing is to be done) and changes it again through Cocoa.
    function fixAppMenu() {
      if (!cocoa) return;
      try { takeUpdatesClicks(); } catch (_) {}   // before anything that depends on the menu: a click is never lost
      try {
        const { getClass, sel, send0, send1, sendAt, sendLong, sendBool } = cocoa;
        const app = send0(getClass("NSApplication"), sel("sharedApplication"));
        // Asking Cocoa for an item that is not there raises an exception that closes Firefox, so every step is checked first.
        const mainMenu = send0(app, sel("mainMenu"));
        if (mainMenu.isNull() || sendLong(mainMenu, sel("numberOfItems")) < 1) return;
        const appItem = sendAt(mainMenu, sel("itemAtIndex:"), 0);
        if (appItem.isNull()) return;
        const sub = send0(appItem, sel("submenu"));
        if (sub.isNull() || sendLong(sub, sel("numberOfItems")) < 1) return;
        // every pass looks at each item (a handful): Firefox may put one back while another is already ours
        const n = Number(sendLong(sub, sel("numberOfItems")));
        let aboutIndex = -1, updatesCount = 0;
        for (let i = 0; i < n; i++) {
          const item = sendAt(sub, sel("itemAtIndex:"), i);
          const title = jsstr(send0(item, sel("title")));
          // Settings is found by its key (⌘,) as well as by its title, so a new wording from Firefox is still caught
          const isSettings = title === "Settings…" || title === "Preferences…" || title === SETTINGS ||
            (jsstr(send0(item, sel("keyEquivalent"))) === "," && (Number(sendLong(item, sel("keyEquivalentModifierMask"))) & 0x100000) !== 0);
          if (/Default Browser|^Share Firefox|Touch Bar/.test(title)) { if (!cocoa.sendIsTrue(item, sel("isHidden"))) sendBool(item, sel("setHidden:"), 1); }
          else if (title === UPDATES) updatesCount++;
          else if (/^About /.test(title)) { aboutIndex = i; if (title !== ABOUT) send1(item, sel("setTitle:"), nsstr(ABOUT)); }
          else if (isSettings) { if (title !== SETTINGS) send1(item, sel("setTitle:"), nsstr(SETTINGS)); }
          else if (title.includes("Firefox")) send1(item, sel("setTitle:"), nsstr(title.replace("Firefox", APP)));
        }
        // "Check for Updates…" right under About (never two: when one exists anywhere in the menu, none is added). Its target is
        // the array and its action addObject:, so a click lands in the array (see updatesTarget).
        if (aboutIndex >= 0 && updatesCount === 0) {
          const target = updatesTarget();
          if (target && !target.isNull() && menuInit3 && menuInsert) {
            const made = menuInit3(send0(getClass("NSMenuItem"), sel("alloc")), sel("initWithTitle:action:keyEquivalent:"),
              nsstr(UPDATES), sel("addObject:"), nsstr(""));
            if (!made.isNull()) {
              send1(made, sel("setTarget:"), target);
              menuInsert(sub, sel("insertItem:atIndex:"), made, aboutIndex + 1);
            }
          }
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

    // About Calendar Desk is Calendar Desk's (it shows its Settings & More, where the version and the credits are), never Firefox's
    // About window. Firefox opens that window from its own menu code (openAboutDialog), which the application menu's About reaches
    // without passing the window's command listener, so the function itself is replaced in each window, the hidden one included.
    function ourAbout(win) {
      try {
        if (!win || win.calendarDeskAbout || typeof win.openAboutDialog !== "function") return;
        win.calendarDeskAbout = true;
        win.openAboutDialog = function () { openSettings(); };
      } catch (_) {}
    }
    // The last line: a Firefox About window that opens anyway (a path not known today) closes at once and Settings & More opens.
    const FIREFOX_ABOUT = "chrome://browser/content/aboutDialog.xhtml";
    function closeFirefoxAbout(win) {
      try {
        if (win && win.document && win.document.documentURI === FIREFOX_ABOUT) { win.close(); openSettings(); return true; }
      } catch (_) {}
      return false;
    }

    function tweak(win) {
      try {
        const d = win.document;
        if (!d || d.documentURI !== "chrome://browser/content/browser.xhtml" || d.getElementById("calendar-desk-marker")) return;
        const marker = d.createXULElement("box"); marker.id = "calendar-desk-marker"; marker.hidden = true; d.documentElement.appendChild(marker);
        // the application menu's Settings & More… and About are Calendar Desk's; the Firefox settings move to Tools, named
        // "advanced" (the native menu is built from these, so they are changed before it is built; fixAppMenu is the second line)
        const setLabel = (id, label) => {
          const m = d.getElementById(id);
          if (m) { m.removeAttribute("data-l10n-id"); m.removeAttribute("data-l10n-args"); m.setAttribute("label", label); }
        };
        for (const id of ["menu_settings", "menu_preferences"]) setLabel(id, SETTINGS);
        setLabel("aboutName", ABOUT);
        for (const id of ["menu_setAsDefault", "menu_referralsPage", "menu_mac_touch_bar"]) { const m = d.getElementById(id); if (m) m.remove(); }
        setLabel("menu_mac_hide_app", "Hide " + APP); setLabel("menu_FileQuitItem", "Quit " + APP);
        win.addEventListener("command", (e) => {
          const id = e.target && e.target.id;
          if (id === "menu_settings" || id === "menu_preferences" || id === "key_preferencesCmdMac" || id === "aboutName") {
            e.stopImmediatePropagation(); e.preventDefault(); openSettings();
          }
        }, true);
        ourAbout(win);
        const tools = d.getElementById("tools-menu");
        const pop = tools && tools.querySelector("menupopup");
        if (pop) {
          const adv = d.createXULElement("menuitem");
          adv.id = "calendar-desk-browser-settings";
          adv.setAttribute("label", "Advanced Browser Settings…");
          adv.addEventListener("command", () => { try { win.calendarDeskAdvancedSettings(); } catch (_) {} });
          pop.appendChild(adv);
        }
        for (const id of ["history-menu", "bookmarksMenu", "profiles-menu", "helpMenu"]) hideMenu(d, id);
        // the shortcuts of the hidden menus stay off too (an id that does not exist is ignored)
        for (const id of ["openFileKb", "addBookmarkAsKb", "bookmarkAllTabsKb", "manBookmarkKb", "viewBookmarksSidebarKb", "viewBookmarksToolbarKb",
          "key_privatebrowsing", "showAllHistoryKb", "key_gotoHistory", "key_sanitize",
          // the shortcuts of items trimmed from Tools and View: Firefox's Add-ons, developer tools, source, console, screenshots, reader
          "key_openAddons", "key_toggleToolbox", "key_viewSource", "key_browserConsole", "key_screenshot", "key_toggleReaderMode",
          "key_responsiveDesignMode"]) {
          const k = d.getElementById(id);
          if (k) k.setAttribute("disabled", "true");
        }
        // ⌘K, ⌘J, ⌘E: the browser's web search and downloads shortcuts. This window has no search bar, so they opened an empty
        // "[JavaScript Application] null" prompt (seen by the owner). Found by their wording key, so a renamed id is still caught.
        try {
          for (const k of Array.from(d.querySelectorAll("key"))) {
            const l = k.getAttribute("data-l10n-id") || "";
            const c = k.getAttribute("command") || "";
            if (k.id === "key_search" || k.id === "key_openDownloads" || c === "Tools:Search" || c === "Tools:Downloads" ||
                l === "search-focus-shortcut" || l === "search-focus-shortcut-alt" || l === "downloads-shortcut") k.setAttribute("disabled", "true");
          }
        } catch (_) {}   // on its own: a failure here must not stop the menu trimming below
        trim(d, "file-menu", ["menu_newNavigatorTab", "menu_newNavigator", "menu_close", "menu_closeWindow", "menu_print"]);
        trim(d, "view-menu", ["viewFullZoomMenu", "enterFullScreenItem", "exitFullScreenItem"]);
        trim(d, "tools-menu", ["menu_openDownloads", "menu_pageInfo", "calendar-desk-browser-settings"]);
      } catch (_) {}
    }

    // Firefox's own settings page (about:preferences) never opens by itself (nor does about:addons): whatever asks for it (the application menu's
    // Settings…, a shortcut) gets Calendar Desk's Settings instead. Only "Advanced Browser Settings…" in the Tools menu reaches it.
    // Loads Google's sign-in for Calendar in place of the Workspace sales page; true when it did.
    function toSignIn(browser, spec) {
      const signIn = signInInsteadOf(spec);
      if (!signIn) return false;
      const sys = Services.scriptSecurityManager.getSystemPrincipal();
      try { browser.loadURI(Services.io.newURI(signIn), { triggeringPrincipal: sys }); }
      catch (_) { try { browser.fixupAndLoadURIString(signIn, { triggeringPrincipal: sys }); } catch (_) {} }
      return true;
    }
    // the page shown instead of the engine's error page when there is no network lives in its own file
    try { ChromeUtils.importESModule("resource://user/offline.sys.mjs"); } catch (_) {}

    function guardPreferences(win) {
      try {
        const gb = win.gBrowser;
        if (!gb || win.calendarDeskGuard) return;
        win.calendarDeskGuard = true;
        // a page that finished loading before this ran (the start page loads fast) is looked at too
        setTimeout(() => { try { for (const b of Array.from(gb.browsers || [])) toSignIn(b, b.currentURI && b.currentURI.spec); } catch (_) {} }, 0);
        let allow = false;
        win.calendarDeskAdvancedSettings = () => {
          allow = true;
          win.openPreferences();
          setTimeout(() => { allow = false; }, 5000);
        };
        gb.addTabsProgressListener({
          onLocationChange(browser, webProgress, request, location) {
            try {
              if (!webProgress.isTopLevel || !location) return;
              if (toSignIn(browser, location.spec)) return;
              if (location.spec.startsWith("about:addons")) {   // Mozilla's add-ons page has no way in; it never stays open
                const t = gb.getTabForBrowser(browser);
                if (t && (gb.tabs || [t, t]).length > 1) gb.removeTab(t);
                return;
              }
              if (!location.spec.startsWith("about:preferences")) return;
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

    // The window title and the tab labels say Calendar Desk. Each step is guarded: when Firefox renames one of these inside,
    // Google's own title and label come back and nothing else changes.
    function brandWindow(win) {
      try {
        const gb = win.gBrowser;
        if (!gb || win.calendarDeskBrand) return;
        win.calendarDeskBrand = true;
        const urlOf = (browser) => (browser && browser.currentURI && browser.currentURI.spec) || "";
        if (typeof gb.getWindowTitleForBrowser === "function") {
          const original = gb.getWindowTitleForBrowser;
          gb.getWindowTitleForBrowser = function (browser) {
            const t = original.apply(this, arguments);
            try { return windowTitleFor(urlOf(browser), (browser && browser.contentTitle) || t); } catch (_) { return t; }
          };
        }
        const relabel = (tab) => {
          try {
            const browser = tab && tab.linkedBrowser;
            if (!browser) return;
            const label = tabLabelFor(urlOf(browser), browser.contentTitle);
            if (!label || tab.getAttribute("label") === label) return;
            if (typeof gb._setTabLabel === "function") gb._setTabLabel(tab, label); else tab.setAttribute("label", label);
          } catch (_) {}
        };
        const all = () => { try { Array.from(gb.tabs || []).forEach(relabel); if (typeof gb.updateTitlebar === "function") gb.updateTitlebar(); } catch (_) {} };
        const strip = gb.tabContainer;
        if (strip) strip.addEventListener("TabAttrModified", (e) => relabel(e.target));
        win.addEventListener("pageshow", all, true);
        gb.addTabsProgressListener({ onLocationChange() { setTimeout(all, 0); } });
        all();
      } catch (_) {}
    }

    // When a page asks for a passkey, this window can only offer Firefox's "Touch your security key" popup: passkeys saved in
    // iCloud Keychain or on a phone need an Apple permission that only Mozilla's own signed Firefox carries, and the Firefox inside
    // this app is re-signed by firefoxpwa (docs/troubleshooting.md). So the popup gets a short, calm note that says the way out.
    // When Calendar Desk is fetching Mozilla's Firefox, or it is ready and this window must restart, passkey-note.txt says so (read
    // each time the popup shows; without the file this default stays).
    const PASSKEY_HINT = "Signing in with Touch ID or your phone does not work in this window yet. No security key? Click Cancel, " +
      "then \u201cTry another way\u201d on Google's page to use your password or your phone.";
    const passkeyNotePath = () => PathUtils.join(Services.dirsvc.get("ProfD", Ci.nsIFile).path, "chrome", "user", "passkey-note.txt");
    function passkeyHint(win) {
      try {
        const panel = win.PopupNotifications && win.PopupNotifications.panel;
        if (!panel || win.calendarDeskPasskeyHint) return;
        win.calendarDeskPasskeyHint = true;
        const add = () => {
          try {
            for (const n of Array.from(panel.children)) {
              const id = n.getAttribute("popupid") || n.id || "";
              if (!id.startsWith("webauthn-prompt-presence") || n.querySelector(".calendar-desk-passkey-hint")) continue;
              const body = n.querySelector(".popup-notification-body");
              if (!body) continue;   // not built yet: the observer below comes back when it is
              const line = win.document.createXULElement("description");
              line.className = "calendar-desk-passkey-hint";
              line.textContent = PASSKEY_HINT;
              line.setAttribute("style", "margin-block-start: 8px; max-width: 26em; opacity: 0.85;");
              body.appendChild(line);
              IOUtils.readUTF8(passkeyNotePath()).then((t) => { if (t && t.trim()) line.textContent = t.trim().slice(0, 600); }).catch(() => {});
            }
          } catch (_) {}
        };
        panel.addEventListener("popupshowing", add);
        panel.addEventListener("popupshown", add);
        // a prompt that replaces another one while the panel is open fires neither event: its new content is caught here
        new win.MutationObserver(add).observe(panel, { childList: true, subtree: true });
      } catch (_) {}
    }

    function dockMenu() {
      try {
        const d = Services.appShell.hiddenDOMWindow.document;
        ourAbout(Services.appShell.hiddenDOMWindow);   // the application menu while no window is open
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

    // ---- one calendar tab
    // Why tabs piled up: the profile restores the last tabs (browser.startup.page = 3), and firefoxpwa's start code adds the
    // site's start page (the calendar) as one more tab on every start, so each start left one more identical tab behind.
    // The rule: exact duplicates of one calendar page are cut to one, and firefoxpwa's bare start tab goes when the same account has
    // another calendar view, but only a tab that is new at this start (Calendar Desk marks the tabs it has seen). Other weeks, Month,
    // events, settings, search, Meet, Docs and other accounts are never closed, and the last tab is never closed. It only runs
    // while a window starts, never later, so a tab opened during the session is left alone.
    const CALENDAR_VIEW = /^\/calendar(\/u\/\d+)?(\/r)?(\/(day|week|month|year|agenda|schedule|customday|customweek|custom|\d+day)(\/\d+){0,3})?\/?$/;
    // What a tab is for this rule: { kind: "view", account, key } for a calendar view, or null for any other page (Google's sign-in
    // pages included: they are never touched). `key` is what makes two tabs exact duplicates: the account and the path without a
    // trailing slash (the query is ignored except authuser, the hash always).
    function calendarTabKind(url) {
      try {
        const u = new URL(String(url));
        if (u.hostname !== CALENDAR_HOST || !CALENDAR_VIEW.test(u.pathname)) return null;
        const path = u.pathname.replace(/\/+$/, "");
        const m = /\/u\/(\d+)/.exec(path);
        const q = u.searchParams.get("authuser");
        const account = m ? m[1] : (q && /^\d+$/.test(q) ? q : "0");
        return { kind: "view", account, key: "view|" + account + "|" + path, bare: /^\/calendar(\/u\/\d+)?(\/r)?$/.test(path) };
      } catch (_) { return null; }
    }
    // tabs: [{ url, selected, fresh }] in tab order; `fresh` is true for a tab that is new at this start. Returns the indices to close.
    // Step 1: exact duplicates (same account and page) lose all but one: a tab that is not fresh first, the selected one next, else
    // the first (a tab the person already had is kept over a new one; between two copies of one page the one on screen stays).
    // Step 2: firefoxpwa's extra start tab (a bare start page) is closed only when it is fresh, it survived step 1, and the same
    // account has another remaining calendar view that is not a bare start page. Google keeps the bare address for the default week,
    // so the address alone cannot tell the person's tab from the start tab: only a new tab may be taken for the start tab.
    // Another week, a Month tab or an event page is never a duplicate.
    function calendarTabsToClose(tabs) {
      tabs = tabs || [];
      const kinds = tabs.map((t) => calendarTabKind(t && t.url));
      const keep = {};
      const rank = (t) => (t.fresh ? 0 : 2) + (t.selected ? 1 : 0);   // higher is kept; the first wins a tie
      kinds.forEach((k, i) => { if (k && (!(k.key in keep) || rank(tabs[i]) > rank(tabs[keep[k.key]]))) keep[k.key] = i; });
      const close = new Set();
      kinds.forEach((k, i) => { if (k && keep[k.key] !== i) close.add(i); });
      const hasOther = {};
      kinds.forEach((k, i) => { if (k && k.kind === "view" && !k.bare && !close.has(i)) hasOther[k.account] = true; });
      kinds.forEach((k, i) => { if (k && k.kind === "view" && k.bare && tabs[i].fresh && !close.has(i) && hasOther[k.account]) close.add(i); });
      return close.size < tabs.length ? Array.from(close).sort((x, y) => x - y) : [];
    }
    // Which tabs are new at this start: a tab is "known" when Calendar Desk marked it in an earlier pass or start (the mark is a
    // custom tab value of the session, so it comes back with the restored tab; firefoxpwa's start tab has none).
    const KNOWN = "calendarDeskKnown";
    // The window's own SessionStore (this script cannot load SessionStore.sys.mjs itself in Firefox 161: "Failed to load", seen on
    // the test Mac 4 Dec); the module is the fallback for other setups.
    const sessionStore = (win) => (win && win.SessionStore) || ChromeUtils.importESModule("resource:///modules/sessionstore/SessionStore.sys.mjs").SessionStore;
    function isKnown(win, tab) { try { return sessionStore(win).getCustomTabValue(tab, KNOWN) === "1"; } catch (_) { return false; } }
    function markKnown(win, tab) { try { sessionStore(win).setCustomTabValue(tab, KNOWN, "1"); } catch (_) {} }
    // In a real window nothing is judged before the session restore has put the earlier tabs in (they are inserted before
    // firefoxpwa's start tab, which is the window's first tab: measured 4 Dec). Without a SessionStore (tests) there is no wait.
    let restoreDone = false;
    // A restored tab that is not loaded yet shows about:blank; its address is then read from the session data.
    function tabUrl(win, tab) {
      let url = "";
      try { url = (tab.linkedBrowser && tab.linkedBrowser.currentURI && tab.linkedBrowser.currentURI.spec) || ""; } catch (_) {}
      if (url && url !== "about:blank") return url;
      try { const typed = tab.linkedBrowser && tab.linkedBrowser.userTypedValue; if (typed) return String(typed); } catch (_) {}   // still loading
      try {
        const state = JSON.parse(sessionStore(win).getTabState(tab));
        const entries = state.entries || [];
        const entry = entries[(state.index || entries.length) - 1];
        if (entry && entry.url && entry.url !== "about:blank") return entry.url;
        if (state.userTypedValue) return String(state.userTypedValue);
      } catch (_) {}
      return url;
    }
    const START_WINDOW_MS = 15000;
    function oneCalendarTab(win) {
      try {
        const gb = win && win.gBrowser;
        if (!gb) return;
        if (!win.calendarDeskStartedAt) win.calendarDeskStartedAt = Date.now();
        if (Date.now() - win.calendarDeskStartedAt > START_WINDOW_MS) return;   // only while the window starts
        if (win.SessionStore && !restoreDone) return;   // the earlier tabs are not in yet
        const tabs = Array.from(gb.tabs || []);
        // With no mark on any tab (the first start with this version) no tab counts as new: only exact copies close this time.
        const known = tabs.map((tab) => isKnown(win, tab));
        const anyKnown = known.some(Boolean);
        const info = tabs.map((tab, i) => ({ url: tabUrl(win, tab), selected: tab === gb.selectedTab || tab.selected === true,
          fresh: anyKnown && !known[i] }));
        const gone = new Set();
        for (const i of calendarTabsToClose(info)) {
          try { gb.removeTab(tabs[i], { animate: false }); gone.add(i); } catch (_) {}
        }
        // what is still open is known from now on, but only a tab whose address was read: a start tab that has not loaded yet
        // (about:blank) stays unmarked, so the pass at its later address change can still close it
        tabs.forEach((tab, i) => { if (!gone.has(i) && info[i].url && info[i].url !== "about:blank") markKnown(win, tab); });
      } catch (_) {}
    }
    // A window's start: a pass now and again 2, 5 and 10 s later (the start tab and the restored tabs arrive in either order), and
    // one more each time a tab in this window changes address during the first 15 s (a slow network loads the start page late).
    function startPasses(win) {
      try {
        if (!win) return;
        const first = !win.calendarDeskStartedAt;
        oneCalendarTab(win);
        if (!first) return;
        for (const ms of [2000, 5000, 10000]) setTimeout(() => oneCalendarTab(win), ms);
        try { win.SessionStore.promiseAllWindowsRestored.then(() => { restoreDone = true; oneCalendarTab(win); }); } catch (_) {}
        if (win.gBrowser && typeof win.gBrowser.addTabsProgressListener === "function" && !win.calendarDeskTabWatch) {
          win.calendarDeskTabWatch = true;
          win.gBrowser.addTabsProgressListener({ onLocationChange() { setTimeout(() => oneCalendarTab(win), 0); } });
        }
        // A tab opened after the first 15 s is known at once (never earlier: that would mark firefoxpwa's start tab before a pass looks at it).
        const strip = win.gBrowser && win.gBrowser.tabContainer;
        if (strip && !win.calendarDeskTabOpenWatch) {
          win.calendarDeskTabOpenWatch = true;
          strip.addEventListener("TabOpen", (e) => { if (Date.now() - win.calendarDeskStartedAt > START_WINDOW_MS) markKnown(win, e.target); });
        }
      } catch (_) {}
    }

    // Calendar Desk's set-up starts this app once with no window, to complete its profile (CALENDAR_DESK_PREPARE): that start
    // neither starts nor quits the menu bar part.
    const PREPARING = (() => { try { return Services.env.exists("CALENDAR_DESK_PREPARE"); } catch (_) { return false; } })();
    // The application menu is built when a window has loaded, so the window is changed at DOMContentLoaded, before that.
    Services.ww.registerNotification({
      observe(subject, topic) {
        if (topic === "domwindowopened") subject.addEventListener("DOMContentLoaded", () => { if (!closeFirefoxAbout(subject)) tweak(subject); }, { once: true });
      },
    });
    Services.obs.addObserver({ observe() { restoreDone = true; try { for (const win of Services.wm.getEnumerator("navigator:browser")) startPasses(win); } catch (_) {} } }, "sessionstore-windows-restored");
    Services.obs.addObserver({ observe(subject) { startPasses(subject); guardPreferences(subject); brandWindow(subject); passkeyHint(subject); applyDockIcon(); setTimeout(() => { tweak(subject); guardPreferences(subject); brandWindow(subject); passkeyHint(subject); dockMenu(); startTimers(); if (!PREPARING) startCalendarDesk(); }, 1500); } }, "browser-delayed-startup-finished");
    Services.obs.addObserver({ observe() { if (!PREPARING) quitCalendarDesk(); } }, "quit-application-granted");
    for (const win of Services.wm.getEnumerator("navigator:browser")) { startPasses(win); setTimeout(() => { tweak(win); guardPreferences(win); brandWindow(win); passkeyHint(win); startTimers(); }, 500); }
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
    /// says where Calendar Desk's own settings are. Also puts Calendar Desk's name and icon in place of Google's mark in the header
    /// of calendar.google.com (only that page; one block, deleting it leaves Google's header). Lives in the Calendar app's profile
    /// as chrome/userContent.css. `headerIcon` is the 28 pt icon as base64 PNG (56 px); without it there is no header block.
    static func styles(headerIcon: String?) -> String {
        var css = #"""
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
        content: "Advanced browser settings for the Calendar Desk window. Calendar Desk's own settings: Calendar Desk menu > Settings & More… (⌘,)";
        position: fixed; top: 0; left: 0; right: 0; z-index: 100000; box-sizing: border-box;
        padding: 9px 16px; background: #fff3cd; color: #3d3200; font: 13px system-ui, sans-serif; text-align: center;
      }
      @media (prefers-color-scheme: dark) {
        body::before { background: #4a3f00; color: #fff3cd; }
      }
    }
    """#
        if let icon = headerIcon {
            // UNVERIFIED against the real page: the anchor selector is a candidate (no capture of Google's page exists yet).
            // Both rules use the same selector, so when it stops matching both fail together and Google's header shows unchanged.
            // The icon is a 28 px background (an image in `content` would draw at its own size, 56 px). The text takes the colour of
            // Google's own link (`inherit`), so it follows Google's theme, not the Mac's; the light logo reads on both backgrounds.
            css += "\n" + #"""
    /* Calendar Desk header: begin */
    @-moz-document domain("calendar.google.com") {
      header a:has(> img[src*="/calendar/images/dynamiclogo"]) > * { display: none !important; }
      header a:has(> img[src*="/calendar/images/dynamiclogo"])::before {
        content: "Calendar Desk";
        display: inline-block; box-sizing: border-box; padding-left: 36px; vertical-align: middle;
        background: url("data:image/png;base64,\#(icon)") left center / 28px 28px no-repeat;
        font: 500 22px/40px system-ui; color: inherit; max-width: 220px; white-space: nowrap; overflow: hidden;
      }
    }
    /* Calendar Desk header: end */
    """#
        }
        return css
    }
    /// Takes the browser's buttons out of the Calendar window (site information, tracking, extensions, the menu button, the list of
    /// tabs): what is left is the tab strip, so the window looks like an app. The tab keeps Google's favicon (the owner's choice,
    /// 2 Dec). Lives in the profile as chrome/userChrome.css.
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

    /// The icon as small PNGs for the tab (the light and the dark logo, 32 pt) and the page header (the light logo, 28 pt).
    struct Art {
        var tab: Data?
        var tabDark: Data?
        var header: Data?
        static func current() -> Art {
            _ = NSApplication.shared
            return Art(tab: Brand.png(dark: false, points: 32), tabDark: Brand.png(dark: true, points: 32), header: Brand.png(dark: false, points: 28))
        }
    }

    /// The stylesheet with the one changing part (the icon) taken out, to compare a file with what would be written today.
    private static func withoutIcon(_ css: String) -> String {
        css.replacingOccurrences(of: #"base64,[A-Za-z0-9+/=]*"#, with: "base64,", options: .regularExpression)
    }

    /// Puts the script and the icon into the Calendar app's profile. Writes a file only when its content differs (so a run
    /// that changes nothing leaves the files alone). Returns the names of the files it wrote.
    @discardableResult
    static func install(profile: URL, icns: Data, art: Art = .current()) throws -> [String] {
        let fm = FileManager.default
        let dir = folder(profile: profile)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var wrote: [String] = []
        let body = Data((script + "\n").utf8)
        let boot = dir.appendingPathComponent("boot.sys.mjs")
        if (try? Data(contentsOf: boot)) != body { try body.write(to: boot, options: .atomic); wrote.append("boot.sys.mjs") }
        wrote += try OfflinePage.install(profile: profile)
        let icon = dir.appendingPathComponent("dock-icon.icns")
        if (try? Data(contentsOf: icon)) != icns { try icns.write(to: icon, options: .atomic); wrote.append("dock-icon.icns") }
        // the settings page style (never over a file that is not ours) and the preference that lets Firefox read it
        if let png = art.tab {
            let tabIcon = profile.appendingPathComponent("chrome/tab-icon.png")
            try fm.createDirectory(at: tabIcon.deletingLastPathComponent(), withIntermediateDirectories: true)
            if (try? Data(contentsOf: tabIcon)) != png { try png.write(to: tabIcon, options: .atomic); wrote.append("tab-icon.png") }
        }
        if let png = art.tabDark {
            let tabIcon = profile.appendingPathComponent("chrome/tab-icon-dark.png")
            if (try? Data(contentsOf: tabIcon)) != png { try png.write(to: tabIcon, options: .atomic); wrote.append("tab-icon-dark.png") }
        }
        for (name, text) in [("userContent.css", styles(headerIcon: art.header?.base64EncodedString())), ("userChrome.css", chromeStyles)] {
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
        // the first-run notices of the engine stay off in a Calendar app set up by an earlier build too
        for p in CalendarSetup.prefs where p.key.hasPrefix("datareporting.") || p.key.hasPrefix("browser.shell.") || p.key.contains("aboutwelcome") || p.key.hasPrefix("trailhead.") {
            if !((try? String(contentsOf: userJS, encoding: .utf8)) ?? "").contains("\"\(p.key)\"") {
                try CalendarSetup.setPref(p.key, p.value, in: userJS); if !wrote.contains("user.js") { wrote.append("user.js") }
            }
        }
        return wrote
    }

    private static func fileExists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    /// True when the script is in place and the icon was written today.
    static func isCurrent(profile: URL, today: Date) -> Bool {
        let dir = folder(profile: profile)
        guard (try? Data(contentsOf: dir.appendingPathComponent("boot.sys.mjs"))) == Data((script + "\n").utf8),
              (try? Data(contentsOf: dir.appendingPathComponent("offline.sys.mjs"))) == Data((OfflinePage.module + "\n").utf8),
              (try? Data(contentsOf: dir.appendingPathComponent("offline.html"))) == Data((OfflinePage.page + "\n").utf8),
              let content = try? String(contentsOf: profile.appendingPathComponent("chrome/userContent.css"), encoding: .utf8),
              withoutIcon(content) == withoutIcon(styles(headerIcon: "") + "\n"),
              fileExists(profile.appendingPathComponent("chrome/tab-icon.png")),
              fileExists(profile.appendingPathComponent("chrome/tab-icon-dark.png")),
              (try? Data(contentsOf: profile.appendingPathComponent("chrome/userChrome.css"))) == Data((chromeStyles + "\n").utf8),
              let m = (try? FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent("dock-icon.icns").path))?[.modificationDate] as? Date
        else { return false }
        return m >= Calendar.current.startOfDay(for: today)
    }

    /// `CalendarDesk --menu-target-test`: the way the script's "Check for Updates…" item works, with real AppKit. The item's target is
    /// an NSMutableArray and its action addObject:, so a click is plain Cocoa (no JavaScript, no callback that AppKit cannot call).
    static func menuTargetSelfTest() -> [String] {
        _ = NSApplication.shared
        let yes = { (b: Bool) in b ? "yes" : "NO" }
        let array = NSMutableArray()
        let item = NSMenuItem(title: "Check for Updates…", action: NSSelectorFromString("addObject:"), keyEquivalent: "")
        item.target = array
        let menu = NSMenu(title: "test")
        menu.addItem(item)
        menu.update()
        var lines = ["the item is enabled (AppKit validates the target): \(yes(item.isEnabled))"]
        menu.performActionForItem(at: 0)
        lines.append("click lands in the array: \(yes(array.count == 1 && (array.firstObject as AnyObject) === item))")
        menu.performActionForItem(at: 0)
        lines.append("a second click adds a second entry: \(yes(array.count == 2))")
        array.removeAllObjects()
        lines.append("removeAllObjects empties it: \(yes(array.count == 0))")
        return lines
    }

    /// `CalendarDesk --dock-hook-test`: installs into a scratch profile and reports what was written (nothing of the real Mac is touched).
    static func selfTest() -> [String] {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("calendar-desk-dock-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        var out: [String] = []
        let a = Data("icon-A".utf8), b = Data("icon-B".utf8)
        let art = Art(tab: Data("tab-png".utf8), tabDark: Data("tab-dark-png".utf8), header: Data("header-png".utf8))   // stand-ins: the test draws nothing
        out.append("first install: " + ((try? install(profile: tmp, icns: a, art: art))?.joined(separator: ", ") ?? "failed"))
        out.append("same again: " + ((try? install(profile: tmp, icns: a, art: art))?.joined(separator: ", ")).map { $0.isEmpty ? "nothing written" : $0 }!)
        out.append("next day's icon: " + ((try? install(profile: tmp, icns: b, art: art))?.joined(separator: ", ") ?? "failed"))
        out.append("script is current: \(isCurrent(profile: tmp, today: Date()))")
        func tree(_ root: URL) -> String {
            let fm = FileManager.default
            let names = (fm.enumerator(atPath: root.path)?.allObjects as? [String] ?? []).filter { var d: ObjCBool = false; fm.fileExists(atPath: root.appendingPathComponent($0).path, isDirectory: &d); return !d.boolValue }
            return names.sorted().joined(separator: ", ")
        }
        out.append("files: " + tree(tmp))
        out.append("user.js sets the stylesheet preference: " + (((try? String(contentsOf: tmp.appendingPathComponent("user.js"), encoding: .utf8)) ?? "").contains("\"\(stylesPref)\", true") ? "yes" : "no"))
        // the header block: only inside calendar.google.com, between its two marker comments, and absent without an icon
        let css = (try? String(contentsOf: tmp.appendingPathComponent("chrome/userContent.css"), encoding: .utf8)) ?? ""
        if let b = css.range(of: "/* Calendar Desk header: begin */"), let e = css.range(of: "/* Calendar Desk header: end */") {
            let block = String(css[b.upperBound..<e.lowerBound])
            out.append("header block is one calendar.google.com rule only: " + (block.contains("@-moz-document domain(\"calendar.google.com\")") && !block.contains("about:preferences") && !css[..<b.lowerBound].contains("calendar.google.com") ? "yes" : "no"))
        } else { out.append("header block: missing") }
        out.append("no icon, no header block: " + (!styles(headerIcon: nil).contains("calendar.google.com") ? "yes" : "no"))
        // a profile that already has a style file of its own: it is left alone
        let other = FileManager.default.temporaryDirectory.appendingPathComponent("calendar-desk-dock-test-other-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: other) }
        try? FileManager.default.createDirectory(at: other.appendingPathComponent("chrome"), withIntermediateDirectories: true)
        try? "body { color: red }\n".write(to: other.appendingPathComponent("chrome/userContent.css"), atomically: true, encoding: .utf8)
        _ = try? install(profile: other, icns: a, art: art)
        out.append("a style file that is not ours stays: " + (((try? String(contentsOf: other.appendingPathComponent("chrome/userContent.css"), encoding: .utf8)) ?? "") == "body { color: red }\n" ? "yes" : "no"))
        out.append("not ours, so the profile is not current: \(!isCurrent(profile: other, today: Date()))")
        return out
    }
}

/// A JSON/JS string literal of `s` (for the boot script).
func jsonString(_ s: String) -> String {
    (try? JSONSerialization.data(withJSONObject: [s], options: []))
        .flatMap { String(data: $0, encoding: .utf8) }.map { String($0.dropFirst().dropLast()) } ?? "\"\(s)\""
}

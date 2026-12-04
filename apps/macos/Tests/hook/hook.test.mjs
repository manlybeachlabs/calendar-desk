// Tests of the script that Calendar Desk puts inside the Calendar app (CalendarDesk --dock-hook-script).
// It is Firefox chrome code, so it cannot run here as it is: it is loaded with small stand-ins for what Firefox gives it
// (Services, a menu tree, tabs) and its own functions are called. No Firefox, no window, nothing of this Mac is touched.
//   node Tests/hook/hook.test.mjs [path to the CalendarDesk program]
// Prints one line per check ("ok ..." or "FAILED ...") and exits 1 if any failed.
import { execFileSync } from "node:child_process";

const bin = process.argv[2] || ".build/release/CalendarDesk";
import { readFileSync } from "node:fs";
// HOOK_SOURCE=<file> tests another copy of the script (used to prove that a changed rule makes a check fail)
const source = process.env.HOOK_SOURCE ? readFileSync(process.env.HOOK_SOURCE, "utf8") : execFileSync(bin, ["--dock-hook-script"], { encoding: "utf8" });
let failed = 0;
const check = (name, ok, detail = "") => { console.log((ok ? "ok       " : "FAILED   ") + name + (ok ? "" : "  " + detail)); if (!ok) failed++; };

// ---- stand-ins -------------------------------------------------------------------------------------------------
class El {
  constructor(localName, id = "", children = []) { this.localName = localName; this.id = id; this.hidden = false; this.children = []; this.attrs = {}; this.listeners = {}; children.forEach((c) => this.add(c)); }
  add(c) { c.parent = this; this.children.push(c); return c; }
  appendChild(c) { return this.add(c); }
  insertBefore(c, ref) { c.parent = this; this.children.splice(Math.max(0, this.children.indexOf(ref)), 0, c); return c; }
  remove() { if (this.parent) this.parent.children = this.parent.children.filter((c) => c !== this); }
  setAttribute(k, v) { this.attrs[k] = v; } getAttribute(k) { return this.attrs[k] ?? null; } removeAttribute(k) { delete this.attrs[k]; }
  addEventListener(t, f) { (this.listeners[t] ||= []).push(f); }
  querySelector(name) { for (const c of this.children) { if (c.localName === name) return c; const r = c.querySelector(name); if (r) return r; } return null; }
  find(id) { if (this.id === id) return this; for (const c of this.children) { const r = c.find(id); if (r) return r; } return null; }
}
const observers = [];
class FakeMutationObserver { constructor(cb) { this.cb = cb; observers.push(this); } observe() {} }
const item = (id, sep = false) => new El(sep ? "menuseparator" : "menuitem", id);
function fakeDocument(root) {
  const d = {
    documentURI: "chrome://browser/content/browser.xhtml", documentElement: new El("window"),
    defaultView: { MutationObserver: FakeMutationObserver },
    getElementById: (id) => root.find(id) || d.documentElement.find(id), createXULElement: (n) => new El(n),
  };
  return d;
}
function menuBar() {   // the parts of Firefox's menu bar that the script touches, with a few extra items in each menu
  const menu = (id, ...items) => new El("menu", id, [new El("menupopup", id + "-popup", items)]);
  return new El("menubar", "main-menubar", [
    menu("file-menu", item("menu_newNavigatorTab"), item("menu_newNavigator"), item("", true), item("menu_newPrivateWindow"), item("menu_openFile"), item("", true), item("menu_close"), item("menu_closeWindow"), item("menu_print"), item("goOfflineMenuitem")),
    menu("view-menu", item("viewToolbarsMenu"), item("", true), item("viewFullZoomMenu"), item("pageStyleMenu"), item("", true), item("enterFullScreenItem")),
    menu("history-menu", item("menu_showAllHistory")), menu("bookmarksMenu", item("bookmarksShowAll")), menu("profiles-menu", item("menu_newProfile")),
    menu("tools-menu", item("menu_openDownloads"), item("menu_openAddons"), item("sync-setup"), item("menu_pageInfo")),
    menu("helpMenu", item("menu_openHelp"), item("help_reportBrokenSite")),
    new El("menu", "mac-application-menu-items", [item("menu_settings"), item("menu_preferences"), item("menu_setAsDefault"), item("menu_referralsPage"), item("menu_mac_touch_bar"), item("menu_mac_hide_app"), item("aboutName"), item("openFileKb"), item("key_privatebrowsing"), item("key_sanitize"), ...["key_openAddons", "key_toggleToolbox", "key_viewSource", "key_browserConsole", "key_screenshot", "key_toggleReaderMode", "key_responsiveDesignMode"].map((k) => item(k))]),
    item("menu_FileQuitItem"),
  ]);
}
const visible = (el) => el.querySelector("menupopup").children.filter((c) => !c.hidden).map((c) => (c.localName === "menuseparator" ? "-" : c.id));

const launched = [], timers = [], registered = [], navWindows = [];
const Services = {
  ww: { registerNotification: (o) => registered.push(o) }, obs: { addObserver: (o, t) => registered.push({ topic: t, obs: o }) },
  wm: { getEnumerator: () => navWindows }, appShell: { hiddenDOMWindow: { document: null } },
  dirsvc: { get: () => ({ path: "/profile" }) },
};
const Cc = { "@mozilla.org/file/local;1": { createInstance: () => ({ initWithPath(p) { this.path = p; } }) },
  "@mozilla.org/process/util;1": { createInstance: () => ({ init(f) { this.file = f; }, runAsync(args, n, observer) { launched.push({ file: this.file.path, args, n, observer, proc: this }); } }) } };
let fakeTabState = () => { throw new Error("no session data"); };   // what SessionStore.getTabState answers (set by the tab checks)
const ChromeUtils = { importESModule: () => ({ setInterval: (f, ms) => timers.push({ f, ms }), setTimeout: (f, ms) => { timers.push({ f, ms, once: true }); return 0; }, SessionStore: { getTabState: (t) => fakeTabState(t), getCustomTabValue: (t, k) => (t.custom && t.custom[k]) || "", setCustomTabValue: (t, k, v) => { (t.custom ||= {})[k] = v; } } }) };
const api = new Function("ChromeUtils", "Services", "PathUtils", "IOUtils", "Cc", "Ci", source + "\nreturn { trim, hideMenu, tweak, guardPreferences, dockMenu, settingsOpenArgs, updatesOpenArgs, openUpdates, calendarDeskArgs, openSettings, startCalendarDesk, quitArgs, quitCalendarDesk, startTimers, fixAppMenu, calendarTabsToClose, oneCalendarTab, brandWindow, windowTitleFor, tabLabelFor, signInInsteadOf, ourAbout, closeFirefoxAbout };")(
  ChromeUtils, Services, { join: (...p) => p.join("/") }, { stat: async () => ({ lastModified: 1 }) }, Cc, { nsIFile: {} });

// ---- checks ------------------------------------------------------------------------------------------------------
check("the script loads and registers for new windows and for the end of start-up", registered.some((r) => r.observe && !r.topic) && registered.some((r) => r.topic === "browser-delayed-startup-finished"));
check("no timer runs before the window is up (the menu bar does not exist yet)", !timers.some((t) => t.ms === 5000 || t.ms === 250));
api.startTimers(); api.startTimers();
check("then the icon and the application menu are looked at on timers (5 s and 0.25 s), started once", timers.filter((t) => t.ms === 5000).length === 1 && timers.filter((t) => t.ms === 250).length === 1);
check("looking at the application menu with no Cocoa available does nothing and does not fail", (() => { try { api.fixAppMenu(); return true; } catch (_) { return false; } })());

// -n: a plain `open` of a running Calendar Desk passes no arguments and only "reopens" it (the owner saw ⌘, reload the Calendar window)
// Signed out, Google sends calendar.google.com to its Workspace sales page: the window goes to Google's sign-in for Calendar instead
check("the Workspace sales page for Calendar becomes Google's sign-in for Calendar", /^https:\/\/accounts\.google\.com\/ServiceLogin\?service=cl&continue=https%3A%2F%2Fcalendar\.google\.com/.test(String(api.signInInsteadOf("https://workspace.google.com/intl/en-US/products/calendar/"))));
check("other pages are left alone (the calendar, Meet, other Workspace pages)", [api.signInInsteadOf("https://calendar.google.com/calendar/u/0/r"), api.signInInsteadOf("https://meet.google.com/abc"), api.signInInsteadOf("https://workspace.google.com/pricing")].every((x) => x === null));
check("Calendar Desk's settings are opened by starting a new copy with --show-settings (-n; it hands over to the running one and quits)", JSON.stringify(api.settingsOpenArgs()) === JSON.stringify(["-n", "-b", "com.manlybeachlabs.calendar", "--args", "--show-settings"]));
api.openSettings();
check("openSettings runs /usr/bin/open with those arguments", launched.length === 1 && launched[0].file === "/usr/bin/open" && JSON.stringify(launched[0].args) === JSON.stringify(api.settingsOpenArgs()), JSON.stringify(launched));
check("the script has the Check for Updates… label (under About Calendar Desk in the application menu)", source.includes('const UPDATES = "Check for Updates…";') && source.includes("fixAppMenu"));
check("Check for Updates… starts a new copy with --check-for-updates (-n; it hands over to the running one and quits)", JSON.stringify(api.updatesOpenArgs()) === JSON.stringify(["-n", "-b", "com.manlybeachlabs.calendar", "--args", "--check-for-updates"]));
{ const n = launched.length; api.openUpdates();
  check("openUpdates runs /usr/bin/open with those arguments", launched.length === n + 1 && launched[n].file === "/usr/bin/open" && JSON.stringify(launched[n].args) === JSON.stringify(api.updatesOpenArgs())); launched.splice(n, 1); }
{ // the menu bar program is gone: Settings & More… opens the removal steps on GitHub instead of doing nothing
  const url = "https://github.com/manlybeachlabs/calendar-desk/blob/main/docs/install.md#uninstall";
  const n = launched.length;
  launched[0].proc.exitValue = 0; launched[0].observer?.observe(null, "process-finished");
  check("when `open` of the menu bar program succeeds, nothing more is opened", launched.length === n);
  launched[0].proc.exitValue = 1; launched[0].observer?.observe(null, "process-finished");
  check("when it fails (no such program), the removal steps on GitHub are opened with /usr/bin/open", launched.length === n + 1 && launched[n].file === "/usr/bin/open" && JSON.stringify(launched[n].args) === JSON.stringify([url]), JSON.stringify(launched[n]));
  launched.splice(n, 1);
  const quit = launched.length; api.quitCalendarDesk();
  launched[quit].proc.exitValue = 1; check("the quit request has no fallback (nothing is opened when it fails)", launched[quit].observer === undefined); launched.splice(quit, 1);
}
api.startCalendarDesk();
check("the Calendar window starts the menu bar program in the background (no window of its own, not in front)", launched.length === 2 && JSON.stringify(launched[1].args) === JSON.stringify(["-g", "-b", "com.manlybeachlabs.calendar", "--args", "--background"]), JSON.stringify(launched[1]));
check("quit asks the menu bar part to quit (when the window app's quit is granted)", registered.some((r) => r.topic === "quit-application-granted"));
{
  const n = launched.length; api.quitCalendarDesk();
  check("the quit request is: open -g -n -b <menu bar app> --args --quit (a short-lived copy quits the running one, nothing is shown)", launched.length === n + 1 && launched[n].file === "/usr/bin/open" && JSON.stringify(launched[n].args) === JSON.stringify(["-g", "-n", "-b", "com.manlybeachlabs.calendar", "--args", "--quit"]), JSON.stringify(launched[n]));
  launched.splice(n, 1);
}

{ // trim: only the listed items stay, separators only between two visible items
  const bar = menuBar(); const d = fakeDocument(bar);
  api.trim(d, "file-menu", ["menu_newNavigatorTab", "menu_newNavigator", "menu_close", "menu_closeWindow", "menu_print"]);
  const v = visible(bar.find("file-menu"));
  check("File keeps New Tab, New Window, Close Tab, Close Window, Print", JSON.stringify(v.filter((x) => x !== "-")) === JSON.stringify(["menu_newNavigatorTab", "menu_newNavigator", "menu_close", "menu_closeWindow", "menu_print"]), JSON.stringify(v));
  check("File shows no separator at an end or two in a row", v[0] !== "-" && v[v.length - 1] !== "-" && !v.join(",").includes("-,-"), JSON.stringify(v));
  api.trim(d, "tools-menu", ["menu_openDownloads", "menu_pageInfo"]);
  check("Tools loses Extensions and Sign In (Sync)", JSON.stringify(visible(bar.find("tools-menu"))) === JSON.stringify(["menu_openDownloads", "menu_pageInfo"]), JSON.stringify(visible(bar.find("tools-menu"))));
  // Firefox shows an item again when a menu opens: the watcher hides it again
  bar.find("sync-setup").hidden = false; observers.forEach((o) => o.cb());
  check("an item that Firefox shows again is hidden again", bar.find("sync-setup").hidden === true);
}
{ // hideMenu
  const bar = menuBar(); const d = fakeDocument(bar);
  api.hideMenu(d, "history-menu"); api.hideMenu(d, "helpMenu"); api.hideMenu(d, "no-such-menu");
  check("History and Help are hidden; a menu that does not exist is ignored", bar.find("history-menu").hidden && bar.find("helpMenu").hidden);
  bar.find("history-menu").hidden = false; observers.forEach((o) => o.cb());
  check("a hidden menu that Firefox shows again is hidden again", bar.find("history-menu").hidden === true);
}
{ // tweak: the whole window
  const bar = menuBar(); const d = fakeDocument(bar); d.documentElement.add(bar);
  const win = { document: d, addEventListener() {}, openPreferences() { win.opened = (win.opened || 0) + 1; } };
  api.tweak(win);
  check("the application menu's Settings is 'Settings & More…'", bar.find("menu_settings").getAttribute("label") === "Settings & More…" && bar.find("menu_preferences").getAttribute("label") === "Settings & More…");
  check("the application menu has 'About Calendar Desk', 'Hide Calendar Desk' and 'Quit Calendar Desk'", bar.find("aboutName").getAttribute("label") === "About Calendar Desk" && bar.find("menu_mac_hide_app").getAttribute("label") === "Hide Calendar Desk" && bar.find("menu_FileQuitItem").getAttribute("label") === "Quit Calendar Desk");
  check("Set as Default Browser, Share Firefox and Touch Bar are removed", ["menu_setAsDefault", "menu_referralsPage", "menu_mac_touch_bar"].every((id) => !bar.find(id)));
  check("the shortcuts of the hidden menus are disabled (an id that is not there is ignored)", ["openFileKb", "key_privatebrowsing", "key_sanitize"].every((id) => bar.find(id).getAttribute("disabled") === "true"));
  check("the shortcuts of the items trimmed from Tools and View are disabled too (Add-ons, developer tools, source, console, screenshots, reader)", ["key_openAddons", "key_toggleToolbox", "key_viewSource", "key_browserConsole", "key_screenshot", "key_toggleReaderMode", "key_responsiveDesignMode"].every((id) => bar.find(id).getAttribute("disabled") === "true"));
  check("History, Bookmarks, Profiles and Help are hidden", ["history-menu", "bookmarksMenu", "profiles-menu", "helpMenu"].every((id) => bar.find(id).hidden));
  check("Tools gets 'Advanced Browser Settings…' (the only way to Firefox's own settings)", visible(bar.find("tools-menu")).includes("calendar-desk-browser-settings") && bar.find("calendar-desk-browser-settings").getAttribute("label") === "Advanced Browser Settings…");
  check("Tools keeps exactly Downloads, Page Info and the advanced item", JSON.stringify(visible(bar.find("tools-menu")).filter((x) => x !== "-")) === JSON.stringify(["menu_openDownloads", "menu_pageInfo", "calendar-desk-browser-settings"]), JSON.stringify(visible(bar.find("tools-menu"))));
  check("View keeps Zoom and Full Screen only", JSON.stringify(visible(bar.find("view-menu")).filter((x) => x !== "-")) === JSON.stringify(["viewFullZoomMenu", "enterFullScreenItem"]), JSON.stringify(visible(bar.find("view-menu"))));
  const before = JSON.stringify(visible(bar.find("tools-menu")));
  api.tweak(win);
  check("tweaking the same window twice changes nothing more", JSON.stringify(visible(bar.find("tools-menu"))) === before);
}
{ // guardPreferences: Firefox's settings page opens only from the advanced item
  const closed = []; let listener = null;
  const gb = { addTabsProgressListener: (l) => { listener = l; }, getTabForBrowser: (b) => b.tab, removeTab: (t) => closed.push(t.name) };
  const win = { gBrowser: gb, openPreferences() { win.openedPrefs = true; } };
  api.guardPreferences(win);
  const tabs = {}; const open = (name, url) => { const browser = { tab: (tabs[name] ||= { name }) }; listener.onLocationChange(browser, { isTopLevel: true }, null, { spec: url }); };
  open("t1", "about:preferences#webApps");
  check("a settings tab that nobody asked for through the advanced item is closed", closed.join() === "t1", closed.join());
  const launchedBefore = launched.length;
  open("t1b", "about:preferences"); // the same kind of request again
  check("each such request opens Calendar Desk's Settings", launched.length === launchedBefore + 1 && closed.join() === "t1,t1b", closed.join());
  win.calendarDeskAdvancedSettings();
  check("the advanced item asks the window to open the settings page", win.openedPrefs === true);
  open("t2", "about:preferences#privacy");
  check("the tab opened by the advanced item stays", !closed.includes("t2"));
  open("t2", "about:preferences#appearance");
  check("moving around inside that tab does not close it", !closed.includes("t2"));
  open("t3", "about:preferences");
  check("a second settings tab, not asked for, is closed again", closed.includes("t3"));
  open("t4", "https://calendar.google.com/");
  check("other pages are never touched", !closed.includes("t4"));
  gb.tabs = [{}, {}]; open("t5", "about:addons");
  check("Mozilla's add-ons page (about:addons) is closed at once and never opens Calendar Desk's Settings", closed.includes("t5") && !closed.includes("t4"));
  gb.tabs = [{}]; open("t6", "about:addons");
  check("about:addons in the only tab is left (closing it would close the window)", !closed.includes("t6"));
}
{ // the Dock menu
  const hidden = new El("window"); const dockMenu = new El("menupopup", "menu_mac_dockmenu", [item("macDockMenuNewWindow"), item("macDockMenuNewPrivateWindow")]); hidden.add(dockMenu);
  Services.appShell.hiddenDOMWindow.document = { getElementById: (id) => hidden.find(id), createXULElement: (n) => new El(n) };
  api.dockMenu(); api.dockMenu();
  check("the Dock menu gets 'Settings & More…' first, once", dockMenu.children[0].id === "calendar-desk-dock-settings" && dockMenu.children.filter((c) => c.id === "calendar-desk-dock-settings").length === 1);
  check("the Dock menu item is named 'Settings & More…'", dockMenu.children[0].getAttribute("label") === "Settings & More…");
  check("the Dock menu loses 'New Private Window'", dockMenu.find("macDockMenuNewPrivateWindow").hidden === true);
}
{ // the About item and the Settings item open Calendar Desk's Settings & More
  const bar = menuBar(); const d = fakeDocument(bar); d.documentElement.add(bar);
  const handlers = []; const win = { document: d, addEventListener: (t, f) => { if (t === "command") handlers.push(f); } };
  api.tweak(win); const n = launched.length;
  let stopped = 0; handlers.forEach((h) => h({ target: { id: "aboutName" }, stopImmediatePropagation() { stopped++; }, preventDefault() {} }));
  check("the About item opens Settings & More (Firefox's About window does not open)", launched.length === n + 1 && stopped === 1 && JSON.stringify(launched[n].args) === JSON.stringify(api.settingsOpenArgs()));
  // the owner saw Firefox's About window from the application menu: Firefox's menu code calls openAboutDialog itself
  let firefoxAbout = 0; win.openAboutDialog = () => { firefoxAbout++; }; win.calendarDeskAbout = false;
  api.ourAbout(win); const m = launched.length; win.openAboutDialog();
  check("the window's openAboutDialog (what the application menu's About calls) opens Settings & More, never Firefox's About", firefoxAbout === 0 && launched.length === m + 1 && JSON.stringify(launched[m].args) === JSON.stringify(api.settingsOpenArgs()));
  const fresh = { document: fakeDocument(menuBar()), addEventListener() {}, openAboutDialog: () => { firefoxAbout++; } }; fresh.document.documentElement.add(menuBar());
  api.tweak(fresh); const k = launched.length; fresh.openAboutDialog();
  check("tweak replaces openAboutDialog in each window", firefoxAbout === 0 && launched.length === k + 1);
  const hiddenWin = Services.appShell.hiddenDOMWindow; hiddenWin.openAboutDialog = () => { firefoxAbout++; }; hiddenWin.calendarDeskAbout = false;
  api.dockMenu(); const h = launched.length; hiddenWin.openAboutDialog();
  check("the hidden window's openAboutDialog (the menu while no window is open) opens Settings & More too", firefoxAbout === 0 && launched.length === h + 1);
  let closedAbout = 0; const aboutWin = { document: { documentURI: "chrome://browser/content/aboutDialog.xhtml" }, close() { closedAbout++; } };
  const a = launched.length; const r = api.closeFirefoxAbout(aboutWin);
  check("a Firefox About window that opens anyway is closed at once and Settings & More opens", r === true && closedAbout === 1 && launched.length === a + 1);
  check("other windows are not closed", api.closeFirefoxAbout({ document: d, close() { closedAbout++; } }) === false && closedAbout === 1);
}
{ // names
  const t = api.tabLabelFor, w = api.windowTitleFor, cal = "https://calendar.google.com/calendar/u/0/r/week";
  check("tab label, personal account", t(cal, "Google Calendar - Week of November 30, 2026") === "Week of November 30, 2026", t(cal, "Google Calendar - Week of November 30, 2026"));
  check("tab label, Workspace account", t(cal, "Acme Ltd - Calendar - Week of November 30, 2026") === "Week of November 30, 2026", t(cal, "Acme Ltd - Calendar - Week of November 30, 2026"));
  check("tab label, event page", t("https://calendar.google.com/calendar/u/0/r/eventedit", "Calendar - Event details") === "Event details");
  check("tab label, settings page", t("https://calendar.google.com/calendar/u/0/r/settings", "Google Calendar - Settings") === "Settings");
  check("tab label with nothing to match is 'Calendar'", t(cal, "Loading") === "Calendar" && t(cal, "") === "Calendar");
  check("tab label of the sign-in page is unchanged", t("https://accounts.google.com/signin", "Sign in - Google Accounts") === "Sign in - Google Accounts");
  check("tab label of a Meet tab is unchanged", t("https://meet.google.com/abc-defg-hij", "Meet - abc-defg-hij") === "Meet - abc-defg-hij");
  check("window title on calendar.google.com is 'Calendar Desk'", w(cal, "Acme Ltd - Calendar - Week of November 30, 2026") === "Calendar Desk");
  check("window title elsewhere is '<page title> — Calendar Desk'", w("https://meet.google.com/abc", "Meet – abc") === "Meet – abc — Calendar Desk" && w("https://meet.google.com/abc", "") === "Calendar Desk");
}
{ // brandWindow: the Firefox functions are wrapped, and a missing one is left alone
  const tab = { linkedBrowser: { currentURI: { spec: "https://calendar.google.com/" }, contentTitle: "Google Calendar - Week of November 30, 2026" }, attrs: {}, getAttribute(k) { return this.attrs[k] ?? null; }, setAttribute(k, v) { this.attrs[k] = v; } };
  const listeners = {}; let titlebar = 0;
  const gb = { tabs: [tab], tabContainer: { addEventListener: (t, f) => { listeners[t] = f; } }, addTabsProgressListener() {}, getWindowTitleForBrowser: () => "Google Calendar", updateTitlebar() { titlebar++; } };
  const win = { gBrowser: gb, addEventListener() {} };
  api.brandWindow(win);
  check("the tab is labelled with the week", tab.attrs.label === "Week of November 30, 2026", JSON.stringify(tab.attrs));
  check("the window title of the calendar tab is 'Calendar Desk' and the title bar is refreshed", gb.getWindowTitleForBrowser(tab.linkedBrowser) === "Calendar Desk" && titlebar > 0);
  tab.linkedBrowser.contentTitle = "Acme - Calendar - Week of December 7, 2026"; listeners.TabAttrModified({ target: tab });
  check("a new title relabels the tab on TabAttrModified", tab.attrs.label === "Week of December 7, 2026");
  const bare = { gBrowser: { tabs: [], addTabsProgressListener() {} }, addEventListener() {} };
  check("with no title function and no tab strip nothing fails (Google's own title stays)", (() => { try { api.brandWindow(bare); return bare.gBrowser.getWindowTitleForBrowser === undefined; } catch (_) { return false; } })());
}
{ // the set-up's windowless first start (CALENDAR_DESK_PREPARE): its quit and its start leave the menu bar part alone
  const load = (env) => {
    const reg = [], opened = [], tm = [];
    const S = { ww: { registerNotification() {} }, obs: { addObserver: (o, t) => reg.push({ o, t }) }, wm: { getEnumerator: () => [] },
      appShell: { hiddenDOMWindow: { document: null } }, dirsvc: { get: () => ({ path: "/profile" }) }, env };
    const C = { "@mozilla.org/file/local;1": { createInstance: () => ({ initWithPath(p) { this.path = p; } }) },
      "@mozilla.org/process/util;1": { createInstance: () => ({ init() {}, runAsync(args) { opened.push(args); } }) } };
    const CU = { importESModule: () => ({ setInterval() {}, setTimeout: (f) => { tm.push(f); return 0; } }) };
    new Function("ChromeUtils", "Services", "PathUtils", "IOUtils", "Cc", "Ci", source)(CU, S, { join: (...p) => p.join("/") }, { stat: async () => ({ lastModified: 1 }) }, C, { nsIFile: {} });
    const fire = (topic) => reg.filter((r) => r.t === topic).forEach((r) => r.o.observe({ document: null }));
    fire("browser-delayed-startup-finished"); tm.splice(0).forEach((f) => { try { f(); } catch (_) {} }); fire("quit-application-granted");
    return opened.map((a) => a.join(" "));
  };
  const normal = load({ exists: () => false });
  check("a normal start starts the menu bar part and its quit quits it", normal.some((a) => a.includes("--background")) && normal.some((a) => a.includes("--quit")), JSON.stringify(normal));
  const prep = load({ exists: (k) => k === "CALENDAR_DESK_PREPARE" });
  check("the set-up's windowless start neither starts nor quits the menu bar part", !prep.some((a) => a.includes("--background") || a.includes("--quit")), JSON.stringify(prep));
}

// ---- the native application menu: "Check for Updates…" under About, through a fake Cocoa (js-ctypes) ---------------------------
// AppKit cannot call a js-ctypes callback (no JavaScript runs when it dispatches a click: Firefox crashes), so the item's target is
// a plain NSMutableArray and its action addObject:; the script reads the array on its own timer.
check("the script has no js-ctypes callback (AppKit cannot call a js-ctypes callback: it crashes Firefox)", !["FunctionType", "objc_allocateClassPair", "class_addMethod", "class_replaceMethod"].some((w) => source.includes(w)));
{
  const NULLP = { isNull: () => true }, ptr = (o) => Object.assign(o, { isNull: () => false });
  const mkItem = (title, keq = "", mask = 0, action = "") => ptr({ kind: "item", title, keq, mask, action, hidden: false, target: null });
  const sub = ptr({ kind: "menu", items: [mkItem("About Firefox"), mkItem("Settings…", ",", 0x100000), mkItem("Hide Firefox"), mkItem("Quit Firefox")] });
  const appItem = ptr({ kind: "item", submenu: sub });
  const mainMenu = ptr({ kind: "menu", items: [appItem] });
  const app = ptr({ kind: "app" });
  const classes = {}, arrays = [];
  const str = (x) => ptr({ str: x });
  const send = (recv, selName, ...a) => {
    switch (selName) {
      case "stringWithUTF8String:": return str(a[0]);
      case "UTF8String": return { readString: () => recv.str };
      case "sharedApplication": return app;
      case "mainMenu": return mainMenu;
      case "numberOfItems": case "count": return recv.items.length;
      case "itemAtIndex:": return recv.items[a[0]] || NULLP;
      case "submenu": return recv.submenu;
      case "title": return str(recv.title);
      case "keyEquivalent": return str(recv.keq);
      case "keyEquivalentModifierMask": return recv.mask;
      case "isHidden": return recv.hidden ? 1 : 0;
      case "setHidden:": recv.hidden = !!a[0]; return;
      case "setTitle:": recv.title = a[0].str; return;
      case "alloc": return ptr({ kind: "alloc", cls: recv });
      case "init":
        if (recv.cls && recv.cls.name === "NSMutableArray") { const arr = ptr({ kind: "array", items: [] }); arrays.push(arr); return arr; }
        return recv;
      case "addObject:": recv.items.push(a[0]); return;           // what AppKit does when the item is clicked
      case "removeAllObjects": recv.items.length = 0; return;
      case "initWithTitle:action:keyEquivalent:": return mkItem(a[0].str, a[2].str, 0, a[1]);
      case "setTarget:": recv.target = a[0]; return;
      case "insertItem:atIndex:": recv.items.splice(a[1], 0, a[0]); return;
      default: throw new Error("unexpected selector " + selName);
    }
  };
  const lib = { declare: (name) => {
    switch (name) {
      case "objc_getClass": return (n) => (classes[n] || (["NSApplication", "NSString", "NSMenuItem", "NSMutableArray", "NSImage"].includes(n) ? (classes[n] = ptr({ name: n })) : NULLP));
      case "sel_registerName": return (n) => n;
      case "objc_msgSend": return send;
      default: return () => NULLP;
    }
  } };
  const fakeCtypes = { default_abi: 0, voidptr_t: "P", char: { ptr: "cp" }, int8_t: "i8", long: "l", size_t: "sz", void_t: "v", int32_t: "i32", uint32_t: "u32", int: "i", open: () => lib };
  const cocoaApi = new Function("ChromeUtils", "Services", "PathUtils", "IOUtils", "Cc", "Ci", "ctypes", source + "\nreturn { fixAppMenu };")(
    ChromeUtils, Services, { join: (...p) => p.join("/") }, { stat: async () => ({ lastModified: 1 }) }, Cc, { nsIFile: {} }, fakeCtypes);
  const titles = () => sub.items.map((i) => i.title);
  const updatesArgs = JSON.stringify(["-n", "-b", "com.manlybeachlabs.calendar", "--args", "--check-for-updates"]);
  const requests = () => launched.filter((l) => JSON.stringify(l.args) === updatesArgs).length;
  cocoaApi.fixAppMenu();
  check("the application menu gets Check for Updates… right under About Calendar Desk", JSON.stringify(titles()) === JSON.stringify(["About Calendar Desk", "Check for Updates…", "Settings & More…", "Hide Calendar Desk", "Quit Calendar Desk"]), JSON.stringify(titles()));
  const made = sub.items[1];
  check("the new item has no key equivalent, the action addObject: and the one array as its target", made.keq === "" && made.action === "addObject:" && arrays.length === 1 && made.target === arrays[0], JSON.stringify([made.keq, made.action, arrays.length]));
  const array = arrays[0], before = requests();
  array.items.push(made);   // a click: AppKit runs [array addObject:item]
  cocoaApi.fixAppMenu();
  check("a click (the item in the array) then one pass runs open with --check-for-updates exactly once and empties the array", requests() === before + 1 && array.items.length === 0, requests() + " " + array.items.length);
  array.items.push(made, made); cocoaApi.fixAppMenu();
  check("two queued clicks give one request", requests() === before + 2 && array.items.length === 0, String(requests()));
  cocoaApi.fixAppMenu(); cocoaApi.fixAppMenu();
  check("a pass with an empty array opens nothing", requests() === before + 2);
  check("later passes never add a second item", titles().filter((t) => t === "Check for Updates…").length === 1 && sub.items.length === 5, JSON.stringify(titles()));
  sub.items.splice(1, 1); cocoaApi.fixAppMenu();
  check("when Firefox rebuilds the menu the item comes back once, with the same target array (only one array ever made)", JSON.stringify(titles().slice(0, 3)) === JSON.stringify(["About Calendar Desk", "Check for Updates…", "Settings & More…"]) && arrays.length === 1 && sub.items[1].target === array);
  array.items.push(sub.items[1]); mainMenu.items.length = 0; cocoaApi.fixAppMenu();
  check("a click is answered even when the menu cannot be found (the array is read before the menu)", requests() === before + 3 && array.items.length === 0);
}

// ---- one calendar tab: the extra copies of the start page are closed while a window starts ---------------------------------------
{
  const close = (list) => api.calendarTabsToClose(list.map(([url, selected, fresh = true]) => ({ url, selected: !!selected, fresh })));   // fresh: new at this start (default: yes)
  const c = "https://calendar.google.com/calendar/u/";
  const start = c + "0/r", week = c + "0/r/week/2026/12/1", week8 = c + "0/r/week/2026/12/8", month = c + "0/r/month/2026/12/1";
  const seven = Array.from({ length: 7 }, (_, i) => [start, i === 6]);
  check("7 identical start-page tabs, the last selected: 0..5 close, the selected one stays", JSON.stringify(close(seven)) === "[0,1,2,3,4,5]", JSON.stringify(close(seven)));
  check("a restored week tab and a new start tab (selected): the start tab is closed", JSON.stringify(close([[week, false], [start, true]])) === "[1]", JSON.stringify(close([[week, false], [start, true]])));
  check("a Month tab, a week tab of another week and the start tab: only the start tab is closed", JSON.stringify(close([[month, false], [week8, true], [start, false]])) === "[2]", JSON.stringify(close([[month, false], [week8, true], [start, false]])));
  check("two identical week tabs: one is closed (the selected stays)", JSON.stringify(close([[week, false], [week, true]])) === "[0]");
  check("two different weeks are both kept (the person opened them)", close([[week, true], [week8, false]]).length === 0);
  check("a trailing slash, a query and a hash do not make a page different", JSON.stringify(close([[week + "/", false], [week + "?foo=1#x", true]])) === "[0]");
  check("two accounts, each with its start tab: none closed", close([[start, true], [c + "1/r", false]]).length === 0);
  check("a start tab of account 1 is not closed because account 0 has a week tab", close([[week, true], [c + "1/r", false]]).length === 0);
  const mixed = [[start, false], [c + "0/r/eventedit/abc", false], [start, true], ["https://meet.google.com/abc-defg-hij", false], ["https://docs.google.com/document/d/1/edit", false], [c + "0/r/settings", false], [start, false]];
  check("an event tab, Meet, Docs and settings next to 3 start tabs: only 2 start tabs are closed", JSON.stringify(close(mixed)) === "[0,6]", JSON.stringify(close(mixed)));
  check("a single tab: nothing closed", close([[start, true]]).length === 0 && close([]).length === 0);
  check("the selected tab is not a calendar view: the first of the copies stays", JSON.stringify(close([[start, false], [start, false], ["https://meet.google.com/x", true]])) === "[1]");
  check("a path without /u/ is account 0 and the authuser parameter counts", close([["https://calendar.google.com/calendar/r/week/2026/12/1", false], [start, true]]).length === 1 && close([["https://calendar.google.com/calendar/r?authuser=1", true], [start, false]]).length === 0);
  const signIn = "https://accounts.google.com/ServiceLogin?service=cl&continue=https%3A%2F%2Fcalendar.google.com%2Fcalendar%2Fu%2F0%2Fr&followup=https%3A%2F%2Fcalendar.google.com%2Fcalendar%2Fu%2F0%2Fr";
  check("Google's sign-in pages are never closed, not even identical ones (the sign-in page is never changed)", close([[signIn, false], [signIn + "#a", false], [signIn, true]]).length === 0);
  check("a Google sign-in that does not lead to Calendar is left alone", close([["https://accounts.google.com/signin/v2", false], ["https://accounts.google.com/signin/v2", false]]).length === 0);
  check("never all tabs: every group keeps one", close([[start, false], [start, false]]).length === 1);

  // which tab is new (fresh): the real failure on the test Mac, and the rule around it
  check("restored [/r (week), Month] and firefoxpwa's start tab /r last: the new rule closes only the last (no step 2 against a kept /r)", JSON.stringify(close([[start, false, false], [month, false, false], [start, true, true]])) === "[2]");
  check("a restored bare /r (known) and a known Month tab with no new tab: nothing closes", close([[start, false, false], [month, true, false]]).length === 0);
  check("a fresh bare /r next to a known Month tab (and no known /r): it is closed", JSON.stringify(close([[month, false, false], [start, true, true]])) === "[1]");
  check("step 1 keeps a known tab over a fresh selected one", JSON.stringify(close([[week, false, false], [week, true, true]])) === "[1]");
  check("a fresh bare tab that is the only calendar view is kept", close([[start, true, true], ["https://meet.google.com/x", false, true]]).length === 0);

  const mkTab = (url, lazy) => ({ linkedBrowser: { currentURI: { spec: lazy ? "about:blank" : url } }, lazyUrl: url });
  const removed = [];
  const tabs = [mkTab(start), mkTab(start, true), mkTab(week, true), mkTab("https://meet.google.com/abc"), mkTab(c + "0/r/settings", true)];
  fakeTabState = (t) => JSON.stringify({ index: 2, entries: [{ url: "https://example.com/old" }, { url: t.lazyUrl }] });
  const gb = { tabs, selectedTab: tabs[3], removeTab: (t, o) => removed.push([tabs.indexOf(t), o && o.animate]) };
  const win = { gBrowser: gb };
  api.oneCalendarTab(win);
  check("oneCalendarTab (a lazy tab read from the session data) closes the second copy of the start tab, without animation, and nothing else", JSON.stringify(removed) === "[[1,false]]", JSON.stringify(removed));
  check("the window is marked with its start time", typeof win.calendarDeskStartedAt === "number");
  check("after a pass every tab still open is marked as known", tabs.filter((t) => t !== tabs[1]).every((t) => t.custom && t.custom.calendarDeskKnown === "1") && !(tabs[1].custom));
  removed.length = 0; gb.tabs = [mkTab(start), mkTab(start)]; gb.selectedTab = gb.tabs[0]; win.calendarDeskStartedAt = Date.now() - 16000; api.oneCalendarTab(win);
  check("a pass after the start window (more than 15 s) removes nothing", removed.length === 0);
  const fresh = { gBrowser: { tabs: [mkTab(start), mkTab(start)], removeTab: (t) => removed.push(t) } }; fresh.gBrowser.selectedTab = fresh.gBrowser.tabs[1];
  api.oneCalendarTab(fresh);
  check("a window opened later gets its own start-time pass", removed.length === 1);
  fakeTabState = () => { throw new Error("no session data"); };
  check("a tab with no readable address (no session data) is left alone and nothing fails", (() => { try { api.oneCalendarTab({ gBrowser: { tabs: [mkTab("x", true), mkTab("x", true)], removeTab() { throw new Error("no"); } } }); return true; } catch (_) { return false; } })());

  // oneCalendarTab with and without marks
  const run = (urls, marked, sel) => { const t = urls.map((u, i) => { const x = mkTab(u); if (marked.includes(i)) x.custom = { calendarDeskKnown: "1" }; return x; }); const gone = [];
    const w = { gBrowser: { tabs: t, selectedTab: t[sel === undefined ? t.length - 1 : sel], removeTab: (x) => gone.push(t.indexOf(x)) } }; api.oneCalendarTab(w); return { gone, t }; };
  check("no marks on any tab (first start with this version): the real failure [/r, Month, /r new] closes one copy of /r (the one not on screen), one /r and Month stay", JSON.stringify(run([start, month, start], []).gone) === "[0]");
  check("with marks (the first two marked, the start tab not): the start tab closes, week and Month stay", JSON.stringify(run([start, month, start], [0, 1]).gone) === "[2]");
  check("a marked restored /r/week/2026/12/8 and a new /r: the /r closes", JSON.stringify(run([week8, start], [0]).gone) === "[1]");
  check("7 identical /r, none marked: 6 close (the selected one stays)", JSON.stringify(run(Array(7).fill(start), []).gone) === "[0,1,2,3,4,5]");
  check("7 identical /r, 6 marked and 1 unmarked: the unmarked closes with 5 marked duplicates, a marked one stays", JSON.stringify(run(Array(7).fill(start), [0, 1, 2, 3, 4, 5]).gone) === "[1,2,3,4,5,6]");
  check("a marked /r and a marked Month tab (a pass before firefoxpwa's tab arrives): nothing closes", run([start, month], [0, 1]).gone.length === 0);
  { const r = run([start, month, start], []);
    check("marks are set on the tabs that survive a pass", r.t[1].custom && r.t[1].custom.calendarDeskKnown === "1" && r.t[2].custom && r.t[2].custom.calendarDeskKnown === "1" && !r.t[0].custom); }

  { // slow network: the start tab still reads about:blank at the first pass; it must not be marked, so a later pass can close it
    fakeTabState = () => JSON.stringify({ index: 1, entries: [{ url: "about:blank" }] });
    const t = [mkTab(month), mkTab("about:blank")]; t[0].custom = { calendarDeskKnown: "1" }; const gone = [];
    const w = { gBrowser: { tabs: t, selectedTab: t[1], removeTab: (x) => gone.push(t.indexOf(x)) } };
    api.oneCalendarTab(w);
    check("a tab that has not loaded yet (about:blank) is not marked by a pass", !t[1].custom && gone.length === 0);
    t[1].linkedBrowser.currentURI.spec = start; api.oneCalendarTab(w);
    check("when that start tab later shows the start page, it is closed (the Month tab stays)", JSON.stringify(gone) === "[1]");
    const typed = mkTab("about:blank"); typed.linkedBrowser.userTypedValue = start;
    check("a loading tab is read from the address it is going to (userTypedValue)", api.calendarTabsToClose([{ url: month }, { url: start, fresh: true }]).length === 1 && (() => { const w2 = { gBrowser: { tabs: [mkTab(month), typed], selectedTab: typed, removeTab: () => {} } }; w2.gBrowser.tabs[0].custom = { calendarDeskKnown: "1" }; let closed = 0; w2.gBrowser.removeTab = () => { closed++; }; api.oneCalendarTab(w2); return closed === 1; })());
    fakeTabState = () => { throw new Error("no session data"); };
  }

  // the wiring: the observers that Firefox calls, fired on fake windows
  const fireTopic = (topic, subject) => registered.filter((r) => r.topic === topic).forEach((r) => r.obs.observe(subject));
  const fakeWin = (urls, selected) => { const t = urls.map((u) => mkTab(u)); const w = { gBrowser: { tabContainer: { addEventListener: (n, f) => { if (n === "TabOpen") w.tabOpen = f; } }, tabs: t, selectedTab: t[selected], removeTab: (x) => { w.gBrowser.tabs = w.gBrowser.tabs.filter((y) => y !== x); w.removed = (w.removed || 0) + 1; }, addTabsProgressListener: (l) => { (w.listeners ||= []).push(l); } } }; return w; };
  const w1 = fakeWin([start, start, start], 2);
  navWindows.push(w1); fireTopic("sessionstore-windows-restored");
  check("when the session is restored, duplicate start tabs of an open window are closed (one stays)", w1.gBrowser.tabs.length === 1 && w1.removed === 2, String(w1.gBrowser.tabs.length));
  const w2 = fakeWin([week, start], 1); w2.gBrowser.tabs[0].custom = { calendarDeskKnown: "1" };   // the restored tab carries its mark from the earlier session
  const t0 = timers.length;
  fireTopic("browser-delayed-startup-finished", w2);
  check("when a window finishes starting, its extra start tab (not marked) is closed at once", w2.gBrowser.tabs.length === 1 && w2.gBrowser.tabs[0].lazyUrl === week);
  const mine = timers.slice(t0).filter((t) => t.once && [2000, 5000, 10000].includes(t.ms)).map((t) => t.ms).sort((x, y) => x - y);
  check("and again 2, 5 and 10 s after the window's start (once each)", JSON.stringify(mine) === "[2000,5000,10000]", JSON.stringify(mine));
  const nListeners = w2.listeners.length;
  check("tabs progress listeners are added to the window (one of them is the tab pass)", nListeners >= 1);
  fireTopic("sessionstore-windows-restored");   // the same window again: no second set of passes
  navWindows.length = 0; navWindows.push(w2); const t1 = timers.length; fireTopic("sessionstore-windows-restored");
  check("a window that already started gets no second set of timers or listeners", timers.slice(t1).filter((t) => t.ms === 2000).length === 0 && w2.listeners.length === nListeners);
  // slow network: the start page arrives late, a location change runs a pass
  w2.gBrowser.tabs.push(mkTab(start));
  const t2 = timers.length; w2.listeners.forEach((l) => { try { l.onLocationChange(); } catch (_) {} });
  timers.slice(t2).filter((t) => t.ms === 0).forEach((t) => t.f());
  check("a late start page (a location change during the first 15 s) is closed too", w2.gBrowser.tabs.length === 1 && w2.removed === 2, String(w2.gBrowser.tabs.length));
  const early = mkTab(start); w2.tabOpen({ target: early });
  check("a tab that opens during the first 15 s is not marked by TabOpen (it may be firefoxpwa's start tab)", !early.custom);
  w2.calendarDeskStartedAt = Date.now() - 16000;
  const later = mkTab(start); w2.tabOpen({ target: later });
  check("a tab that opens after the first 15 s is marked at once", later.custom && later.custom.calendarDeskKnown === "1");
  w2.gBrowser.tabs.push(mkTab(start));
  w2.listeners.forEach((l) => { try { l.onLocationChange(); } catch (_) {} }); timers.slice(t2).filter((t) => t.ms === 0).forEach((t) => t.f());
  check("after the first 15 s a location change closes nothing", w2.gBrowser.tabs.length === 2);
  navWindows.length = 0;
}
process.exit(failed ? 1 : 0);

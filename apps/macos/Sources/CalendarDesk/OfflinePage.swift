import Foundation

// MARK: - A Calendar Desk page instead of the engine's error page when there is no network
// The Calendar window is Google Calendar in the Calendar app. With no network the engine shows its own error page. Calendar
// Desk puts a small module (`chrome/user/offline.sys.mjs`) and a page (`chrome/user/offline.html`) into the Calendar app's
// profile, next to the boot script. The module notices a Google page that failed because of the network and shows the page in
// that tab instead; the page tries Google Calendar again every few seconds and goes there by itself when the network is back.
// Both files are rewritten (only when they differ) at every start of Calendar Desk, so an update reaches existing installs.

enum OfflinePage {
    /// The one line the boot script carries: it loads the module, and a failure there never stops the rest of the script.
    static let importLine = #"try { ChromeUtils.importESModule("resource://user/offline.sys.mjs"); } catch (_) {}"#
    static let networkCodes = ["netOffline", "dnsNotFound", "connectionFailure", "netTimeout", "netReset", "netInterrupt", "proxyConnectFailure", "proxyResolveFailure"]

    static let module = #"""
    // Calendar Desk: shows Calendar Desk's own page, in plain words, when Google Calendar cannot be reached because there is
    // no network. Installed and refreshed by Calendar Desk; safe to delete (the engine's own error page shows again).
    // It never touches certificate errors or pages that are not Google's.
    const NETWORK_ERRORS = ["netOffline", "dnsNotFound", "connectionFailure", "netTimeout", "netReset", "netInterrupt", "proxyConnectFailure", "proxyResolveFailure"];
    const PAGE = "resource://user/offline.html";

    // Only the two places the Calendar window itself uses (the same rule as the page's own target()).
    function isGoogleHost(host) { return host === "calendar.google.com" || host === "accounts.google.com"; }

    // errorSpec: the address of the error page ("about:neterror?e=<code>&u=<failed address>&..."); failedURL: the address that failed
    // (optional, taken from u= when missing). Returns the address of the page to show, or null to leave the tab alone.
    export function offlineAddress(errorSpec, failedURL) {
      try {
        const spec = String(errorSpec || "");
        if (!spec.startsWith("about:neterror")) return null;   // certificate errors (about:certerror) and everything else stay
        const query = new URLSearchParams(spec.slice(spec.indexOf("?") + 1));
        if (!NETWORK_ERRORS.includes(query.get("e"))) return null;
        const failed = new URL(failedURL || query.get("u") || "");
        if (failed.protocol !== "https:" || !isGoogleHost(failed.hostname)) return null;
        return PAGE + "#" + encodeURIComponent(failed.href);
      } catch (_) { return null; }
    }

    // The same rule the page uses to choose where to go back to.
    export function targetFromHash(hash) {
      const fallback = "https://calendar.google.com/calendar/r";
      try {
        const raw = decodeURIComponent(String(hash || "").replace(/^#/, ""));
        return raw.startsWith("https://calendar.google.com/") || raw.startsWith("https://accounts.google.com/") ? raw : fallback;
      } catch (_) { return fallback; }
    }

    // firefoxpwa shows the address bar for any page outside the app. On our own page it must stay hidden: wrap gURLBar.setURI once per
    // window (outermost, so it runs after firefoxpwa's hook) and hide the bar again when the tab shows our page. Never for any other page.
    export function hideBarOnOurPage(win) {
      try {
        const bar = win.gURLBar;
        if (!bar || typeof bar.setURI !== "function" || bar.calendarDeskWrapped) return false;
        const original = bar.setURI;
        bar.setURI = function (...args) {
          const result = original.apply(this, args);
          try {
            const spec = win.gBrowser && win.gBrowser.selectedBrowser && win.gBrowser.selectedBrowser.currentURI && win.gBrowser.selectedBrowser.currentURI.spec;
            if (String(spec || "").startsWith(PAGE)) {
              const nav = win.document.getElementById("nav-bar");
              if (nav) nav.classList.remove("shown");
              if (bar.updateLayoutBreakout) bar.updateLayoutBreakout();
            }
          } catch (_) {}
          return result;
        };
        bar.calendarDeskWrapped = true;
        return true;
      } catch (_) { return false; }
    }

    function show(browser, errorSpec, failedURL) {
      const address = offlineAddress(errorSpec, failedURL);
      if (!address) return;
      try {
        const opts = { triggeringPrincipal: Services.scriptSecurityManager.getSystemPrincipal(), loadFlags: Ci.nsIWebNavigation.LOAD_FLAGS_REPLACE_HISTORY };
        if (browser.fixupAndLoadURIString) browser.fixupAndLoadURIString(address, opts); else browser.loadURI(Services.io.newURI(address), opts);
      } catch (_) {}
    }

    function watch(win) {
      try {
        const gb = win.gBrowser;
        if (!gb || win.calendarDeskOffline) return;
        win.calendarDeskOffline = true;
        hideBarOnOurPage(win);
        // a tab already on the error page (the first start without a network)
        for (const b of Array.from(gb.browsers || [])) {
          const doc = b.documentURI && b.documentURI.spec;
          if (doc && doc.startsWith("about:neterror")) show(b, doc, b.currentURI && b.currentURI.spec);
        }
        gb.addTabsProgressListener({
          onLocationChange(browser, webProgress, request, location, flags) {
            try {
              if (!webProgress.isTopLevel || !(flags & Ci.nsIWebProgressListener.LOCATION_CHANGE_ERROR_PAGE)) return;
              const doc = (browser.documentURI && browser.documentURI.spec) || (location && location.spec);
              show(browser, doc, request && request.originalURI ? request.originalURI.spec : browser.currentURI && browser.currentURI.spec);
            } catch (_) {}
          },
        });
      } catch (_) {}
    }

    if (typeof Services !== "undefined") {
      const { setTimeout } = ChromeUtils.importESModule("resource://gre/modules/Timer.sys.mjs");
      Services.ww.registerNotification({
        observe(subject, topic) {
          if (topic === "domwindowopened") subject.addEventListener("load", () => setTimeout(() => watch(subject), 0), { once: true });
        },
      });
      for (const win of Services.wm.getEnumerator("navigator:browser")) watch(win);
      Services.obs.addObserver({ observe(subject) { watch(subject); } }, "browser-delayed-startup-finished");
    }
    """#

    static let page = #"""
    <!DOCTYPE html>
    <html lang="en">
    <head>
    <meta charset="utf-8">
    <title>Calendar Desk</title>
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <style>
      :root { color-scheme: light dark; --bg: #f6f7f9; --card: #ffffff; --text: #1d1f23; --muted: #5d6470; --accent: #1a73e8; --line: #dfe3e8; }
      @media (prefers-color-scheme: dark) { :root { --bg: #1b1d21; --card: #26292f; --text: #eceef1; --muted: #a3a9b4; --accent: #8ab4f8; --line: #3a3e46; } }
      html, body { height: 100%; margin: 0; }
      body { background: var(--bg); color: var(--text); font: 15px/1.5 -apple-system, BlinkMacSystemFont, "Helvetica Neue", sans-serif; display: flex; align-items: center; justify-content: center; }
      main { background: var(--card); border: 1px solid var(--line); border-radius: 14px; padding: 36px 40px; max-width: 440px; text-align: center; }
      h1 { font-size: 24px; margin: 0 0 12px; }
      p { color: var(--muted); margin: 0 0 24px; }
      button { font: inherit; font-weight: 600; background: var(--accent); color: #fff; border: 0; border-radius: 8px; padding: 9px 22px; cursor: pointer; }
      @media (prefers-color-scheme: dark) { button { color: #10151c; } }
      button:disabled { opacity: .6; cursor: default; }
    </style>
    </head>
    <body>
    <main>
      <h1>You're offline</h1>
      <p>Calendar Desk can't reach Google Calendar right now. Your meetings are still in the menu bar. This page opens your calendar again by itself when you're back online.</p>
      <button id="again" type="button">Try Again</button>
    </main>
    <script>
    (function () {
      var FALLBACK = "https://calendar.google.com/calendar/r";
      function target(hash) {
        try {
          var raw = decodeURIComponent(String(hash || "").replace(/^#/, ""));
          return raw.indexOf("https://calendar.google.com/") === 0 || raw.indexOf("https://accounts.google.com/") === 0 ? raw : FALLBACK;
        } catch (e) { return FALLBACK; }
      }
      var go = target(location.hash), busy = false, button = document.getElementById("again");
      function check() {
        if (busy) return;
        busy = true; button.disabled = true;
        fetch(new URL(go).origin + "/favicon.ico", { mode: "no-cors", cache: "no-store" })
          .then(function () { location.replace(go); })
          .catch(function () { busy = false; button.disabled = false; });
      }
      button.addEventListener("click", check);
      window.addEventListener("online", check);
      setInterval(check, 5000);   // the first check comes after 5 seconds, so a Google page that is down cannot loop error, offline page, back, error
    })();
    </script>
    </body>
    </html>
    """#

    static func folder(profile: URL) -> URL { DockIcon.folder(profile: profile) }

    /// Writes the module and the page into the profile, each only when its content differs. Returns the names written.
    @discardableResult
    static func install(profile: URL) throws -> [String] {
        let fm = FileManager.default
        let dir = folder(profile: profile)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var wrote: [String] = []
        for (name, text) in [("offline.sys.mjs", module), ("offline.html", page)] {
            let body = Data((text + "\n").utf8)
            let file = dir.appendingPathComponent(name)
            if (try? Data(contentsOf: file)) != body { try body.write(to: file, options: .atomic); wrote.append(name) }
        }
        return wrote
    }

    /// `CalendarDesk --offline-page-html`: the page as it is written to the profile (the node test runs its own script).
    static func pageText() -> String { page }

    /// `CalendarDesk --offline-page-test`: installs into a scratch profile and reports (nothing of the real Mac is touched).
    static func selfTest() -> [String] {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("calendar-desk-offline-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        var out: [String] = []
        out.append("first install: " + ((try? install(profile: tmp))?.joined(separator: ", ") ?? "failed"))
        out.append("same again: " + ((try? install(profile: tmp))?.joined(separator: ", ")).map { $0.isEmpty ? "nothing written" : $0 }!)
        let mod0 = module
        let html = (try? String(contentsOf: folder(profile: tmp).appendingPathComponent("offline.html"), encoding: .utf8)) ?? ""
        out.append("page has no Firefox or Mozilla word: " + (html.range(of: "firefox|mozilla", options: [.regularExpression, .caseInsensitive]) == nil ? "yes" : "no"))
        out.append("page needs nothing from outside (no src or link): " + (!html.contains(" src=") && !html.contains("<link") && !html.contains("@import") ? "yes" : "no"))
        out.append("page title: " + (html.contains("<title>Calendar Desk</title>") ? "Calendar Desk" : "other"))
        out.append("page follows light and dark: " + (html.contains("prefers-color-scheme: dark") ? "yes" : "no"))
        out.append("page words: " + html.components(separatedBy: "<h1>").dropFirst().joined().components(separatedBy: "</main>")[0]
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression).split(whereSeparator: \.isWhitespace).joined(separator: " "))
        out.append("page checks Google every 5 seconds and when the network returns: " + (html.contains("setInterval(check, 5000)") && html.contains("\"online\"") ? "yes" : "no"))
        out.append("module follows only calendar.google.com and accounts.google.com: " + (mod0.contains(#"host === "calendar.google.com" || host === "accounts.google.com""#) && !mod0.contains(#"endsWith(".google.com")"#) ? "yes" : "no"))
        out.append("target from the address of the page:")
        for hash in ["#" + "https://calendar.google.com/calendar/u/1/r/week".addingPercentEncoding(withAllowedCharacters: .alphanumerics)!,
                     "#" + "https://accounts.google.com/signin".addingPercentEncoding(withAllowedCharacters: .alphanumerics)!,
                     "#" + "https://evil.example/".addingPercentEncoding(withAllowedCharacters: .alphanumerics)!,
                     "#" + "https://calendar.google.com.evil.example/".addingPercentEncoding(withAllowedCharacters: .alphanumerics)!,
                     "#" + "javascript:alert(1)".addingPercentEncoding(withAllowedCharacters: .alphanumerics)!,
                     "#%E0%A4%A", "#", ""] {
            out.append("  \(hash.isEmpty ? "(no hash)" : hash.count > 60 ? String(hash.prefix(60)) + "…" : hash) -> \(target(hash: hash))")
        }
        let boot = DockIcon.script
        out.append("boot script imports the module (once, guarded): " + (boot.components(separatedBy: importLine).count == 2 ? "yes" : "no"))
        let mod = (try? String(contentsOf: folder(profile: tmp).appendingPathComponent("offline.sys.mjs"), encoding: .utf8)) ?? ""
        out.append("module lists the network errors: " + (networkCodes.allSatisfy { mod.contains("\"\($0)\"") } ? networkCodes.joined(separator: ", ") : "missing some"))
        out.append("module never mentions certificate errors as handled: " + (!mod.contains("\"certerror") && mod.contains("startsWith(\"about:neterror\")") ? "yes" : "no"))
        return out
    }

    /// The page's own rule for where to go back to (the same as in the page and the module; checked here with the page's words).
    static func target(hash: String) -> String {
        let fallback = "https://calendar.google.com/calendar/r"
        guard let raw = String(hash.drop(while: { $0 == "#" })).removingPercentEncoding else { return fallback }
        return raw.hasPrefix("https://calendar.google.com/") || raw.hasPrefix("https://accounts.google.com/") ? raw : fallback
    }
}

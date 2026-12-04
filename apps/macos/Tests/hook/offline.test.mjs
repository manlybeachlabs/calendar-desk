// Tests of the pure rules of the offline module Calendar Desk puts inside the Calendar app (CalendarDesk --offline-page-module).
//   node Tests/hook/offline.test.mjs [path to the CalendarDesk program]
import { execFileSync } from "node:child_process";
import { mkdtempSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import vm from "node:vm";

const bin = process.argv[2] || ".build/release/CalendarDesk";
const dir = mkdtempSync(join(tmpdir(), "offline-test-"));
const file = join(dir, "offline.sys.mjs");
writeFileSync(file, execFileSync(bin, ["--offline-page-module"], { encoding: "utf8" }));
const { offlineAddress, targetFromHash, hideBarOnOurPage } = await import(file);
rmSync(dir, { recursive: true, force: true });
let failed = 0;
const check = (name, ok, detail = "") => { console.log((ok ? "ok       " : "FAILED   ") + name + (ok ? "" : "  " + detail)); if (!ok) failed++; };

const cal = "https://calendar.google.com/calendar/u/0/r/week";
const err = (e, u = cal) => `about:neterror?e=${e}&u=${encodeURIComponent(u)}&c=UTF-8&d=x`;
for (const code of ["netOffline", "dnsNotFound", "connectionFailure", "netTimeout", "netReset", "netInterrupt", "proxyConnectFailure", "proxyResolveFailure"]) {
  check(`offline-module: ${code} on Google Calendar shows the page`, offlineAddress(err(code), cal) === "resource://user/offline.html#" + encodeURIComponent(cal));
}
check("offline-module: failed address taken from u= when not given", offlineAddress(err("dnsNotFound")) === "resource://user/offline.html#" + encodeURIComponent(cal));
check("offline-module: the sign-in host", offlineAddress(err("netOffline", "https://accounts.google.com/signin"), "https://accounts.google.com/signin") !== null);
check("offline-module: google.com itself is left alone", offlineAddress(err("netOffline", "https://google.com/"), "https://google.com/") === null);
check("offline-module: another google.com host is left alone", ["https://www.google.com/", "https://mail.google.com/", "https://drive.google.com/x"].every((u) => offlineAddress(err("netOffline", u), u) === null));
check("offline-module: certificate error is left alone", offlineAddress("about:certerror?e=nssFailure2&u=" + encodeURIComponent(cal), cal) === null);
check("offline-module: not a network code is left alone", offlineAddress(err("blockedByPolicy"), cal) === null);
check("offline-module: not Google is left alone", offlineAddress(err("netOffline", "https://example.com/"), "https://example.com/") === null);
check("offline-module: look-alike host is left alone", offlineAddress(err("netOffline", "https://notgoogle.com/"), "https://notgoogle.com/") === null && offlineAddress(err("netOffline", "https://google.com.evil.example/"), "https://google.com.evil.example/") === null);
check("offline-module: plain http is left alone", offlineAddress(err("netOffline", "http://calendar.google.com/"), "http://calendar.google.com/") === null);
check("offline-module: a normal page is left alone", offlineAddress(cal, cal) === null && offlineAddress("", "") === null && offlineAddress(undefined) === null);
const enc = (u) => "#" + encodeURIComponent(u);
const fb = "https://calendar.google.com/calendar/r";
check("offline-module: target calendar", targetFromHash(enc(cal)) === cal);
check("offline-module: target sign-in", targetFromHash(enc("https://accounts.google.com/signin")) === "https://accounts.google.com/signin");
check("offline-module: target other site falls back", targetFromHash(enc("https://evil.example/")) === fb);
check("offline-module: target look-alike falls back", targetFromHash(enc("https://calendar.google.com.evil.example/")) === fb);
check("offline-module: target javascript falls back", targetFromHash(enc("javascript:alert(1)")) === fb);
check("offline-module: target empty and broken fall back", targetFromHash("") === fb && targetFromHash("#") === fb && targetFromHash("#%E0%A4%A") === fb);

// the page's own script: run it with stand-ins and see where it would go back to, with the same table as the Swift copy and the module's rule
const html = execFileSync(bin, ["--offline-page-html"], { encoding: "utf8" });
const script = /<script>([\s\S]*?)<\/script>/.exec(html)[1];
// the address bar: hidden on our page after setURI, left alone on any other page, wrapped once
{
  const make = (spec) => {
    const classes = new Set(["shown"]); let breakout = 0, firefoxpwaCalls = 0;
    const nav = { classList: { remove: (c) => classes.delete(c), has: (c) => classes.has(c) } };
    const bar = { setURI() { firefoxpwaCalls++; classes.add("shown"); return "r"; }, updateLayoutBreakout() { breakout++; } };
    const win = { gURLBar: bar, gBrowser: { selectedBrowser: { currentURI: { spec } } }, document: { getElementById: (id) => (id === "nav-bar" ? nav : null) } };
    return { win, classes, bar, calls: () => firefoxpwaCalls, breakout: () => breakout };
  };
  const ours = make("resource://user/offline.html#https%3A%2F%2Faccounts.google.com%2F");
  check("offline-module: bar wrapped", hideBarOnOurPage(ours.win) === true);
  check("offline-module: wrapping twice is avoided", hideBarOnOurPage(ours.win) === false);
  const r = ours.bar.setURI();
  check("offline-module: our page hides the bar after setURI", r === "r" && ours.calls() === 1 && !ours.classes.has("shown") && ours.breakout() === 1);
  const other = make("https://example.com/out-of-scope");
  hideBarOnOurPage(other.win); other.bar.setURI();
  check("offline-module: another out-of-scope page keeps the bar shown", other.classes.has("shown") && other.breakout() === 0);
  check("offline-module: a window without gURLBar is left alone", hideBarOnOurPage({}) === false);
  const broken = make("resource://user/offline.html"); broken.win.document = null; hideBarOnOurPage(broken.win);
  check("offline-module: a change in firefoxpwa cannot break setURI", broken.bar.setURI() === "r");
}

// a page run: fetches (addresses asked), the 5 s timer, the listeners; `ok` = whether the fetch finds the host
const runPage = (hash, ok = true) => {
  const run = { went: null, fetched: [], timers: [], listeners: {}, button: { disabled: false } };
  run.button.addEventListener = (n, f) => { run.listeners["button." + n] = f; };
  const sandbox = {
    location: { hash, replace: (u) => { run.went = u; } },
    document: { getElementById: () => run.button },
    window: { addEventListener: (n, f) => { run.listeners[n] = f; } },
    fetch: (u) => { run.fetched.push(u); return ok ? Promise.resolve() : Promise.reject(new Error("offline")); },
    setInterval: (f, ms) => { run.timers.push([f, ms]); },
    URL,
  };
  vm.runInNewContext(script, sandbox);
  return run;
};
const settle = () => new Promise((r) => setTimeout(r, 0));
const pageTarget = async (hash) => { const r = runPage(hash); r.listeners["button.click"](); await settle(); return r.went; };
for (const [name, hash] of [
  ["calendar", enc(cal)], ["sign-in", enc("https://accounts.google.com/signin")], ["other site", enc("https://evil.example/")],
  ["look-alike", enc("https://calendar.google.com.evil.example/")], ["javascript", enc("javascript:alert(1)")],
  ["broken escape", "#%E0%A4%A"], ["empty hash", "#"], ["no hash", ""],
]) check(`offline-page script: target ${name}`, (await pageTarget(hash)) === targetFromHash(hash), `${await pageTarget(hash)} vs ${targetFromHash(hash)}`);
check("offline-page script: calendar address is kept", (await pageTarget(enc(cal))) === cal);
check("offline-page script: other site falls back", (await pageTarget(enc("https://evil.example/"))) === fb);
// the check asks the host the page returns to, and the first one comes after 5 s (the online event and the button work at once)
{
  const r = runPage(enc("https://accounts.google.com/signin"));
  await settle();
  check("offline-page script: no check on load", r.fetched.length === 0 && r.went === null, JSON.stringify(r.fetched));
  check("offline-page script: timer is 5 s", r.timers.length === 1 && r.timers[0][1] === 5000);
  r.timers[0][0](); await settle();
  check("offline-page script: sign-in target checks accounts.google.com", r.fetched[0] === "https://accounts.google.com/favicon.ico", r.fetched[0]);
  const c = runPage(enc(cal)); c.timers[0][0]();
  check("offline-page script: calendar target checks calendar.google.com", c.fetched[0] === "https://calendar.google.com/favicon.ico", c.fetched[0]);
  const f = runPage(enc("https://evil.example/")); f.timers[0][0]();
  check("offline-page script: fallback target checks calendar.google.com", f.fetched[0] === "https://calendar.google.com/favicon.ico", f.fetched[0]);
  const o = runPage(enc("https://accounts.google.com/signin")); o.listeners.online(); await settle();
  check("offline-page script: online event checks and goes back at once", o.fetched.length === 1 && o.went === "https://accounts.google.com/signin");
  const d = runPage(enc("https://accounts.google.com/signin"), false); d.listeners["button.click"](); await settle();
  check("offline-page script: Try Again checks at once; a failing host stays on the page", d.fetched.length === 1 && d.went === null && d.button.disabled === false);
}
process.exit(failed ? 1 : 0);

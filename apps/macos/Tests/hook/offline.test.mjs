// Tests of the pure rules of the offline module Calendar Desk puts inside the Calendar app (CalendarDesk --offline-page-module).
//   node Tests/hook/offline.test.mjs [path to the CalendarDesk program]
import { execFileSync } from "node:child_process";
import { mkdtempSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const bin = process.argv[2] || ".build/release/CalendarDesk";
const dir = mkdtempSync(join(tmpdir(), "offline-test-"));
const file = join(dir, "offline.sys.mjs");
writeFileSync(file, execFileSync(bin, ["--offline-page-module"], { encoding: "utf8" }));
const { offlineAddress, targetFromHash } = await import(file);
rmSync(dir, { recursive: true, force: true });
let failed = 0;
const check = (name, ok, detail = "") => { console.log((ok ? "ok       " : "FAILED   ") + name + (ok ? "" : "  " + detail)); if (!ok) failed++; };

const cal = "https://calendar.google.com/calendar/u/0/r/week";
const err = (e, u = cal) => `about:neterror?e=${e}&u=${encodeURIComponent(u)}&c=UTF-8&d=x`;
for (const code of ["netOffline", "dnsNotFound", "connectionFailure", "netTimeout", "netReset", "netInterrupt", "proxyConnectFailure", "proxyResolveFailure"]) {
  check(`offline-module: ${code} on Google Calendar shows the page`, offlineAddress(err(code), cal) === "resource://user/offline.html#" + encodeURIComponent(cal));
}
check("offline-module: failed address taken from u= when not given", offlineAddress(err("dnsNotFound")) === "resource://user/offline.html#" + encodeURIComponent(cal));
check("offline-module: another google.com host", offlineAddress(err("netOffline", "https://accounts.google.com/signin"), "https://accounts.google.com/signin") !== null);
check("offline-module: google.com itself", offlineAddress(err("netOffline", "https://google.com/"), "https://google.com/") !== null);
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
process.exit(failed ? 1 : 0);

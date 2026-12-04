using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using CalendarDesk.Core;
using Microsoft.Data.Sqlite;

namespace CalendarDesk.Windows;

// Live mode: reuses the Google sign-in that lives in the Calendar window's own Firefox profile (firefoxpwa) and calls the same web
// endpoint the calendar page uses (see docs/how-it-works.md). No OAuth client, no Google Cloud project. Cookies and keys are never
// printed or logged. Calendar Desk only reads: every request is a GET.

/// <summary>Being a gentle guest: after 3 answers in a row that mean "no" (401, 403, 429) live mode pauses for 1 hour; a success resets.</summary>
public sealed class LiveGuard
{
    public const int Threshold = 3;
    public static readonly TimeSpan Pause = TimeSpan.FromHours(1);
    public int Failures { get; set; }
    public DateTimeOffset? PausedUntil { get; set; }

    public bool IsPaused(DateTimeOffset t) => PausedUntil is { } p && p > t;
    public static bool CountsAsRefusal(int status) => status is 401 or 403 or 429;
    public void RecordSuccess() { Failures = 0; PausedUntil = null; }

    /// <summary>Returns true when this failure started a pause. A null status (offline, not signed in) never counts.</summary>
    public bool RecordFailure(int? status, DateTimeOffset t)
    {
        if (status is not { } s || !CountsAsRefusal(s)) return false;
        Failures++;
        if (Failures < Threshold) return false;
        PausedUntil = t + Pause; Failures = Threshold - 1;
        return true;
    }

    public static string FilePath(CoreContext ctx) => Path.Combine(ctx.ConfigDir, "live-guard.json");

    public static LiveGuard Load(CoreContext ctx)
    {
        try
        {
            if (JsonNode.Parse(File.ReadAllText(FilePath(ctx))) is not JsonObject o) return new();
            return new LiveGuard
            {
                Failures = o["failures"]?.GetValue<int>() ?? 0,
                PausedUntil = o["pausedUntil"] is JsonValue v && v.TryGetValue<double>(out var d) ? DateTimeOffset.FromUnixTimeSeconds((long)d) : null,
            };
        }
        catch (Exception e) when (e is IOException or JsonException or InvalidOperationException or FormatException) { return new(); }
    }

    public void Save(CoreContext ctx)
    {
        var o = new JsonObject { ["failures"] = Failures };
        if (PausedUntil is { } p) o["pausedUntil"] = p.ToUnixTimeSeconds();
        PrivateFile.Write(ctx, FilePath(ctx), o.ToJsonString());
    }

    public static void Reset(CoreContext ctx) { try { File.Delete(FilePath(ctx)); } catch (IOException) { } }
}

/// <summary>Decides whether a refresh may go out now. The timer (every 5 minutes) and the start always pass; a menu opening or a click
/// on "Refresh now" passes only when the last poll is at least a minute old.</summary>
public sealed class RefreshGate
{
    public enum Trigger { Start, Timer, MenuOpen, Manual, Setup, Reminder, Retry }
    public static readonly TimeSpan TimerInterval = TimeSpan.FromSeconds(300), MinimumGap = TimeSpan.FromSeconds(60), OfflineRetry = TimeSpan.FromSeconds(30);
    DateTimeOffset? _last;

    public bool Allow(Trigger trigger, DateTimeOffset t)
    {
        if (trigger is Trigger.MenuOpen or Trigger.Manual or Trigger.Reminder && _last is { } l && t - l < MinimumGap) return false;
        _last = t; return true;
    }
}

/// <summary>"Live updates (unofficial)" in Settings. On by default; when off, live mode never calls Google.</summary>
public static class LiveSetting
{
    static string FilePath(CoreContext ctx) => Path.Combine(ctx.ConfigDir, "live-updates");
    public static bool IsOn(CoreContext ctx) { try { return File.ReadAllText(FilePath(ctx)).Trim() != "off"; } catch (IOException) { return true; } }
    public static void Set(CoreContext ctx, bool on) => PrivateFile.Write(ctx, FilePath(ctx), on ? "on\n" : "off\n");
}

public sealed record SessionCookies(string Header, string Sapisid);

/// <summary>The live provider: the Google session of the Calendar window.</summary>
public sealed class BrowserSessionProvider : IEventProvider
{
    public string Name => "calendar-app";
    readonly Pwa _pwa;
    readonly CalendarRegistry _registry;
    const string WebUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:161.0) Gecko/20100101 Firefox/161.0";
    static readonly HttpClient Http = MakeClient();
    static int _fakeIndex;

    public BrowserSessionProvider(Pwa pwa, CalendarRegistry registry) { _pwa = pwa; _registry = registry; }

    static HttpClient MakeClient()
    {
        var c = new HttpClient(new HttpClientHandler { UseCookies = false, AllowAutoRedirect = false }) { Timeout = TimeSpan.FromSeconds(20) };
        return c;
    }

    /// <summary>NEXTCAL_FAKE_HTTP_STATUS="401,401,200": one status per poll, no network (tests).</summary>
    static int? FakeStatus()
    {
        var raw = Env.Get("NEXTCAL_FAKE_HTTP_STATUS"); if (raw == null) return null;
        var seq = raw.Split(',').Select(x => int.TryParse(x.Trim(), out var n) ? (int?)n : null).Where(x => x.HasValue).Select(x => x!.Value).ToArray();
        if (seq.Length == 0) return null;
        return seq[Math.Min(_fakeIndex++, seq.Length - 1)];
    }

    public static bool HasProfile(Pwa pwa) => pwa.ProfileDir() is not null;

    public static SessionCookies ReadSessionCookies(string profile)
    {
        var tmp = Path.Combine(Path.GetTempPath(), "calendar-desk-cookies-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tmp);
        try
        {
            foreach (var f in new[] { "cookies.sqlite", "cookies.sqlite-wal", "cookies.sqlite-shm" })   // copy: never touch the live database
            {
                var src = Path.Combine(profile, f);
                if (!File.Exists(src)) continue;
                using var s = new FileStream(src, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
                using var d = File.Create(Path.Combine(tmp, f));
                s.CopyTo(d);
            }
            var pairs = new List<string>(); var sapisid = "";
            var cs = new SqliteConnectionStringBuilder { DataSource = Path.Combine(tmp, "cookies.sqlite"), Mode = SqliteOpenMode.ReadWrite, Pooling = false }.ToString();
            using (var db = new SqliteConnection(cs))
            {
                try { db.Open(); } catch (SqliteException) { throw new LiveException(LiveErrorKind.LoginUnreadable, 0, "cannot open the cookie database"); }
                using var cmd = db.CreateCommand();
                cmd.CommandText = "SELECT name, value FROM moz_cookies WHERE host IN ('.google.com','calendar.google.com','.calendar.google.com') AND (expiry = 0 OR expiry > $now)";
                cmd.Parameters.AddWithValue("$now", DateTimeOffset.UtcNow.ToUnixTimeSeconds());
                try
                {
                    using var r = cmd.ExecuteReader();
                    while (r.Read())
                    {
                        var name = r.GetString(0); var value = r.GetString(1);
                        pairs.Add($"{name}={value}");
                        if (name == "SAPISID") sapisid = value;
                    }
                }
                catch (SqliteException) { throw new LiveException(LiveErrorKind.LoginUnreadable, 0, "cannot read the cookie database"); }
            }
            if (sapisid.Length == 0) throw new LiveException(LiveErrorKind.NotSignedIn, 0, "no SAPISID cookie");
            return new SessionCookies(string.Join("; ", pairs), sapisid);
        }
        finally { try { SqliteConnection.ClearAllPools(); Directory.Delete(tmp, true); } catch (IOException) { } catch (UnauthorizedAccessException) { } }
    }

    public static string SapisidHash(string sapisid, string origin)
    {
        var ts = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        var h = SHA1.HashData(Encoding.UTF8.GetBytes($"{ts} {sapisid} {origin}"));
        return $"SAPISIDHASH {ts}_" + Convert.ToHexString(h).ToLowerInvariant();
    }

    static (int Status, string Body, Uri? Final) Send(HttpRequestMessage req)
    {
        try
        {
            using var resp = Http.Send(req);
            var body = resp.Content.ReadAsStringAsync().GetAwaiter().GetResult();
            return ((int)resp.StatusCode, body, resp.Headers.Location);
        }
        catch (HttpRequestException e) { throw new LiveException(LiveErrorKind.Offline, 0, e.GetType().Name); }
        catch (TaskCanceledException) { throw new LiveException(LiveErrorKind.Offline, 0, "timeout"); }
    }

    static List<string> DiscoverApiKeys(SessionCookies ck)
    {
        using var req = new HttpRequestMessage(HttpMethod.Get, "https://calendar.google.com/calendar/u/0/r");
        req.Headers.TryAddWithoutValidation("Cookie", ck.Header);
        req.Headers.TryAddWithoutValidation("User-Agent", WebUserAgent);
        var (status, body, loc) = Send(req);
        if (status is >= 300 and < 400 && (loc?.Host.Contains("accounts.google.com") ?? false)) throw new LiveException(LiveErrorKind.Http, 401, "redirected to the sign-in page");
        if (status != 200) throw new LiveException(LiveErrorKind.Http, status, "calendar page");
        return Regex.Matches(body, @"AIza[0-9A-Za-z_\-]{35}").Select(m => m.Value).Distinct().ToList();
    }

    static (int, JsonObject) SessionGet(string url, string key, SessionCookies ck, int authuser = 0)
    {
        using var req = new HttpRequestMessage(HttpMethod.Get, url + (url.Contains('?') ? "&" : "?") + "key=" + key);
        req.Headers.TryAddWithoutValidation("Cookie", ck.Header);
        req.Headers.TryAddWithoutValidation("Authorization", SapisidHash(ck.Sapisid, "https://calendar.google.com"));
        req.Headers.TryAddWithoutValidation("X-Goog-AuthUser", authuser.ToString());
        req.Headers.TryAddWithoutValidation("Origin", "https://clients6.google.com");
        req.Headers.TryAddWithoutValidation("X-Origin", "https://calendar.google.com");
        req.Headers.TryAddWithoutValidation("Referer", "https://calendar.google.com/");
        req.Headers.TryAddWithoutValidation("User-Agent", WebUserAgent);
        req.Headers.TryAddWithoutValidation("Accept", "application/json");
        var (status, body, _) = Send(req);
        JsonObject o;
        try { o = JsonNode.Parse(body) as JsonObject ?? new(); } catch (JsonException) { o = new(); }
        return (status, o);
    }

    static string? Str(JsonNode? n) => n is JsonValue v && v.TryGetValue<string>(out var s) ? s : null;
    static bool Flag(JsonNode? n) => n is JsonValue v && v.TryGetValue<bool>(out var b) && b;

    public List<Event> Fetch(CoreContext ctx, DateTimeOffset from, DateTimeOffset to)
    {
        if (FakeStatus() is { } fake)
        {
            if (fake == 200) return new();
            throw new LiveException(LiveErrorKind.Http, fake, $"fake status {fake}");
        }
        var profile = _pwa.ProfileDir() ?? throw new LiveException(LiveErrorKind.NotSignedIn, 0, "no Calendar app profile");
        var ck = ReadSessionCookies(profile);
        const string listUrl = "https://clients6.google.com/calendar/v3/users/me/calendarList?minAccessRole=reader&maxResults=250";
        var keyFile = Path.Combine(ctx.ConfigDir, "web-api-key.txt");
        string key = ""; try { key = File.ReadAllText(keyFile).Trim(); } catch (IOException) { }
        JsonObject? list = null; int lastStatus = 0;
        if (key.Length > 0)
        {
            var (s, j) = SessionGet(listUrl, key, ck);
            if (s == 200) list = j; else lastStatus = s;
            if (s == 429) throw new LiveException(LiveErrorKind.Http, 429, "calendar list");   // too many requests: stop at once
        }
        if (list == null)
            foreach (var k in DiscoverApiKeys(ck))
            {
                var (s, j) = SessionGet(listUrl, k, ck);
                if (s == 200) { key = k; list = j; PrivateFile.Write(ctx, keyFile, k); break; }
                lastStatus = s;
                if (s == 429) throw new LiveException(LiveErrorKind.Http, 429, "calendar list");
            }
        if (list == null) throw new LiveException(lastStatus == 0 ? LiveErrorKind.Changed : LiveErrorKind.Http, lastStatus, "could not read the calendar list (Google may have changed its web API)");

        static string? PrimaryAddress(JsonObject l) => (l["items"] as JsonArray)?.OfType<JsonObject>().FirstOrDefault(i => Flag(i["primary"])) is { } p ? Str(p["id"]) : null;
        static AccountInfo Info(string address, JsonObject l) => new(address, (l["items"] as JsonArray ?? new()).OfType<JsonObject>().Select(c =>
            Str(c["id"]) is { } id ? new CalendarInfo(id, Str(c["summaryOverride"]) ?? Str(c["summary"]) ?? id, Str(c["backgroundColor"]), Flag(c["selected"])) : null).Where(c => c != null).Select(c => c!).ToList());

        // Several accounts: index 0 as always; the others (1 to 5, X-Goog-AuthUser) are looked for when the lists are read.
        var lists = new Dictionary<int, JsonObject> { [0] = list };
        var found = AccountDiscovery.Discover(i =>
        {
            if (i == 0) return new AccountAnswer(200, PrimaryAddress(list));
            try
            {
                var (s, j) = SessionGet(listUrl, key, ck, i);
                if (s == 429) throw new LiveException(LiveErrorKind.Http, 429, "calendar list");
                if (s == 200) lists[i] = j;
                return new AccountAnswer(s, s == 200 ? PrimaryAddress(j) : null);
            }
            catch (LiveException e) when (e.Status == 429) { throw; }
            catch (LiveException) { return new AccountAnswer(0, null); }   // anything else past index 0: no more accounts, not an error
        });
        var accounts = found.Accounts.Select(a => (Info: Info(a.Address, lists.GetValueOrDefault(a.Index) ?? new()), a.Index)).ToList();
        if (accounts.Count == 1) accounts[0] = (Info(PrimaryAddress(list) ?? "", list), 0);
        _registry.SetAccounts(accounts.Select(a => a.Info).ToList());

        var outList = new List<Event>();
        string Iso(DateTimeOffset t) => t.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'");
        (DateTimeOffset, bool)? Parse(JsonNode? o)
        {
            if (Str(o?["dateTime"]) is { } dt && DateTimeOffset.TryParse(dt, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.None, out var d)) return (d, false);
            if (Str(o?["date"]) is { } ds && DateTime.TryParseExact(ds, "yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.None, out var dd)) return (ctx.FromLocal(dd), true);
            return null;
        }
        foreach (var (acct, authIndex) in accounts)
        {
            bool signedOut = false;
            foreach (var cal in acct.Calendars)
            {
                if (!(acct.Address.Length == 0 ? cal.GoogleSelected : _registry.Choices.IsTicked(acct.Address, cal.Id))) continue;
                if (signedOut) break;
                string? pageToken = null;
                do
                {
                    var url = $"https://clients6.google.com/calendar/v3/calendars/{Url.PctEncode(cal.Id)}/events?singleEvents=true&orderBy=startTime&maxResults=250"
                        + $"&timeMin={Url.PctEncode(Iso(from))}&timeMax={Url.PctEncode(Iso(to))}" + (pageToken != null ? $"&pageToken={Url.PctEncode(pageToken)}" : "");
                    var (status, page) = SessionGet(url, key, ck, authIndex);
                    if (authIndex > 0 && status is 401 or 403) { signedOut = true; break; }
                    if (status != 200) throw new LiveException(LiveErrorKind.Http, status, "events");
                    foreach (var it in (page["items"] as JsonArray ?? new()).OfType<JsonObject>())
                    {
                        if (Str(it["status"]) == "cancelled" || Str(it["eventType"]) == "workingLocation") continue;
                        var origin = new EventOrigin { CalendarId = cal.Id, CalendarName = cal.Name, CalendarColor = cal.Color, Account = acct.Address };
                        if ((it["attendees"] as JsonArray)?.OfType<JsonObject>().FirstOrDefault(a => Flag(a["self"])) is { } me)
                            origin = origin with { Response = Str(me["responseStatus"]) switch { "accepted" => Response.Accepted, "tentative" => Response.Tentative, "needsAction" => Response.NeedsAction, "declined" => Response.Declined, _ => Response.None } };
                        origin = origin with { OrganizerIsSelf = Flag((it["organizer"] as JsonObject)?["self"]), EventType = Str(it["eventType"]) ?? "default" };
                        if (Parse(it["start"]) is not { } s || Parse(it["end"]) is not { } e) continue;
                        var loc = Str(it["location"]) ?? "";
                        var desc = Str(it["description"]) ?? "";
                        Url? join = Url.Parse(Str(it["hangoutLink"]));
                        if (join == null && (it["conferenceData"] as JsonObject)?["entryPoints"] is JsonArray eps)
                            join = eps.OfType<JsonObject>().Where(x => Str(x["entryPointType"]) == "video").Select(x => Url.Parse(Str(x["uri"]))).FirstOrDefault(u => u != null);
                        join ??= Links.FindJoinUrl(loc + "\n" + desc);
                        var attachments = (it["attachments"] as JsonArray ?? new()).OfType<JsonObject>().Where(a => Str(a["fileUrl"]) != null).Select(a => (Str(a["title"]) ?? "", Str(a["fileUrl"])!)).ToList();
                        outList.Add(new Event
                        {
                            Uid = Str(it["iCalUID"]) ?? Str(it["id"]) ?? Guid.NewGuid().ToString(), Title = Str(it["summary"]) ?? "(No title)", Start = s.Item1, End = e.Item1, AllDay = s.Item2,
                            JoinUrl = join, Location = loc, Source = Name, PageUrl = Links.EventPageUrl(ctx, Str(it["htmlLink"]), s.Item1), Links = Links.Extract(desc, loc, attachments), Origin = origin,
                        });
                    }
                    pageToken = Str(page["nextPageToken"]);
                } while (pageToken != null);
            }
        }
        return outList;
    }
}

using System.Net;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using CalendarDesk.Core;

namespace CalendarDesk.Linux;

/// <summary>
/// Live Google Calendar through the Calendar window's own sign-in (docs/how-it-works.md): copies the cookie store of the firefoxpwa
/// profile, takes the web client's public key from the calendar page and calls the web endpoint the calendar page itself uses.
/// No OAuth client, no Google Cloud project. Cookies and keys are never printed or logged. Same steps as the Mac app's GoogleSession.swift.
/// NOT TESTED AGAINST GOOGLE on Linux (it needs the owner's sign-in); the parsing is tested with made-up JSON.
/// </summary>
public sealed class LiveProvider : IEventProvider
{
    public string Name => "calendar-app";
    readonly CalendarRegistry _registry;
    static readonly HttpClient Http = new(new SocketsHttpHandler { UseCookies = false, AllowAutoRedirect = false }) { Timeout = TimeSpan.FromSeconds(20) };
    const string UserAgent = "Mozilla/5.0 (X11; Linux x86_64; rv:161.0) Gecko/20100101 Firefox/161.0";
    static string KeyFile => Path.Combine(Env.ConfigDir, "web-key");
    public LiveProvider(CalendarRegistry r) { _registry = r; }

    sealed record Session(string Header, string Sapisid);

    // ---- the cookie store (copy, never the live database) ----
    static string? ProfileDir()
    {
        if (Environment.GetEnvironmentVariable("NEXTCAL_PROFILE_DIR") is { Length: > 0 } p) return p;
        var site = CalendarSetup.FindSite(); if (site == null) return null;
        var dir = Path.Combine(CalendarSetup.PwaBase, "profiles", site.ProfileId);
        return File.Exists(Path.Combine(dir, "cookies.sqlite")) ? dir : null;
    }

    static Session ReadCookies(string profile)
    {
        var tmp = Directory.CreateTempSubdirectory("calendar-desk-");
        try
        {
            File.SetUnixFileMode(tmp.FullName, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
            foreach (var f in new[] { "cookies.sqlite", "cookies.sqlite-wal", "cookies.sqlite-shm" })
                if (File.Exists(Path.Combine(profile, f))) File.Copy(Path.Combine(profile, f), Path.Combine(tmp.FullName, f));
            var rows = Sqlite.Query(Path.Combine(tmp.FullName, "cookies.sqlite"),
                "SELECT name, value FROM moz_cookies WHERE host IN ('.google.com','calendar.google.com','.calendar.google.com') AND (expiry = 0 OR expiry > ?)",
                DateTimeOffset.UtcNow.ToUnixTimeSeconds());
            string sapisid = ""; var pairs = new List<string>();
            foreach (var (n, v) in rows) { pairs.Add($"{n}={v}"); if (n == "SAPISID") sapisid = v; }
            if (sapisid.Length == 0) throw new LiveException(LiveErrorKind.NotSignedIn, 0, "no SAPISID cookie");
            return new Session(string.Join("; ", pairs), sapisid);
        }
        catch (LiveException) { throw; }
        catch (Exception) { throw new LiveException(LiveErrorKind.LoginUnreadable, 0, "cannot read the cookie database"); }
        finally { try { tmp.Delete(true); } catch { } }
    }

    static string SapisidHash(string sapisid, string origin)
    {
        var ts = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        var h = SHA1.HashData(Encoding.UTF8.GetBytes($"{ts} {sapisid} {origin}"));
        return $"SAPISIDHASH {ts}_" + Convert.ToHexString(h).ToLowerInvariant();
    }

    // ---- HTTP ----
    static (int Status, string Body, string? Location) Send(HttpRequestMessage req)
    {
        try { using var r = Http.Send(req); using var s = new StreamReader(r.Content.ReadAsStream()); return ((int)r.StatusCode, s.ReadToEnd(), r.Headers.Location?.ToString()); }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or IOException) { throw new LiveException(LiveErrorKind.Offline, 0, e.Message); }
    }

    static List<string> DiscoverKeys(Session ck)
    {
        var req = new HttpRequestMessage(HttpMethod.Get, "https://calendar.google.com/calendar/u/0/r");
        req.Headers.TryAddWithoutValidation("Cookie", ck.Header); req.Headers.TryAddWithoutValidation("User-Agent", UserAgent);
        var (status, body, loc) = Send(req);
        if (status is >= 300 and < 400 && (loc ?? "").Contains("accounts.google.com")) throw new LiveException(LiveErrorKind.Http, 401, "redirected to the sign-in page");
        if (status != 200) throw new LiveException(LiveErrorKind.Http, status, "calendar page");
        return Regex.Matches(body, "AIza[0-9A-Za-z_\\-]{35}").Select(m => m.Value).Distinct().ToList();
    }

    static (int Status, JsonObject Json) Get(string url, string key, Session ck, int authuser = 0)
    {
        var req = new HttpRequestMessage(HttpMethod.Get, url + (url.Contains('?') ? "&" : "?") + "key=" + key);
        req.Headers.TryAddWithoutValidation("Cookie", ck.Header);
        req.Headers.TryAddWithoutValidation("Authorization", SapisidHash(ck.Sapisid, "https://calendar.google.com"));
        req.Headers.TryAddWithoutValidation("X-Goog-AuthUser", authuser.ToString());
        req.Headers.TryAddWithoutValidation("Origin", "https://clients6.google.com");
        req.Headers.TryAddWithoutValidation("X-Origin", "https://calendar.google.com");
        req.Headers.TryAddWithoutValidation("Referer", "https://calendar.google.com/");
        req.Headers.TryAddWithoutValidation("User-Agent", UserAgent);
        req.Headers.TryAddWithoutValidation("Accept", "application/json");
        var (status, body, _) = Send(req);
        JsonObject? j = null; try { j = JsonNode.Parse(body) as JsonObject; } catch { }
        return (status, j ?? new JsonObject());
    }

    // ---- parsing (made-up JSON in the tests) ----
    public static string? PrimaryAddress(JsonObject list) =>
        (list["items"] as JsonArray)?.OfType<JsonObject>().FirstOrDefault(i => i["primary"]?.GetValue<bool>() == true)?["id"]?.GetValue<string>();

    public static AccountInfo Info(string address, JsonObject list) => new(address,
        (list["items"] as JsonArray ?? new JsonArray()).OfType<JsonObject>().Where(c => c["id"] != null).Select(c =>
            new CalendarInfo(c["id"]!.GetValue<string>(), c["summaryOverride"]?.GetValue<string>() ?? c["summary"]?.GetValue<string>() ?? c["id"]!.GetValue<string>(),
                             c["backgroundColor"]?.GetValue<string>(), c["selected"]?.GetValue<bool>() == true)).ToList());

    public static Event? ParseEvent(CoreContext ctx, JsonObject it, CalendarInfo cal, string account, string source)
    {
        var status = it["status"]?.GetValue<string>(); var type = it["eventType"]?.GetValue<string>() ?? "default";
        if (status == "cancelled" || type == "workingLocation") return null;
        static (DateTimeOffset, bool)? When(JsonNode? n)
        {
            if (n is not JsonObject o) return null;
            if (o["dateTime"]?.GetValue<string>() is { } dt && DateTimeOffset.TryParse(dt, null, System.Globalization.DateTimeStyles.RoundtripKind, out var d)) return (d, false);
            if (o["date"]?.GetValue<string>() is { } ds && DateTime.TryParse(ds, null, System.Globalization.DateTimeStyles.None, out var day)) return (new DateTimeOffset(day, TimeZoneInfo.Local.GetUtcOffset(day)), true);
            return null;
        }
        if (When(it["start"]) is not { } s || When(it["end"]) is not { } e) return null;
        var response = Response.None;
        if ((it["attendees"] as JsonArray)?.OfType<JsonObject>().FirstOrDefault(a => a["self"]?.GetValue<bool>() == true)?["responseStatus"]?.GetValue<string>() is { } rs)
            response = rs switch { "accepted" => Response.Accepted, "tentative" => Response.Tentative, "needsAction" => Response.NeedsAction, "declined" => Response.Declined, _ => Response.None };
        var loc = it["location"]?.GetValue<string>() ?? ""; var desc = it["description"]?.GetValue<string>() ?? "";
        Url? join = Url.Parse(it["hangoutLink"]?.GetValue<string>());
        if (join == null && (it["conferenceData"]?["entryPoints"] as JsonArray)?.OfType<JsonObject>().FirstOrDefault(p => p["entryPointType"]?.GetValue<string>() == "video")?["uri"]?.GetValue<string>() is { } uri) join = Url.Parse(uri);
        join ??= Links.FindJoinUrl(loc + "\n" + desc);
        var attachments = (it["attachments"] as JsonArray ?? new JsonArray()).OfType<JsonObject>().Where(a => a["fileUrl"] != null)
            .Select(a => (a["title"]?.GetValue<string>() ?? "", a["fileUrl"]!.GetValue<string>())).ToList();
        return new Event
        {
            Uid = it["iCalUID"]?.GetValue<string>() ?? it["id"]?.GetValue<string>() ?? Guid.NewGuid().ToString(),
            Title = it["summary"]?.GetValue<string>() ?? "(No title)", Start = s.Item1, End = e.Item1, AllDay = s.Item2,
            JoinUrl = join, Location = loc, Source = source, PageUrl = Links.EventPageUrl(ctx, it["htmlLink"]?.GetValue<string>(), s.Item1),
            Links = Links.Extract(desc, loc, attachments),
            Origin = new EventOrigin { CalendarId = cal.Id, CalendarName = cal.Name, CalendarColor = cal.Color, Account = account, Response = response, OrganizerIsSelf = it["organizer"]?["self"]?.GetValue<bool>() == true, EventType = type },
        };
    }

    // ---- the read ----
    public List<Event> Fetch(CoreContext ctx, DateTimeOffset from, DateTimeOffset to)
    {
        var profile = ProfileDir() ?? throw new LiveException(LiveErrorKind.NotSignedIn, 0, "no Calendar app profile");
        var ck = ReadCookies(profile);
        const string listUrl = "https://clients6.google.com/calendar/v3/users/me/calendarList?minAccessRole=reader&maxResults=250";
        var key = File.Exists(KeyFile) ? File.ReadAllText(KeyFile).Trim() : "";
        JsonObject? list = null; int last = 0;
        if (key.Length > 0)
        {
            var (s, j) = Get(listUrl, key, ck);
            if (s == 200) list = j; else last = s;
            if (s == 429) throw new LiveException(LiveErrorKind.Http, 429, "calendar list");
        }
        if (list == null)
            foreach (var k in DiscoverKeys(ck))
            {
                var (s, j) = Get(listUrl, k, ck);
                if (s == 200) { key = k; list = j; Directory.CreateDirectory(Env.ConfigDir); File.WriteAllText(KeyFile, k); File.SetUnixFileMode(KeyFile, UnixFileMode.UserRead | UnixFileMode.UserWrite); break; }
                last = s; if (s == 429) throw new LiveException(LiveErrorKind.Http, 429, "calendar list");
            }
        if (list == null) throw new LiveException(last == 0 ? LiveErrorKind.Changed : LiveErrorKind.Http, last, "could not read the calendar list (Google may have changed its web API)");

        // several accounts: index 0 as always; 1 to 5 (X-Goog-AuthUser) are looked for when the lists are read. NOT TESTED AGAINST GOOGLE.
        var lists = new Dictionary<int, JsonObject> { [0] = list };
        var found = AccountDiscovery.Discover(i =>
        {
            if (i == 0) return new AccountAnswer(200, PrimaryAddress(list));
            try
            {
                var (s, j) = Get(listUrl, key, ck, i);
                if (s == 429) throw new LiveException(LiveErrorKind.Http, 429, "calendar list");
                if (s == 200) lists[i] = j;
                return new AccountAnswer(s, s == 200 ? PrimaryAddress(j) : null);
            }
            catch (LiveException e) when (e.Status == 429) { throw; }
            catch { return new AccountAnswer(0, null); }
        });
        var accounts = found.Accounts.Select(a => (Info: Info(a.Address, lists.GetValueOrDefault(a.Index) ?? new JsonObject()), a.Index)).ToList();
        if (accounts.Count == 1) accounts[0] = (Info(PrimaryAddress(list) ?? "", list), 0);
        _registry.SetAccounts(accounts.Select(a => a.Info).ToList());

        var output = new List<Event>();
        foreach (var (acct, authIndex) in accounts)
        {
            bool signedOut = false;
            foreach (var cal in acct.Calendars)
            {
                if (!(acct.Address.Length == 0 ? cal.GoogleSelected : _registry.Choices.IsTicked(acct.Address, cal.Id))) continue;   // ticked calendars only
                if (signedOut) break;
                string? page = null;
                do
                {
                    var url = $"https://clients6.google.com/calendar/v3/calendars/{Url.PctEncode(cal.Id)}/events?singleEvents=true&orderBy=startTime&maxResults=250" +
                              $"&timeMin={Url.PctEncode(from.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"))}&timeMax={Url.PctEncode(to.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"))}" +
                              (page != null ? "&pageToken=" + Url.PctEncode(page) : "");
                    var (status, body) = Get(url, key, ck, authIndex);
                    if (authIndex > 0 && status is 401 or 403) { signedOut = true; break; }
                    if (status != 200) throw new LiveException(LiveErrorKind.Http, status, "events");
                    foreach (var it in (body["items"] as JsonArray ?? new JsonArray()).OfType<JsonObject>())
                        if (ParseEvent(ctx, it, cal, acct.Address, Name) is { } ev) output.Add(ev);
                    page = body["nextPageToken"]?.GetValue<string>();
                } while (page != null);
            }
        }
        return output;
    }
}

/// <summary>The little of SQLite this needs, through the system's libsqlite3 (always on Ubuntu): read-only queries on a copy of the cookie store.</summary>
static class Sqlite
{
    const string Lib = "libsqlite3.so.0";
    [DllImport(Lib)] static extern int sqlite3_open_v2([MarshalAs(UnmanagedType.LPUTF8Str)] string file, out IntPtr db, int flags, IntPtr vfs);
    [DllImport(Lib)] static extern int sqlite3_close(IntPtr db);
    [DllImport(Lib)] static extern int sqlite3_prepare_v2(IntPtr db, [MarshalAs(UnmanagedType.LPUTF8Str)] string sql, int n, out IntPtr stmt, IntPtr tail);
    [DllImport(Lib)] static extern int sqlite3_bind_int64(IntPtr stmt, int i, long v);
    [DllImport(Lib)] static extern int sqlite3_step(IntPtr stmt);
    [DllImport(Lib)] static extern IntPtr sqlite3_column_text(IntPtr stmt, int col);
    [DllImport(Lib)] static extern int sqlite3_finalize(IntPtr stmt);

    public static List<(string, string)> Query(string file, string sql, long arg)
    {
        if (sqlite3_open_v2(file, out var db, 2 /* READWRITE: the copy may need its WAL replayed */, IntPtr.Zero) != 0) throw new IOException("open");
        try
        {
            if (sqlite3_prepare_v2(db, sql, -1, out var st, IntPtr.Zero) != 0) throw new IOException("prepare");
            try
            {
                sqlite3_bind_int64(st, 1, arg);
                var rows = new List<(string, string)>();
                while (sqlite3_step(st) == 100)
                    rows.Add((Marshal.PtrToStringUTF8(sqlite3_column_text(st, 0)) ?? "", Marshal.PtrToStringUTF8(sqlite3_column_text(st, 1)) ?? ""));
                return rows;
            }
            finally { sqlite3_finalize(st); }
        }
        finally { sqlite3_close(db); }
    }
}

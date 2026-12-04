using System.Text.Json;
using System.Text.Json.Nodes;

namespace CalendarDesk.Core;

public sealed record CalendarInfo(string Id, string Name, string? Color, bool GoogleSelected);
public sealed record AccountInfo(string Address, List<CalendarInfo> Calendars);

public static class CalendarRules
{
    /// <summary>Holidays and birthdays start unticked (the id ENDS with these).</summary>
    public static bool StartsUnticked(string id) => id.EndsWith("#holiday@group.v.calendar.google.com") || id.EndsWith("#contacts@group.v.calendar.google.com");
    public static bool FirstTick(string id, bool googleSelected) => googleSelected && !StartsUnticked(id);
    public const double KeepDays = 30;
}

public static class AccountLabels
{
    /// <summary>"a@example.com" becomes "a". When two shown accounts share the short name, both show the full address.</summary>
    public static Dictionary<string, string> Make(IEnumerable<string> addresses)
    {
        var list = addresses.ToList();
        static string Short(string a) { var i = a.IndexOf('@'); return i < 0 ? a : a[..i]; }
        var count = new Dictionary<string, int>();
        foreach (var a in list) count[Short(a)] = count.GetValueOrDefault(Short(a)) + 1;
        var o = new Dictionary<string, string>();
        foreach (var a in list) o[a] = count[Short(a)] > 1 ? a : Short(a);
        return o;
    }

    public static (double R, double G, double B)? ColorFromHex(string? s)
    {
        var h = s?.Trim(); if (string.IsNullOrEmpty(h)) return null;
        if (h.StartsWith('#')) h = h[1..];
        if (h.Length != 6 || !int.TryParse(h, System.Globalization.NumberStyles.HexNumber, null, out var v)) return null;
        return (((v >> 16) & 255) / 255.0, ((v >> 8) & 255) / 255.0, (v & 255) / 255.0);
    }
}

/// <summary>The person's choices (calendars.json): ticked or not, per account address and calendar id. A signed-out account keeps its ticks for 30 days.</summary>
public sealed class CalendarChoices
{
    readonly CoreContext _ctx;
    readonly object _lock = new();
    readonly Dictionary<string, (double LastSeen, Dictionary<string, bool> Ticks)> _accounts = new();
    string FilePath => Path.Combine(_ctx.ConfigDir, "calendars.json");

    public CalendarChoices(CoreContext ctx) { _ctx = ctx; Load(); }

    void Load()
    {
        try
        {
            if (!File.Exists(FilePath)) return;
            var j = JsonNode.Parse(File.ReadAllText(FilePath)) as JsonObject;
            if (j?["accounts"] is not JsonObject accs) return;   // missing or damaged: nothing chosen yet
            foreach (var (addr, v) in accs)
            {
                if (v is not JsonObject o) continue;
                var ticks = new Dictionary<string, bool>();
                if (o["calendars"] is JsonObject cals) foreach (var (id, t) in cals) if (t is JsonValue tv && tv.TryGetValue<bool>(out var b)) ticks[id] = b;
                double seen = 0; if (o["lastSeen"] is JsonValue sv && sv.TryGetValue<double>(out var d)) seen = d;
                _accounts[addr] = (seen, ticks);
            }
        }
        catch (Exception e) when (e is JsonException or IOException or InvalidOperationException) { _accounts.Clear(); }
    }

    void Save()
    {
        var accs = new JsonObject();
        foreach (var (a, v) in _accounts.OrderBy(x => x.Key, StringComparer.Ordinal))
        {
            var cals = new JsonObject();
            foreach (var (id, t) in v.Ticks.OrderBy(x => x.Key, StringComparer.Ordinal)) cals[id] = t;
            accs[a] = new JsonObject { ["lastSeen"] = v.LastSeen, ["calendars"] = cals };
        }
        var root = new JsonObject { ["version"] = 1, ["accounts"] = accs };
        PrivateFile.Write(_ctx, FilePath, root.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
    }

    public bool IsTicked(string account, string id)
    {
        lock (_lock) return _accounts.TryGetValue(account, out var a) && a.Ticks.TryGetValue(id, out var t) ? t : !CalendarRules.StartsUnticked(id);
    }

    public void SetTicked(string account, string id, bool on)
    {
        lock (_lock)
        {
            var a = _accounts.TryGetValue(account, out var cur) ? cur : (_ctx.Now.ToUnixTimeSeconds(), new Dictionary<string, bool>());
            a.Item2[id] = on; _accounts[account] = a; Save();
        }
    }

    /// <summary>First-seen calendars get their default; later changes of Google's tick do not override; accounts that are gone keep their ticks for 30 days.</summary>
    public void Register(IEnumerable<AccountInfo> list, DateTimeOffset t)
    {
        lock (_lock)
        {
            bool changed = false; var present = new HashSet<string>();
            double ts = t.ToUnixTimeSeconds();
            foreach (var acc in list.Where(a => a.Address.Length > 0))
            {
                present.Add(acc.Address);
                var a = _accounts.TryGetValue(acc.Address, out var cur) ? cur : (0, new Dictionary<string, bool>());
                foreach (var c in acc.Calendars) if (!a.Item2.ContainsKey(c.Id)) { a.Item2[c.Id] = CalendarRules.FirstTick(c.Id, c.GoogleSelected); changed = true; }
                if (a.Item1 != ts) { a.Item1 = ts; changed = true; }
                _accounts[acc.Address] = a;
            }
            foreach (var (addr, v) in _accounts.ToList())
                if (!present.Contains(addr) && ts - v.LastSeen > CalendarRules.KeepDays * 86400) { _accounts.Remove(addr); changed = true; }
            if (changed) Save();
        }
    }

    /// <summary>Accounts with ticks kept but not signed in now: address and whole days left.</summary>
    public List<(string Address, int DaysLeft)> KeptAccounts(IEnumerable<string> excluding, DateTimeOffset t)
    {
        var ex = excluding.ToHashSet();
        lock (_lock)
            return _accounts.Where(a => !ex.Contains(a.Key))
                .Select(a => (a.Key, Math.Max(0, (int)Math.Ceiling(CalendarRules.KeepDays - (t.ToUnixTimeSeconds() - a.Value.LastSeen) / 86400))))
                .OrderBy(a => a.Key, StringComparer.Ordinal).ToList();
    }
}

/// <summary>Settings-folder files are private to the person (on Windows: the per-user folder; on Unix: mode 600).</summary>
public static class PrivateFile
{
    /// <summary>Written to a new file in the same folder (mode 600 from the first byte on Unix), then renamed into place: a reader never
    /// sees half a file and the contents are never readable by others, not even for a moment.</summary>
    public static void Write(CoreContext ctx, string path, string text)
    {
        var dir = Path.GetDirectoryName(path)!;
        Directory.CreateDirectory(dir);
        var tmp = Path.Combine(dir, "." + Path.GetFileName(path) + "." + Guid.NewGuid().ToString("N") + ".tmp");
        try
        {
            var options = new FileStreamOptions { Mode = FileMode.CreateNew, Access = FileAccess.Write, Share = FileShare.None };
            if (!OperatingSystem.IsWindows()) options.UnixCreateMode = UnixFileMode.UserRead | UnixFileMode.UserWrite;
            using (var f = new FileStream(tmp, options)) f.Write(new System.Text.UTF8Encoding(false).GetBytes(text));
            File.Move(tmp, path, overwrite: true);
        }
        catch { try { File.Delete(tmp); } catch (IOException) { } throw; }
    }
}

/// <summary>NEXTCAL_ICS_FILES="path|Calendar|address|#rrggbb[|id];...": each file is one calendar of the account with that address.</summary>
public sealed record FakeCalendar(string Path, string Name, string Address, string? Color, string Id);

public static class FakeAccounts
{
    public static List<FakeCalendar> Parse(string s)
    {
        var o = new List<FakeCalendar>();
        foreach (var part in s.Split(';', StringSplitOptions.RemoveEmptyEntries))
        {
            var f = part.Split('|').Select(x => x.Trim()).ToArray();
            if (f.Length < 3 || f[0].Length == 0 || f[2].Length == 0) continue;
            var name = f[1].Length == 0 ? System.IO.Path.GetFileName(f[0]) : f[1];
            var color = f.Length > 3 && f[3].Length > 0 ? f[3] : null;
            var id = f.Length > 4 && f[4].Length > 0 ? f[4] : name;
            o.Add(new FakeCalendar(f[0], name, f[2], color, id));
        }
        return o;
    }

    public static List<AccountInfo> Accounts(IEnumerable<FakeCalendar> cals)
    {
        var o = new List<AccountInfo>();
        foreach (var c in cals)
        {
            var info = new CalendarInfo(c.Id, c.Name, c.Color, true);
            var i = o.FindIndex(a => a.Address == c.Address);
            if (i >= 0) o[i].Calendars.Add(info); else o.Add(new AccountInfo(c.Address, new() { info }));
        }
        return o;
    }
}

public sealed record AccountAnswer(int Status, string? Address);
public sealed record Discovery(List<(int Index, string Address)> Accounts, int? StoppedAt, string Reason);

public static class AccountDiscovery
{
    /// <summary>Indexes 0 to 5. Index 0 is always an account (even without a known address). From index 1 on, the first answer that is not 200,
    /// has no address, or repeats an address ends the search. Accounts are keyed by address.</summary>
    public static Discovery Discover(Func<int, AccountAnswer> ask, int maxIndex = 6)
    {
        var found = new List<(int, string)>(); var seen = new HashSet<string>();
        for (int i = 0; i < maxIndex; i++)
        {
            var a = ask(i);
            if (i == 0)
            {
                var addr = a.Address ?? "";
                found.Add((0, addr)); seen.Add(addr.ToLowerInvariant());
                if (addr.Length == 0) return new Discovery(found, 1, "no address for index 0: one account");
                continue;
            }
            if (a.Status != 200) return new Discovery(found, i, $"index {i} answered {a.Status}");
            if (string.IsNullOrEmpty(a.Address)) return new Discovery(found, i, $"index {i} has no address");
            if (!seen.Add(a.Address.ToLowerInvariant())) return new Discovery(found, i, $"index {i} repeats an address");
            found.Add((i, a.Address));
        }
        return new Discovery(found, null, $"all {maxIndex} indexes answered");
    }

    /// <summary>One answer of an account past index 0. A refusal to slow down (429) and a network failure end the whole read (no network is not
    /// "no more accounts": a partial list must never replace the saved one); any other failure means there is no such account.</summary>
    public static AccountAnswer Ask(Func<AccountAnswer> request)
    {
        try { return request(); }
        catch (LiveException e) when (e.Status == 429) { throw; }
        catch (Exception e) when (Loader.IsNetworkFailure(e)) { throw; }
        catch (Exception) { return new AccountAnswer(0, null); }
    }

    /// <summary>"200:a@example.com,200:b@example.org,401": the answer of each index (tests, no network).</summary>
    public static List<AccountAnswer> FakeAnswers(string spec) =>
        spec.Split(',', StringSplitOptions.RemoveEmptyEntries).Select(part =>
        {
            var f = part.Split(':', 2).Select(x => x.Trim()).ToArray();
            return new AccountAnswer(int.TryParse(f[0], out var s) ? s : 401, f.Length > 1 ? f[1] : null);
        }).ToList();
}

/// <summary>What the app knows right now: the accounts of the latest read, their ticks, and the helpers that depend on both.</summary>
public sealed class CalendarRegistry
{
    readonly CoreContext _ctx;
    public CalendarChoices Choices { get; }
    List<AccountInfo> _live = new();
    public List<FakeCalendar>? Fake { get; set; }
    bool _registeredFake;
    /// <summary>The live list is read again at most every 30 minutes.</summary>
    public static readonly TimeSpan ListMaxAge = TimeSpan.FromMinutes(30);

    public CalendarRegistry(CoreContext ctx) { _ctx = ctx; Choices = new CalendarChoices(ctx); }

    public List<AccountInfo> Accounts
    {
        get
        {
            if (Fake != null)
            {
                var a = FakeAccounts.Accounts(Fake);
                if (!_registeredFake) { _registeredFake = true; Choices.Register(a, _ctx.Now); }
                return a;
            }
            return _live;
        }
    }

    public void SetAccounts(List<AccountInfo> list)
    {
        if (Fake == null) _live = list; else _registeredFake = true;
        Choices.Register(list, _ctx.Now);
    }

    /// <summary>After a restart with no network: the accounts and calendars the saved meetings came from, so the rows keep their account dots and
    /// short labels. Only when nothing is known yet; it is not a read (the next read still finds the accounts), and it registers no ticks.
    /// <paramref name="order"/>: the addresses in the order of the read that was saved.</summary>
    public void SeedFromSaved(IEnumerable<Event> events, IEnumerable<string>? order = null)
    {
        if (Fake != null || _live.Count > 0) return;
        var rank = (order ?? Array.Empty<string>()).Select((a, i) => (a, i)).GroupBy(x => x.a).ToDictionary(g => g.Key, g => g.First().i);
        var list = new List<AccountInfo>();
        foreach (var g in events.Where(e => e.Account.Length > 0).GroupBy(e => e.Account).OrderBy(g => rank.GetValueOrDefault(g.Key, int.MaxValue)))
        {
            var cals = g.GroupBy(e => e.CalendarId).Select(c => new CalendarInfo(c.Key, c.First().Origin.CalendarName, c.First().Origin.CalendarColor, true)).ToList();
            list.Add(new AccountInfo(g.Key, cals));
        }
        _live = list;
    }

    public int AccountCount => Accounts.Count(a => a.Address.Length > 0);
    public List<AccountInfo> TickedAccounts => Accounts.Where(a => a.Calendars.Any(c => Choices.IsTicked(a.Address, c.Id))).ToList();
    public int OrderOf(string account) { var i = Accounts.FindIndex(a => a.Address == account); return i < 0 ? int.MaxValue : i; }

    // ---- Links carry the account by address, never by index ----

    bool AccountLinksApply(Event e) => e.Account.Length > 0 && AccountCount >= 2;

    static Url WithAuthUser(Url url, string address, bool dropIndex)
    {
        var path = url.RawPath;
        if (dropIndex) path = path.Replace("/calendar/u/0/", "/calendar/");
        var items = (url.Query ?? "").Split('&', StringSplitOptions.RemoveEmptyEntries)
            .Where(p => Url.Decode(p.Split('=', 2)[0]) != "authuser").ToList();
        items.Add("authuser=" + address);
        var s = $"{url.Scheme}://{url.Host}{path}?{string.Join("&", items)}" + (url.Fragment != null ? "#" + url.Fragment : "");
        return Url.Parse(s) ?? url;
    }

    /// <summary>The Join address of a meeting; for Google Meet with authuser=&lt;address&gt; of the meeting's account.</summary>
    public Url? AccountJoinUrl(Event e)
    {
        if (e.JoinUrl is not { } u) return null;
        if (!AccountLinksApply(e) || (u.Host ?? "").ToLowerInvariant() != "meet.google.com") return u;
        return WithAuthUser(u, e.Account, false);
    }

    /// <summary>The event page in the Calendar window, with the meeting's account.</summary>
    public Url? AccountPageUrl(Event e)
    {
        if (!AccountLinksApply(e)) return e.PageUrl;
        var b = e.PageUrl ?? Links.WeekViewUrl(_ctx, null, e.Start);
        return b == null ? null : WithAuthUser(b, e.Account, true);
    }

    /// <summary>Keeps only meetings of ticked calendars and merges the same meeting seen on two accounts. Declined meetings never show
    /// (but count while choosing the account: a copy accepted elsewhere wins). Sorted by start.</summary>
    public List<Event> ApplyCalendarChoices(IEnumerable<Event> events)
    {
        static int Rank(Response r) => r switch { Response.Accepted => 5, Response.Tentative => 4, Response.NeedsAction => 3, Response.None => 2, _ => 1 };
        bool Beats(Event a, Event b)
        {
            if (Rank(a.Response) != Rank(b.Response)) return Rank(a.Response) > Rank(b.Response);
            if (a.Origin.OrganizerIsSelf != b.Origin.OrganizerIsSelf) return a.Origin.OrganizerIsSelf;
            return OrderOf(a.Account) < OrderOf(b.Account);
        }
        var order = new List<string>(); var best = new Dictionary<string, Event>();
        foreach (var e in events.Where(e => e.Account.Length == 0 || e.CalendarId.Length == 0 || Choices.IsTicked(e.Account, e.CalendarId)))
        {
            var k = e.MeetingKey;
            if (best.TryGetValue(k, out var cur)) { if (Beats(e, cur)) best[k] = e; }
            else { best[k] = e; order.Add(k); }
        }
        return order.Select(k => best[k]).Where(e => e.Response != Response.Declined).OrderBy(e => e.Start).ToList();
    }
}

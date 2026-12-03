using System.Globalization;
using System.Text;
using CalendarDesk.Core;

namespace CalendarDesk.Core.Tests;

/// <summary>The text modes of the Mac binary (--dump, --menu, --join-table, --click-all, ...), rewritten over the C# core. The Mac golden files are the contract.</summary>
public static class Reports
{
    static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

    // ---- --dump ----
    public static List<string> Dump(Scenario s)
    {
        var r = s.Load();
        var o = new List<string>();
        foreach (var e in r.Errors) o.Add($"error: {e}");
        o.Add($"source: {r.Source ?? "none"}, events: {r.Events?.Count ?? 0}");
        foreach (var e in r.Events ?? new())
        {
            var d = s.Ctx.ToLocal(e.Start);
            var full = d.ToString("ddd yyyy-MM-dd HH:mm", Inv);
            var when = e.AllDay ? full[..14] + "all-day" : full + "-" + s.Ctx.ToLocal(e.End).ToString("HH:mm", Inv);
            var line = $"{when}  {e.Title}" + (e.JoinUrl != null ? $"  [join: {e.JoinUrl.Host ?? "?"}]" : "");
            if (e.Account.Length > 0)
                line += $"  {{{e.CalendarName} · {e.Account}{(e.Response == Response.None ? "" : " · " + e.Response.Name())}{(e.EventType == "default" ? "" : " · " + e.EventType)}}}";
            o.Add(line);
            foreach (var l in e.Links) o.Add($"    - {l.Title} <{l.Url.Host}> ({l.Symbol})");
        }
        return o;
    }

    // ---- --menu ----
    public static MenuInput MenuInputFor(Scenario s, LoadResult r, bool setUpPending = false) => new()
    {
        Events = r.Events ?? new(), LastUpdated = r.Events != null ? s.Ctx.Now : null, LastError = r.Problem, Source = r.Source, SetUpPending = setUpPending,
    };

    public static List<string> Menu(Scenario s, LoadResult? loaded = null, bool setUpPending = false)
    {
        var r = loaded ?? s.Load();
        var input = MenuInputFor(s, r, setUpPending);
        var look = MenuBuilder.Look(s.Ctx, input);
        return MenuText.Render(look, MenuBuilder.Build(s.Ctx, s.Registry, input));
    }

    // ---- --join-table ----
    public static List<string> JoinTable(Scenario s)
    {
        var day = s.Ctx.StartOfDay(s.Ctx.Now);
        var events = (Loader.Load(s.Ctx, s.Registry, s.Providers(), day, day.AddSeconds(86400)).Events ?? new()).OrderBy(e => e.Start).ToList();
        return events.Select(e =>
        {
            var join = e.JoinUrl != null ? $"Join {Links.CallServiceName(e.JoinUrl)} -> {e.JoinUrl.AbsoluteString}" : "no Join button";
            var docs = e.Links.Count == 0 ? "" : " | links: " + string.Join(", ", e.Links.Select(l => l.Url.AbsoluteString));
            return $"{e.Title}: {join}{docs}";
        }).ToList();
    }

    // ---- --link-routes ----
    public static List<string> LinkRoutes()
    {
        var o = new List<string> { "# links of an event (documents, pages): where a click goes" };
        var links = new[]
        {
            "https://docs.google.com/document/d/abc/edit", "https://drive.google.com/file/d/abc/view", "https://sheets.google.com/x",
            "https://meet.google.com/aaa-bbbb-ccc", "https://g.co/meet/x", "https://lh3.googleusercontent.com/a",
            "https://github.com/org/repo", "https://www.notion.so/page", "https://example.com/a?b=c", "http://example.com/plain",
            "https://google.com.evil.example/x", "https://notgoogle.com/x", "https://evilgoogle.com/x", "https://GOOGLE.com/UPPER",
            "javascript:alert(1)", "JavaScript:alert(1)", "file:///etc/passwd", "data:text/html,hi", "ftp://example.com/x",
            "mailto:a@example.com", "tel:+84123456789", "zoommtg://zoom.us/join?confno=1", "slack://channel?id=1", "https:///nohost", "https://",
            "example.com/no-scheme", "https://example.com/" + new string('a', Links.LongestLink),
            "https://docs.google.com/document/d/" + new string('b', 3000),
        };
        foreach (var l in links)
        {
            var shown = l.Length > 60 ? l[..40] + $"… ({l.Length} characters)" : l;
            var route = Url.Parse(l) is { } u ? Links.RouteName(Links.Route(u)) : "refuse (not a valid address)";
            o.Add($"{shown} -> {route}");
        }
        o.Add("empty text -> " + (Url.Parse("") is { } e ? Links.RouteName(Links.Route(e)) : "refuse (not a valid address)"));
        o.Add("# call links: which pages get a Join button, and where Join goes");
        foreach (var c in new[]
        {
            "https://meet.google.com/aaa-bbbb-ccc", "https://us02web.zoom.us/j/123456789?pwd=abc", "https://zoom.us/j/1", "https://teams.microsoft.com/l/meetup-join/x",
            "https://teams.live.com/meet/1", "https://acme.webex.com/meet/x", "https://whereby.com/room", "https://gotomeet.me/x",
            "https://zoom.us.evil.example/j/1", "https://evilzoom.us/j/1", "https://example.com/call", "https://slack.com/huddle/x", "https://calendar.google.com/calendar/event?eid=x",
        })
        {
            var u = Url.Parse(c)!;
            o.Add($"{c} -> " + (Links.IsJoinUrl(u) ? $"Join button, opens: {Links.RouteName(Links.Route(u))}" : "no Join button"));
        }
        o.Add("# a Join link is found in this text: " + (Links.FindJoinUrl("Agenda\nJoin: https://zoom.us/j/55. Notes https://example.com/x")?.AbsoluteString ?? "none"));
        o.Add("# first call link wins: " + (Links.FindJoinUrl("https://example.com https://teams.microsoft.com/l/a https://meet.google.com/b")?.AbsoluteString ?? "none"));
        return o;
    }

    // ---- --week-view-table ----
    public static List<string> WeekViews(Scenario s)
    {
        DateTimeOffset Iso(string t) => DateTimeOffset.Parse(t, Inv);
        DateTimeOffset Local(int y, int m, int d) => s.Ctx.FromLocal(new DateTime(y, m, d));
        const string b = "https://www.google.com/calendar/event?eid=";
        var cases = new (string, string?, DateTimeOffset)[]
        {
            ("normal event", b + "NWFiY2RlZjEyMyB1c2VyQGV4YW1wbGUuY29t", Iso("2026-12-01T09:45:00+07:00")),
            ("all-day event", b + "YWxsZGF5MTIzIHVzZXJAZXhhbXBsZS5jb20", Local(2026, 12, 2)),
            ("starts before midnight, ends after", b + "bmlnaHQxMjMgdXNlckBleGFtcGxlLmNvbQ", Iso("2026-12-01T23:00:00+07:00")),
            ("recurring, first instance", b + "cmVjdXJfMjAyNjEyMDFUMDI0NTAwWiB1c2VyQGV4YW1wbGUuY29t", Iso("2026-12-01T09:45:00+07:00")),
            ("recurring, next instance", b + "cmVjdXJfMjAyNjEyMDhUMDI0NTAwWiB1c2VyQGV4YW1wbGUuY29t", Iso("2026-12-08T09:45:00+07:00")),
            ("id with spaces, symbols and accents", b + "a%2Bb%2Fc%3D%20%C3%A9%C3%BC%26x%3Fy", Iso("2026-12-01T09:45:00+07:00")),
            ("id with Vietnamese letters", b + "%E1%BB%8Dp%E1%BA%A3n_%C4%91%E1%BB%8Bnh", Iso("2026-12-01T09:45:00+07:00")),
            ("the first of the year", b + "bmV3eWVhcg", Iso("2027-01-01T00:00:00+07:00")),
            ("same instant, late evening in Los Angeles", b + "bGF0ZQ", Iso("2026-12-02T14:30:00+07:00")),
            ("no id in the link", "https://www.google.com/calendar/event", Iso("2026-12-01T09:45:00+07:00")),
            ("empty id", b, Iso("2026-12-01T09:45:00+07:00")),
            ("no link at all (private address)", null, Iso("2026-12-01T09:45:00+07:00")),
        };
        return cases.Select(c =>
        {
            var url = Links.EventPageUrl(s.Ctx, c.Item2, c.Item3) ?? Links.WeekViewUrl(s.Ctx, null, c.Item3);
            return $"{c.Item1} | starts {s.Ctx.ToLocal(c.Item3).ToString("yyyy-MM-dd HH:mm", Inv)} ({s.Ctx.Zone.Id}) | {url?.AbsoluteString ?? "NO URL"}";
        }).ToList();
    }

    // ---- what a click opens (NEXTCAL_OPEN_LOG) ----
    /// <summary>The line a click would put in the open log: calendar-app pages and the default browser, unsafe links nowhere ("refused ...").</summary>
    public static string OpenLink(Url url) => Links.Route(url) switch
    {
        LinkRoute.CalendarApp => "calendar-app " + url.AbsoluteString,
        LinkRoute.Browser => url.AbsoluteString,
        _ => "refused " + Prefix(url.AbsoluteString, 80),
    };

    static string Prefix(string s, int n) => s.Length <= n ? s : s[..n];

    public static List<string> OpenLinkClicks()
    {
        var o = new List<string>();
        foreach (var u in new[]
        {
            "https://docs.google.com/document/d/abc/edit", "https://github.com/org/repo", "http://example.com/plain", "javascript:alert(1)", "JAVASCRIPT:alert(1)",
            "file:///etc/passwd", "data:text/html,hi", "slack://x", "https:///nohost", "no-scheme.example.com", "https://example.com/" + new string('a', 5000),
        })
        {
            var line = Url.Parse(u) is { } p ? Prefix(OpenLink(p), 60) : "(nothing opens)";
            o.Add($"{Prefix(u, 48)} -> {line}");
        }
        return o;
    }

    // ---- --click-all ----
    public static List<string> ClickAll(Scenario s)
    {
        var r = s.Load();
        var entries = MenuBuilder.Build(s.Ctx, s.Registry, MenuInputFor(s, r));
        var o = new List<string>();
        foreach (var m in entries.Where(m => !m.Separator))
        {
            switch (m.Action)
            {
                case MenuAction.OpenEvent when m.IsEventRow:
                    o.Add($"row  {m.Title} -> calendar-app {m.Target?.AbsoluteString}");
                    if (m.JoinUrl != null) o.Add($"join {m.Title} -> {OpenLink(m.JoinUrl)}");
                    break;
                case MenuAction.OpenLink: o.Add($"link {m.Title} -> {OpenLink(m.Target!)}"); break;
                case MenuAction.OpenEvent: o.Add($"more {m.Title} -> calendar-app {m.Target?.AbsoluteString}"); break;
                case MenuAction.Join: o.Add($"menu {m.Title} -> {OpenLink(m.JoinUrl!)}"); break;
                case MenuAction.OpenCalendar: o.Add($"menu {m.Title} -> calendar-app (bring to front)"); break;
            }
        }
        return o;
    }

    // ---- --brand-links ----
    public static List<string> BrandLinkLines() => BrandLinks.All.Select(l => $"{l.Id}  {l.Url.AbsoluteString}").ToList();

    // ---- --status-lines ----
    public static List<string> StatusLines() => Plain.All.Select(t => $"{t.Length,2}  {t}" + (t.Length > Plain.MaxLength ? "  TOO LONG" : "")).ToList();

    // ---- accounts ----
    public static List<string> CalendarChoicesReport(Scenario s)
    {
        s.Load();   // registers the accounts, as a read does
        var accounts = s.Registry.Accounts;
        var o = new List<string>();
        foreach (var a in accounts)
        {
            o.Add($"account {a.Address}: signed in");
            foreach (var c in a.Calendars) o.Add($"  [{(s.Registry.Choices.IsTicked(a.Address, c.Id) ? "x" : " ")}] {c.Name} ({c.Id}) {c.Color ?? "-"}");
        }
        foreach (var k in s.Registry.Choices.KeptAccounts(accounts.Select(a => a.Address), s.Ctx.Now)) o.Add($"account {k.Address}: signed out, ticks kept, {k.DaysLeft} days left");
        return o;
    }

    public static List<string> AccountsDiscover(string answersSpec)
    {
        var answers = AccountDiscovery.FakeAnswers(answersSpec);
        var d = AccountDiscovery.Discover(i => i < answers.Count ? answers[i] : new AccountAnswer(401, null));
        var o = d.Accounts.Select(a => $"account {a.Index}: {(a.Address.Length == 0 ? "(no address)" : a.Address)}").ToList();
        o.Add($"accounts: {d.Accounts.Count}; {d.Reason}");
        return o;
    }

    /// <summary>--calendars-sim "untick Name; tick Name": plays ticks on the loaded data; prints the menu rows after each step and the reads asked.</summary>
    public static List<string> CalendarsSim(Scenario s, string steps)
    {
        var r = s.Load();
        var raw = r.Raw ?? r.Events ?? new();
        var events = r.Events ?? new();
        int readRequests = 0;
        var o = new List<string>();
        void Rows(string label)
        {
            var entries = MenuBuilder.Build(s.Ctx, s.Registry, new MenuInput { Events = events, LastUpdated = s.Ctx.Now, Source = r.Source });
            o.Add($"== {label}  (reads asked: {readRequests})");
            foreach (var m in entries.Where(m => m.IsEventRow)) o.Add("  " + m.Title);
        }
        Rows("start");
        foreach (var step in steps.Split(';').Select(x => x.Trim()))
        {
            var parts = step.Split(' ', 2);
            if (parts.Length != 2 || parts[0] is not ("tick" or "untick")) { o.Add($"?? {step}"); continue; }
            bool done = false;
            foreach (var a in s.Registry.Accounts) foreach (var c in a.Calendars.Where(c => c.Name == parts[1])) { s.Registry.Choices.SetTicked(a.Address, c.Id, parts[0] == "tick"); done = true; }
            if (!done) { o.Add($"?? no calendar named {parts[1]}"); continue; }
            events = s.Registry.ApplyCalendarChoices(raw);
            if (parts[0] == "tick") readRequests++;
            Rows(step);
        }
        return o;
    }
}

using System.Text;
using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>Each test reproduces one Mac golden file (shared/tests/expected/NAME.txt) from the C# core. Same scenario, same fixtures, same text.</summary>
public class GoldenTests
{
    static string Norm(string s) => s.Replace("\r\n", "\n").TrimEnd('\n') + "\n";

    static void Golden(string name, string actual)
    {
        // JOINKEY_WRITE_GOLDEN=1 writes a golden file that does not exist yet (to be read by hand before it is committed)
        if (!File.Exists(MacTests.Expected(name)) && Environment.GetEnvironmentVariable("JOINKEY_WRITE_GOLDEN") == "1") File.WriteAllText(MacTests.Expected(name), Norm(actual));
        var expected = Norm(File.ReadAllText(MacTests.Expected(name)));
        actual = Norm(actual);
        if (expected == actual) return;
        var e = expected.Split('\n'); var a = actual.Split('\n');
        var sb = new StringBuilder($"golden {name} differs\n");
        int shown = 0;
        for (int i = 0; i < Math.Max(e.Length, a.Length) && shown < 12; i++)
        {
            var el = i < e.Length ? e[i] : "<none>"; var al = i < a.Length ? a[i] : "<none>";
            if (el != al) { sb.Append($"  line {i + 1}\n    expected: {Show(el)}\n    actual:   {Show(al)}\n"); shown++; }
        }
        Assert.Fail(sb.ToString());
    }

    static string Show(string s) => string.Concat(s.Select(c => c < 32 || c > 126 ? $"\\u{(int)c:x4}" : c.ToString()));
    static void Golden(string name, IEnumerable<string> lines) => Golden(name, string.Join("\n", lines));

    // ---- calendar parsing and the menu text ----
    [Fact] public void DumpTue1Dec() { using var s = new Scenario("2026-12-01T09:00:00+07:00"); Golden("dump-tue-1-dec", Reports.Dump(s)); }
    [Fact] public void DumpThu10Dec() { using var s = new Scenario("2026-12-10T08:00:00+07:00"); Golden("dump-thu-10-dec", Reports.Dump(s)); }
    [Fact] public void DumpFirstTueJan() { using var s = new Scenario("2027-01-05T08:00:00+07:00"); Golden("dump-first-tue-jan", Reports.Dump(s)); }
    [Fact] public void Menu0900() { using var s = new Scenario(); Golden("menu-0900", Reports.Menu(s)); }
    [Fact] public void Menu1020Running() { using var s = new Scenario("2026-12-01T10:20:00+07:00"); Golden("menu-1020-running", Reports.Menu(s)); }
    [Fact] public void Menu1730NothingLeft() { using var s = new Scenario("2026-12-01T17:30:00+07:00"); Golden("menu-1730-nothing-left", Reports.Menu(s)); }
    [Fact] public void Menu12h() { using var s = new Scenario(h24: false); Golden("menu-12h", Reports.Menu(s)); }
    [Fact] public void MenuEmpty() { using var s = new Scenario("2026-12-01T08:00:00+07:00", ics: "empty.ics"); Golden("menu-empty", Reports.Menu(s)); }
    [Fact] public void MenuNotSetUp() { using var s = new Scenario(ics: null); Golden("menu-not-set-up", Reports.Menu(s, setUpPending: true)); }
    [Fact] public void MenuBrowse0800() { using var s = new Scenario("2026-12-01T08:00:00+07:00", ics: "browse.ics"); Golden("menu-browse-0800", Reports.Menu(s)); }
    [Fact] public void MenuBrowseAfterMidnight() { using var s = new Scenario("2026-12-02T00:10:00+07:00", ics: "browse.ics"); Golden("menu-browse-after-midnight", Reports.Menu(s)); }
    [Fact] public void MenuLongTitles()
    {
        var o = new List<string>();
        foreach (var t in new[] { "09:00", "10:20" }) { using var s = new Scenario($"2026-12-01T{t}:00+07:00", ics: "long-titles.ics"); o.Add($"== {t}"); o.AddRange(Reports.Menu(s)); }
        Golden("menu-long-titles", o);
    }
    [Fact] public void MenuSectionsByTime()
    {
        var o = new List<string>();
        foreach (var t in new[] { "00:00", "09:44", "09:45", "10:14", "10:15", "10:30", "14:59", "15:00", "16:59", "17:00", "23:59" })
        {
            using var s = new Scenario($"2026-12-01T{t}:00+07:00");
            o.Add($"== {t}");
            var lines = Reports.Menu(s); var cut = lines.FindIndex(l => l.StartsWith("  ------"));
            o.AddRange(lines.Take(cut).Where(l => !l.StartsWith("ICON")));
        }
        Golden("menu-sections-by-time", o);
    }
    [Fact] public void Menu50Events()
    {
        using var s = new Scenario("2026-12-01T08:00:00+07:00");
        var f = Path.Combine(s.Home, "many.ics");
        var sb = new StringBuilder("BEGIN:VCALENDAR\nVERSION:2.0\n");
        for (int n = 1; n <= 50; n++)
        {
            string d; int m;
            if (n <= 30) { d = "20261201"; m = (n - 1) * 5 + 540; } else { d = "20261202"; m = (n - 31) * 5 + 540; }
            sb.Append($"BEGIN:VEVENT\nUID:many{n}@test\nDTSTART;TZID=Asia/Ho_Chi_Minh:{d}T{m / 60:00}{m % 60:00}00\nDTEND;TZID=Asia/Ho_Chi_Minh:{d}T{(m + 5) / 60:00}{(m + 5) % 60:00}00\nSUMMARY:Event {n:00}\n");
            if (n % 3 == 0) sb.Append($"DESCRIPTION:https://zoom.us/j/{n}\n");
            sb.Append("END:VEVENT\n");
        }
        sb.Append("END:VCALENDAR\n");
        File.WriteAllText(f, sb.ToString());
        s.IcsFile = f;
        var outp = Reports.Menu(s);
        string Between(string from, string? to) { int a = outp.FindIndex(l => l.StartsWith(from)); int b = to == null ? outp.Count : outp.FindIndex(l => l.StartsWith(to)); return string.Join("\n", outp.Skip(a).Take(b - a + 1)); }
        bool Row(string l) => l.Length > 7 && l.StartsWith("  ") && char.IsDigit(l[2]) && char.IsDigit(l[3]) && l[4] == ':';
        int a0 = outp.FindIndex(l => l.StartsWith("  Today")), a1 = outp.FindIndex(l => l.StartsWith("  Tomorrow"));
        var lines = new List<string>
        {
            outp[0],
            $"rows under Today: {outp.Skip(a0).Take(a1 - a0 + 1).Count(Row)}",
            $"rows under Tomorrow: {outp.Skip(a1).Count(Row)}",
            $"Join buttons: {outp.Count(l => l.Contains("Join button"))}",
            $"first: {outp.First(l => l.Contains("Event 01"))}",
            "last of today: " + string.Join("\n", outp.Where(l => l.Contains("Event 30"))),
            "last of tomorrow: " + string.Join("\n", outp.Where(l => l.Contains("Event 50"))),
            $"clicks that open something: {Reports.ClickAll(s).Count(l => l.Contains("-> calendar-app") || l.Contains("-> https"))}",
        };
        Golden("menu-50-events", lines);
    }
    [Fact] public void IdleIcon()
    {
        var o = new List<string>();
        foreach (var t in new[] { "04:59", "05:00", "07:00", "12:00", "18:59", "19:00", "23:00" })
        {
            using var s = new Scenario($"2026-12-05T{t}:00+07:00");
            o.Add($"{t} " + string.Join(" ", Reports.Menu(s).Take(3)) + " ");
        }
        Golden("idle-icon", o);
    }
    [Fact] public void BrandLinksGolden() => Golden("brand-links", Reports.BrandLinkLines());
    [Fact] public void StatusLinesGolden() { Golden("status-lines", Reports.StatusLines()); Assert.DoesNotContain(Reports.StatusLines(), l => l.Contains("TOO LONG")); }

    [Fact] public void StatusLinePlain()
    {
        var o = new List<string>();
        var d = Path.Combine(Path.GetTempPath(), "cdesk-bad-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(d);
        File.WriteAllText(Path.Combine(d, "not-a-calendar.ics"), "this is not a calendar\n");
        foreach (var f in new[] { Path.Combine(d, "missing.ics"), Path.Combine(d, "not-a-calendar.ics") })
        {
            using var s = new Scenario(ics: f, home: Path.Combine(d, "home-" + Path.GetFileNameWithoutExtension(f)));
            var log = Path.Combine(s.Home, "manly-calendar.log");
            var r = s.Load(m => File.AppendAllText(log, m + "\n"));
            o.AddRange(Reports.Menu(s, r).Take(3));
            o.Add($"-- the detail is in the log, not in the menu: log mentions the file: {File.ReadAllLines(log).Count(l => l.Contains(Path.GetFileName(f)))}");
        }
        Golden("status-line-plain", o);
        Assert.DoesNotContain(o.Take(3), l => l.Contains('/'));
    }

    [Fact] public void AddressNotLogged()
    {
        using var s = new Scenario(ics: null);
        File.WriteAllText(Path.Combine(s.Home, "ics-url.txt"), "https://secretmarker.invalid/ical/SECRETMARKER-token/basic.ics\n");
        var log = Path.Combine(s.Home, "manly-calendar.log");
        var r = s.Load(m => File.AppendAllText(log, m + "\n"));
        var all = string.Join("\n", Reports.Menu(s, r)) + "\n" + (File.Exists(log) ? File.ReadAllText(log) : "");
        Golden("address-not-logged", new[] { $"log written: {(File.Exists(log) && new FileInfo(log).Length > 0 ? "yes" : "no")}", $"lines that contain the marker: {all.Split('\n').Count(l => l.Contains("secretmarker", StringComparison.OrdinalIgnoreCase))}" });
    }

    // ---- Join for every call service, links and routes ----
    [Fact] public void JoinProviders() { using var s = new Scenario("2026-12-01T06:00:00+07:00", ics: "call-providers.ics"); Golden("join-providers", Reports.JoinTable(s)); }
    [Fact] public void JoinProviderClicks()
    {
        using var s = new Scenario("2026-12-01T06:00:00+07:00", ics: "call-providers.ics");
        Golden("join-provider-clicks", Reports.ClickAll(s).Where(l => l.StartsWith("join ")));
    }
    [Fact] public void DocumentsNeverJoin()
    {
        using var s = new Scenario("2026-12-01T06:00:00+07:00", ics: "call-providers.ics");
        var docs = new[] { "Doc review", "Figma crit", "Notion notes", "Slack channel", "Zoom recording", "GoTo dashboard", "BlueJeans pricing", "Discord channel", "Teams file (not a call)", "Webex help (not a call)", "Teams new client chat (not a call)", "Zoom Docs (not a call)" };
        foreach (var l in Reports.JoinTable(s).Where(l => docs.Any(d => l.StartsWith(d + ":")))) Assert.Contains("no Join button", l);
    }
    [Fact] public void LinkRoutesGolden() => Golden("link-routes", Reports.LinkRoutes());
    [Fact] public void WeekViewHcm() { using var s = new Scenario(zone: "Asia/Ho_Chi_Minh"); Golden("week-view-hcm", Reports.WeekViews(s)); }
    [Fact] public void WeekViewLa() { using var s = new Scenario(zone: "America/Los_Angeles"); Golden("week-view-la", Reports.WeekViews(s)); }
    [Fact] public void OpenLinkClicksGolden()
    {
        var lines = Reports.OpenLinkClicks();
        Golden("open-link-clicks", lines);
        Assert.DoesNotContain(lines.Where(l => System.Text.RegularExpressions.Regex.IsMatch(l, "^(javascript|JAVASCRIPT|file|data|slack|https:///|no-scheme)")), l => !l.Contains("-> refused") && !l.Contains("nothing opens"));
    }
    [Fact] public void ClickAllSample() { using var s = new Scenario(); Golden("click-all-sample", Reports.ClickAll(s)); }
    [Fact] public void ClickAllBrowse()
    {
        using var s = new Scenario("2026-12-01T08:00:00+07:00", ics: "browse.ics");
        var lines = Reports.ClickAll(s);
        Golden("click-all-browse", lines);
        Assert.All(lines.Where(l => l.StartsWith("row ")), l => Assert.Contains("-> calendar-app https://calendar.google.com/calendar/u/0/r/week/", l));
        Assert.DoesNotContain(lines.Where(l => l.StartsWith("join ") && System.Text.RegularExpressions.Regex.IsMatch(l, "teams|webex|whereby|zoom")), l => l.Contains("calendar-app"));
        Assert.All(lines.Where(l => l.Contains("meet.google.com")), l => Assert.Contains("calendar-app", l));
    }

    // ---- several accounts and calendars ----
    const string A = "$FX/account-a.ics|Work|work@example.com|#4285f4", B = "$FX/account-b.ics|Personal|me@example.com|#0b8043";
    const string Hol = "$FX/holidays-vn.ics|Holidays in Vietnam|me@example.com|#33b679|en.vietnamese#holiday@group.v.calendar.google.com";
    const string Bday = "$FX/birthdays.ics|Birthdays|me@example.com|#8e24aa|addressbook#contacts@group.v.calendar.google.com";
    const string C = "$FX/account-c.ics|Family|me@example.org|#f4511e";
    static Scenario Acc(string files, string? home = null) => new(fakeFiles: files, home: home);

    [Fact] public void Acc01MergedList() { using var s = Acc($"{A};{B};{Hol}"); Golden("acc-01-merged-list", Reports.Menu(s)); }
    [Fact] public void Acc01MergedDump() { using var s = Acc($"{A};{B};{Hol}"); Golden("acc-01-merged-dump", Reports.Dump(s)); }
    [Fact] public void Acc02Untick()
    {
        using var s1 = Acc($"{A};{B}");
        var o = Reports.CalendarsSim(s1, "untick Personal; tick Personal");
        o.Add("-- Personal unticked in calendars.json, then a new start reads only Work:");
        using (var s2 = Acc($"{A};{B}", s1.Home)) Reports.CalendarsSim(s2, "untick Personal");
        using (var s3 = Acc($"{A};{B}", s1.Home)) o.AddRange(Reports.Dump(s3));
        Golden("acc-02-untick", o);
    }
    [Fact] public void Acc03FirstSeenTicks()
    {
        var all = $"{A};{B};{Hol};{Bday}";
        using var s1 = Acc(all);
        var o = new List<string> { "-- first time: holidays and birthdays off, the rest on" };
        o.AddRange(Reports.CalendarChoicesReport(s1));
        o.Add("-- the person ticks the holidays; a later read does not undo it");
        using (var s2 = Acc(all, s1.Home)) Reports.CalendarsSim(s2, "tick Holidays in Vietnam");
        using (var s3 = Acc(all, s1.Home)) o.AddRange(Reports.CalendarChoicesReport(s3));
        Golden("acc-03-first-seen-ticks", o);
    }
    [Fact] public void Acc04SameMeetingOnce() { using var s = Acc($"{B};{A}"); Golden("acc-04-same-meeting-once", Reports.Dump(s)); }
    [Fact] public void Acc05Discovery()
    {
        var o = new List<string>();
        foreach (var a in new[] { "200:a@example.com,200:b@example.org,401", "200:a@example.com,200:b@example.org,200:B@EXAMPLE.org,200:c@example.net", "200:a@example.com,401", "200:a@example.com,403",
                                  "200:a@example.com,200:b@example.org,200:c@example.net,200:d@example.com,200:e@example.com,200:f@example.com,200:g@example.com", "200" })
        { o.Add($"== {a}"); o.AddRange(Reports.AccountsDiscover(a)); }
        Golden("acc-05-discovery", o);
    }
    [Fact] public void Acc05LiveDegradesToOne() => Golden("acc-05-live-degrades-to-one", Reports.AccountsDiscover("200:me@example.com,429").Concat(Reports.AccountsDiscover("200:me@example.com,0")));
    [Fact] public void Acc06LinksByAddress()
    {
        using var s = Acc($"{A};{B}");
        var lines = Reports.ClickAll(s);
        Golden("acc-06-links-by-address", lines);
        Assert.DoesNotContain(lines, l => System.Text.RegularExpressions.Regex.IsMatch(l, "/u/[0-9]"));
    }
    [Fact] public void Acc07OneAccountUnchanged()
    {
        using var a = Acc("$FX/sample.ics|Calendar|me@example.com|#4285f4");
        using var b = new Scenario();
        Assert.Equal(Reports.Menu(b).Where(l => !l.StartsWith("  Updated")), Reports.Menu(a).Where(l => !l.StartsWith("  Updated")));
        Assert.Equal(Reports.ClickAll(b), Reports.ClickAll(a));
        Golden("acc-07-one-account-unchanged", new[] { "one account: same menu as without accounts", "one account: same links as without accounts" });
    }
    [Fact] public void Acc08AcceptedAccount() { using var s = Acc($"{A};{B}"); Golden("acc-08-accepted-account", Reports.Dump(s)); }
    [Fact] public void Acc08AccountChoiceTies()
    {
        var t = Path.Combine(Path.GetTempPath(), "cdesk-tie-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(t);
        var fx = MacTests.Fixture("account-b.ics");
        var b = File.ReadAllText(fx).Replace("ATTENDEE;PARTSTAT=ACCEPTED:mailto:me@example.com", "ATTENDEE;PARTSTAT=NEEDS-ACTION:mailto:me@example.com");
        File.WriteAllText(Path.Combine(t, "b.ics"), b);
        File.WriteAllText(Path.Combine(t, "c.ics"), b.Replace("ORGANIZER:mailto:boss@example.com", "ORGANIZER:mailto:me@example.com"));
        File.WriteAllText(Path.Combine(t, "d.ics"), File.ReadAllText(fx).Replace("PARTSTAT=ACCEPTED:mailto:me@example.com", "PARTSTAT=DECLINED:mailto:me@example.com"));
        List<string> Shared(string files) { using var s = Acc(files); return Reports.Dump(s).Where(l => l.Contains("Shared planning")).ToList(); }
        string P(string f) => $"{t.Replace('\\', '/')}/{f}|Personal|me@example.com|#0b8043";
        var o = new List<string> { "-- both not answered, Settings order A, B:" };
        o.AddRange(Shared($"{A};{P("b.ics")}"));
        o.Add("-- both not answered, Settings order B, A:"); o.AddRange(Shared($"{P("b.ics")};{A}"));
        o.Add("-- both not answered, B is the organizer, Settings order A, B:"); o.AddRange(Shared($"{A};{P("c.ics")}"));
        o.Add("-- declined on B, not answered on A:"); o.AddRange(Shared($"{A};{P("d.ics")}"));
        Golden("acc-08-account-choice-ties", o);
    }
    [Fact] public void Acc09SignedOutKeepsTicks()
    {
        using var s = Acc(A);
        File.WriteAllText(Path.Combine(s.Home, "calendars.json"), "{\"version\":1,\"accounts\":{\n \"gone@example.net\":{\"lastSeen\":1795917600,\"calendars\":{\"Old\":true,\"Other\":false}},\n \"ancient@example.net\":{\"lastSeen\":1792634400,\"calendars\":{\"Old\":true}}}}\n");
        using var s1 = Acc(A, s.Home);
        var o = Reports.Menu(s1).Where(l => System.Text.RegularExpressions.Regex.IsMatch(l, "^  [●0-9▸]")).ToList();
        o.AddRange(Reports.CalendarChoicesReport(s1));
        var json = File.ReadAllText(Path.Combine(s.Home, "calendars.json"));
        o.Add($"calendars.json keeps gone@example.net: {System.Text.RegularExpressions.Regex.Matches(json, "gone@example.net").Count}; drops ancient@example.net (40 days): {System.Text.RegularExpressions.Regex.Matches(json, "ancient@example.net").Count}");
        Golden("acc-09-signed-out-keeps-ticks", o);
    }
    [Fact] public void Acc11SameShortName() { using var s = Acc($"{B};{C}"); Golden("acc-11-same-short-name", Reports.Menu(s)); }

    // ---- reminders ----
    const string SOLO = "reminders-solo.ics", ALL = "reminders.ics";
    static string Rem(string ics, string steps, bool log = false, string now = "2026-12-01T09:00:00+07:00")
    {
        using var s = new Scenario(now, ics: ics);
        return string.Join("\n", PlanRunner.Run(s, steps, log)) + "\n";
    }
    static void RemGolden(string name, params string[] parts) => Golden(name, string.Concat(parts));

    [Fact] public void Rem01DefaultLead() => RemGolden("rem-01-default-lead", Rem(SOLO, "09:57:00; 09:58:00; 10:00:00"));
    [Fact] public void Rem02LeadTimes()
    {
        var sb = new StringBuilder();
        foreach (var lead in new[] { "off", "0", "1", "2", "5", "10" })
        {
            string? first = null, t = null;
            foreach (var line in Rem(SOLO, $"settings cover=off lead={lead}; 09:45:00..10:00:00/30s").Split('\n'))
            {
                if (line.Length >= 3 && char.IsDigit(line[0]) && char.IsDigit(line[1]) && line[2] == ':') t = line.Split(' ')[0];
                if (line.StartsWith("    notice: ") && line.Length > 12 && line[12] != '-') { first = t; break; }
            }
            sb.Append($"lead={lead}: first notice at {first ?? "never"}\n");
        }
        Golden("rem-02-lead-times", sb.ToString());
    }
    [Fact] public void Rem03NoticeText() => RemGolden("rem-03-notice-text", Rem(ALL, "09:58:00; 10:28:00"));
    [Fact] public void Rem04Countdown() => RemGolden("rem-04-countdown", Rem(SOLO, "settings cover=off; 09:58:00; 09:58:40; 09:59:00; 09:59:59; 10:00:00; 10:00:59; 10:01:00; 10:02:00; 10:09:00; 10:09:59; 10:10:00"));
    [Fact] public void Rem04bNoticeDetails() => RemGolden("rem-04b-notice-details", Rem(ALL, "settings cover=off; 09:58:00; notice details 1; 09:58:30"));
    [Fact] public void Rem05TwoAtOnce() => RemGolden("rem-05-two-at-once", Rem(ALL, "09:58:00; notice join 1; 09:59:00; notice dismiss-all; 10:00:00"));
    [Fact] public void Rem06JoinRoutes() => RemGolden("rem-06-join-routes", Rem(ALL, "09:58:00; notice join 1; notice join 1; 10:28:00; notice open 1; 10:28:30"));
    [Fact] public void Rem07DismissPersists()
    {
        using var s = new Scenario(ics: SOLO);
        Golden("rem-07-dismiss-persists", string.Join("\n", PlanRunner.Run(s, "settings cover=on; 09:58:00; notice dismiss 1; 09:59:00; 10:00:00; relaunch; 10:00:30; 10:01:00")) + "\n");
    }
    [Fact] public void Rem08NeverRemind() => RemGolden("rem-08-never-remind", Rem(ALL, "settings lead=10 cover=on; 10:49:00; 10:50:00; 10:58:00; 10:59:00; 11:00:00; 11:20:00; 11:29:00; 11:30:00; 11:50:00; 11:59:00; 12:00:00; 12:01:00"));
    [Fact] public void Rem09Moved() => RemGolden("rem-09-moved",
        Rem(SOLO, "settings cover=off; 09:58:00; reload reminders-solo-moved.ics; 09:58:30; 10:00:00; 10:17:00; 10:18:00; 10:19:00; 10:20:00"),
        "== a moved instance of a weekly meeting (13:00 became 14:30)\n",
        Rem(ALL, "settings cover=off lead=2; 12:58:00; 13:00:00; 14:27:00; 14:28:00"));
    [Fact] public void Rem10BarNoticeOff() => RemGolden("rem-10-bar-notice-off", Rem(SOLO, "settings cover=off lead=off; 09:58:59; 09:59:00; 09:59:59; 10:00:00; 10:00:59; 10:01:00"));
    [Fact] public void Rem11ClickStopsSignal() => RemGolden("rem-11-click-stops-signal",
        "== click at minute 1: no red at minute 0\n", Rem(SOLO, "settings cover=off; 09:59:00; click-bar@09:59:10; 10:00:00; 10:01:00"),
        "== click at minute 0\n", Rem(SOLO, "settings cover=off; 10:00:00; click-bar@10:00:30; 10:01:00"),
        "== no click: breathes 60 s, steady, stops at +5 min\n", Rem(SOLO, "settings cover=off lead=off; 10:00:00; 10:00:59; 10:01:00; 10:04:59; 10:05:00"),
        "== a click does not close the notice\n", Rem(SOLO, "settings cover=off; 09:59:00; click-bar@09:59:10"),
        "== animate off: no signal\n", Rem(SOLO, "settings cover=off animate=off; 09:59:00; 10:00:00"));
    [Fact] public void Rem12FullScreenKeys() => RemGolden("rem-12-full-screen-keys",
        "== one meeting\n", Rem(SOLO, "settings cover=on; 09:58:00; 09:59:59; 10:00:00; key return@0.3; key esc@0.5; key return@0.7"),
        "== two at once: 2 is the second Join, the first meeting falls back to the notice\n", Rem(ALL, "settings cover=on; 10:00:00; key 3@0.9; key 2@0.9; 10:00:01"),
        "== Join on the card button\n", Rem(ALL, "settings cover=on; 10:00:00; full join 1; 10:00:01; notice dismiss 1; 10:00:02"),
        "== Esc is Dismiss All\n", Rem(ALL, "settings cover=on; 10:00:00; key esc@0.9; 10:00:01; 10:01:00"),
        "== no call link: Open Event\n", Rem(ALL, "settings cover=on; 10:30:00; key return@0.9"),
        "== more than three: three on the card, the rest in the notice\n", Rem("reminders-many.ics", "settings cover=on; 13:58:00; 14:00:00; key esc@0.9; 14:00:01"));
    [Fact] public void Rem12KeyTable() => Golden("rem-12-key-table", PlanRunner.KeyTable());
    [Fact] public void Rem13SnoozeOnce() => RemGolden("rem-13-snooze-once", Rem(SOLO, "settings cover=on; 10:00:00; key s@0.9; 10:00:30; 10:01:00; key s@0.9; key esc@1.0; 10:01:30"));
    [Fact] public void Rem14SettingsFile()
    {
        var sb = new StringBuilder();
        using var s = new Scenario(ics: SOLO);
        sb.Append(string.Join("\n", PlanRunner.Run(s, "09:55:00; settings lead=5; 09:55:01; settings lead=5 animate=off cover=on mic=off sound=Tink; relaunch; settings-file damaged; relaunch; settings lead=1; settings-file delete")) + "\n");
        var f = ReminderSettingsStore.File(s.Ctx);
        sb.Append("== reminders.json after the last change\n").Append(File.Exists(f) ? File.ReadAllText(f) + "\n" : "(no file)\n");
        using (var s2 = new Scenario(ics: SOLO, home: s.Home)) PlanRunner.Run(s2, "settings lead=10 cover=on");
        sb.Append("== the file\n").Append(File.ReadAllText(f));   // the file has no final newline, like the Mac's
        File.WriteAllText(f, "{\"remindMinutes\": 7, \"sound\": \"Bell\", \"coverScreen\": \"yes\", \"animateMenuBar\": false}\n");
        using var s3 = new Scenario(ics: SOLO, home: s.Home);
        sb.Append("== nonsense values keep the default, good ones stay\n").Append(PlanRunner.Run(s3, "")[0] + "\n");
        Golden("rem-14-settings-file", sb.ToString());
    }
    [Fact] public void Rem14bCoverDefault()
    {
        // an older build saved coverScreen:false without the person choosing it: only a choice counts
        using var s = new Scenario(ics: SOLO);
        string Head() { using var x = new Scenario(ics: SOLO, home: s.Home); return PlanRunner.Run(x, "")[0] + "\n"; }
        var sb = new StringBuilder("== no file\n").Append(Head());
        File.WriteAllText(ReminderSettingsStore.File(s.Ctx), "{\"remindMinutes\": 5, \"coverScreen\": false}\n");
        sb.Append("== older file, coverScreen false but never chosen\n").Append(Head());
        File.WriteAllText(ReminderSettingsStore.File(s.Ctx), "{\"remindMinutes\": 5, \"coverScreen\": false, \"coverScreenChosen\": true}\n");
        sb.Append("== chosen off\n").Append(Head());
        Golden("rem-14b-cover-default", sb.ToString());
    }
    [Fact] public void Rem15SleepJump() => RemGolden("rem-15-16-sleep-jump",
        "== 09:50 to 10:03\n", Rem(SOLO, "settings cover=on; 09:50:00; 10:03:00"),
        "== 09:50 to 10:01: the card still shows (under 2 minutes)\n", Rem(SOLO, "settings cover=on; 09:50:00; 10:01:00"),
        "== 09:50 to 10:45 and 11:05: every meeting over or started over 10 minutes ago\n", Rem(ALL, "09:50:00; 10:45:00; 11:05:00"),
        "== 09:50 to 10:15: started over 10 minutes ago, not over: no notice (past the 10 minutes)\n", Rem(SOLO, "09:50:00; 10:15:00"));
    [Fact] public void Rem21SoundOnce() => RemGolden("rem-21-sound-once",
        "== Glass\n", Rem(SOLO, "settings cover=off sound=Glass; 09:57:00; 09:58:00; 09:59:00; 10:00:00; 10:01:00"),
        "== default\n", Rem(SOLO, "09:58:00"),
        "== a meeting added by a later read joins the open notice: its own sound\n", Rem(SOLO, "settings cover=off sound=Ping lead=5; 09:55:00; reload reminders.ics; 09:56:00; 09:57:00"));
    [Fact] public void Rem22BackToBack() => RemGolden("rem-22-back-to-back", Rem(ALL, "settings cover=off lead=2; 10:27:00; 10:28:00; 10:29:00; 10:30:00"));
    [Fact] public void Rem23FullScreenRules() => RemGolden("rem-23-full-screen-rules",
        "== closes by itself 10 minutes after the start\n", Rem(SOLO, "settings cover=on; 10:00:00; 10:09:59; 10:10:00"),
        "== microphone in use at 10:00: the notice instead\n", Rem(SOLO, "settings cover=on lead=off; mic-on; 09:59:59; 10:00:00; 10:01:00"),
        "== Dismiss on the early notice: no full screen\n", Rem(SOLO, "settings cover=on; 09:58:00; notice dismiss 1; 10:00:00"));
    [Fact] public void Rem27DisplaySleepHeld() => RemGolden("rem-27-display-sleep-held",
        Rem(SOLO, "settings cover=on sound=Glass; 09:57:00; display-sleep; 09:58:00; 10:00:00; 10:00:30; display-wake; 10:00:40"),
        "== woken at 10:03: notice only, no card\n", Rem(SOLO, "settings cover=on sound=Glass; 09:57:00; lock; 10:00:00; unlock@10:03:00"));
    [Fact] public void Rem29CancelAfterLead() => RemGolden("rem-29-cancel-after-lead", Rem(SOLO, "settings cover=on; 09:58:00; 09:59:00; reload reminders-solo-cancelled.ics; 09:59:15; 10:00:00; 10:00:30"));
    [Fact] public void Rem30LeadEdges() => RemGolden("rem-30-lead-edges",
        "== 2 to 10 minutes with a meeting 6 minutes away: the notice at once\n", Rem(SOLO, "settings cover=off; 09:54:00; settings lead=10"),
        "== Off while a notice is open: it closes\n", Rem(SOLO, "settings cover=off; 09:58:00; settings lead=off"),
        "== lead made shorter while open: stays\n", Rem(SOLO, "settings cover=off lead=10; 09:55:00; settings lead=2; 09:56:00"),
        "== lead time 10, a meeting created 3 minutes before it starts (a read brings it in): the notice at once\n", Rem(SOLO, "settings cover=off lead=10; 10:16:00; reload reminders-solo-moved.ics; 10:17:00"),
        "== full screen turned on after the start: none\n", Rem(SOLO, "settings cover=off; 10:00:30; settings cover=on; 10:00:40"));
    [Fact] public void Rem30bFullToNotice() => RemGolden("rem-30b-full-settings", Rem(SOLO, "10:00:00; key ,@0.9; 10:00:05"));
    [Fact] public void Rem31AccountChange() => RemGolden("rem-31-account-change", Rem(SOLO, "label calendar=Work account=work@example.com; 09:58:00; notice dismiss 1; label calendar=Personal account=me@example.com; 09:59:00; 10:00:00"));
    [Fact] public void Rem32LaunchRules() => RemGolden("rem-32-launch-rules",
        "== launch at 10:01, full screen on\n", Rem(SOLO, "settings cover=on; 10:01:00"),
        "== launch at 10:01, full screen off\n", Rem(SOLO, "settings cover=off; 10:01:00"),
        "== launch at 10:03, full screen on\n", Rem(SOLO, "settings cover=on; 10:03:00"),
        "== launch at 10:12\n", Rem(SOLO, "settings cover=on; 10:12:00"));
    [Fact] public void Rem33BarTitle() => RemGolden("rem-33-bar-title",
        "== 10:29 while the 10:00 meetings run: the signal names the 10:30 one\n", Rem(ALL, "settings cover=off; 10:27:00; 10:29:00; 10:30:00"),
        "== two at 10:00: Title +1 · now; one click stops both\n", Rem(ALL, "settings cover=off; 09:59:00; 10:00:00; click-bar@10:00:05; 10:00:10"));
    [Fact] public void Rem34MicRule() => RemGolden("rem-34-mic-rule",
        "== sub-checkbox on: notice, reason logged\n", Rem(SOLO, "settings cover=on lead=off; mic-on; 10:00:00"),
        "== sub-checkbox off: full screen even with the microphone in use\n", Rem(SOLO, "settings cover=on mic=off lead=off; mic-on; 10:00:00"));
    [Fact] public void Rem60OneAlert() => RemGolden("rem-60-one-alert",
        "== two at 10:00 (and Coffee at 10:30): Dismiss on the card ends both everywhere; Coffee keeps its own reminder; a relaunch shows nothing again\n", Rem(ALL, "settings cover=on; 09:58:00; 10:00:00; full dismiss@10:00:05; 10:00:06; relaunch@10:01:00; 10:01:30; 10:28:00"),
        "== Join of the second meeting on the card: the whole alert ends, no notice left for the first\n", Rem(ALL, "settings cover=on; 10:00:00; full join 2@10:00:05; 10:00:06"),
        "== Return (Join of the first) on the card: the same\n", Rem(ALL, "settings cover=on; 10:00:00; key return@1.0; 10:00:06"),
        "== Snooze on the card: no notice and no menu bar signal during the minute, both come back with the card\n", Rem(ALL, "settings cover=on; 10:00:00; full snooze@10:00:05; 10:00:30; 10:01:05; key esc@1.0; 10:01:30"),
        "== the other way: Dismiss of one row in the early notice ends only that meeting; the card at 10:00 holds the other one\n", Rem(ALL, "settings cover=on; 09:58:00; notice dismiss 1@09:58:30; 09:59:30; 10:00:00; full dismiss@10:00:05; 10:00:06"),
        "== five at 14:00: the card shows three and +2; Dismiss All ends all five, none waits in the notice\n", Rem("reminders-many.ics", "settings cover=on; 14:00:00; full dismiss@14:00:05; 14:00:06"),
        "== five at 14:00 and F at 14:01: +2 counts only the 14:00 meetings; Dismiss All of the 14:00 alert leaves F's own reminder\n", Rem("reminders-many-next.ics", "settings cover=on; 14:00:00; full snooze@14:00:05; 14:01:00; 14:01:05; key esc@1.0; 14:01:06; key esc@1.0; 14:01:10"));
    const string K = "settings shortcut=alt+meta+j; ";
    [Fact] public void Rem61JoinShortcut() => RemGolden("rem-61-join-shortcut",
        "== 1. one meeting: free at 09:57, held while the notice shows, the shortcut joins, free again\n", Rem(SOLO, K + "09:57:00; 09:58:00; shortcut@09:58:30; 09:58:31"),
        "== 2. no reminder: the shortcut is not held, the keys go to the app in front\n", Rem(SOLO, K + "09:00:00; shortcut"),
        "== 3. two at 10:00 on the card: the shortcut joins the first row and ends both meetings everywhere; Coffee at 10:30 still reminds\n", Rem(ALL, K + "settings cover=on; 09:58:00; 10:00:00; shortcut@10:00:05; 10:00:06; relaunch@10:01:00; 10:01:30; 10:28:00"),
        "== 4. two at 10:00 in the early notice (cover off): the shortcut joins the first, both 10:00 meetings end, the signal ends\n", Rem(ALL, K + "settings cover=off; 09:58:00; shortcut@09:58:30; 09:58:31; 10:00:00"),
        "== 5. signal only (lead off, cover off): held while the glow shows, joins, free\n", Rem(SOLO, K + "settings lead=off cover=off; 09:59:00; shortcut@09:59:10; 09:59:11"),
        "== 6. off: the notice shows, the shortcut is not held\n", Rem(SOLO, "settings shortcut=off; 09:58:00; shortcut@09:58:30"),
        "== 7. taken by another app: the quiet line, not stolen, not held; after the reminder ends a new one holds it again\n", Rem(ALL, K + "shortcut-taken; 09:58:00; shortcut@09:58:30; notice dismiss-all@09:58:40; 09:58:50; 10:28:00; shortcut@10:28:10"),
        "== 8. five at 14:00: the card shows A, B, C and +2; the shortcut joins A and all five end\n", Rem("reminders-many.ics", K + "settings cover=on; 14:00:00; shortcut@14:00:05; 14:00:06"));
    [Fact] public void Rem60bOneAlertAccounts()
    {
        static string Run(string steps) { using var s = new Scenario(fakeFiles: $"{A};{B}"); return string.Join("\n", PlanRunner.Run(s, steps)) + "\n"; }
        RemGolden("rem-60b-one-alert-accounts", "== Dismiss on the card\n", Run("settings cover=on; 09:58:00; 10:00:00; full dismiss@10:00:05; 10:00:06"), "== Join of the first on the card\n", Run("settings cover=on; 10:00:00; full join 1@10:00:05; 10:00:06"));
    }
    [Fact] public void Rem09_36MoreThanThree() => RemGolden("rem-09-36-more-than-three", Rem("reminders-many.ics", "settings cover=off; 13:58:00; 14:00:00"));
    [Fact] public void Rem03Labels() => RemGolden("rem-03-labels", Rem(SOLO, "label calendar=Work account=work@example.com; 09:58:00"));
    [Fact] public void Rem50LogLine()
    {
        var text = Rem(SOLO, "settings cover=on; 09:57:30; 09:58:00; 09:59:00; 10:00:00", true);
        Golden("rem-50-log-line", text.Split('\n').Where(l => l.Length > 0 && (char.IsDigit(l[0]) || l.Contains("log:"))));
    }
}

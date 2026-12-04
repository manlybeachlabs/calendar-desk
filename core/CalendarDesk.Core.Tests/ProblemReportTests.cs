using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>The problem report (docs/spec-report-problem.md): the golden files shared with the Mac app, one test per kind of private data, the addresses and the step table.</summary>
public class ProblemReportTests
{
    static string Path(string rel) => System.IO.Path.Combine(MacTests.Root, rel);
    static string Norm(string s) => s.Replace("\r\n", "\n");

    static (string? home, string? user, List<string> known, string body) Parse(string file)
    {
        string? home = null, user = null; var known = new List<string>(); var body = new List<string>();
        foreach (var l in Norm(File.ReadAllText(file)).Split('\n'))
        {
            if (l.StartsWith("#home: ")) home = l[7..];
            else if (l.StartsWith("#user: ")) user = l[7..];
            else if (l.StartsWith("#known: ")) known.Add(l[8..]);
            else body.Add(l);
        }
        return (home, user, known, string.Join("\n", body).TrimEnd('\n'));
    }

    static readonly ReportFacts Sample = new("0.3.1", "301", "macOS 15.1.1 (24B91)", "Apple M2 (arm64)", "no", 12345678901,
        "Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)", "2026-12-04 14:30 +07:00");

    static string F(string s, string? home = "/Users/jane", string? user = "jane", params string[] known) => ProblemReport.Filter(s, home, user, known);

    [Fact]
    public void FilterMatchesTheGolden()
    {
        var (home, user, known, body) = Parse(Path("fixtures/report-log.txt"));
        var actual = ProblemReport.Filter(body, home, user, known) + "\n";
        Assert.Equal(Norm(File.ReadAllText(MacTests.Expected("report-filter"))), actual);
    }

    [Fact]
    public void ReportAndAddressesMatchTheGolden()
    {
        var (home, user, known, body) = Parse(Path("fixtures/report-log.txt"));
        var log = ProblemReport.Filter(body, home, user, known).Split('\n');
        var lng = Sample with { Stage = new string('S', 3000), System = "Ünïcode système 🚀" };
        var empty = Sample with { Stage = "", FreeBytes = 0 };
        var s = ProblemReport.Text(Sample, log) + "\n---\n" + ProblemReport.IssueUrl(Sample) + "\n---\n" + ProblemReport.IssueUrl(lng) + "\n---\n" + ProblemReport.IssueUrl(empty) + "\n";
        Assert.Equal(Norm(File.ReadAllText(MacTests.Expected("report-sample"))), s);
    }

    [Fact] public void Email() => Assert.Equal("mail <email> now", F("mail a.b+c@example.org now"));
    [Fact] public void KnownMeetingTitleAnyCase() => Assert.Equal("next <meeting> at 10", F("next Weekly SYNC at 10", null, null, "weekly sync"));
    [Fact] public void MeetingUrlKeepsOnlyTheHost() => Assert.Equal("join https://meet.google.com/… ok", F("join https://meet.google.com/abc-defg-hij?authuser=x ok"));
    [Fact] public void ShortAddressStays() => Assert.Equal("see https://github.com/ and wss://a.b:8080", F("see https://github.com/ and wss://a.b:8080"));
    [Fact] public void Cookie() => Assert.Equal("Cookie: <hidden>; __Secure-3PSID=<hidden>", F("Cookie: SID=abc123; __Secure-3PSID=zzz"));
    [Fact] public void Token() => Assert.Equal("refresh_token=<hidden>&client_id=1", F("refresh_token=1//0gAb&client_id=1"));
    [Fact] public void BearerHeaderAndBare() { Assert.Equal("Authorization: <hidden>", F("Authorization: Bearer ya29.abc")); Assert.Equal("x Bearer <hidden>", F("x Bearer abc.def-ghi")); }
    [Fact] public void KeysAndPasswords() { Assert.Equal("api_key: <hidden>", F("api_key: \"AIza-abc\"")); Assert.Equal("password=<hidden>", F("password=hunter2")); }
    [Fact] public void LongRunIsAKey() => Assert.Equal("a <hidden> b", F("a " + new string('x', 32) + " b"));
    [Fact] public void CalendarLines() => Assert.Equal("SUMMARY:<hidden>\nATTENDEE:<hidden>", F("SUMMARY:Dentist\nATTENDEE;CN=J:mailto:j@example.com"));
    [Fact] public void QuotedTitle() => Assert.Equal("event title=<hidden> ok", F("event title=\"Board review\" ok"));
    [Fact] public void DataUri() => Assert.Equal("x data:… y", F("x data:image/png;base64,iVBORw0KGgo= y"));
    [Fact] public void HomeMac() => Assert.Equal("~/Library/x", F("/Users/jane/Library/x", "/Users/jane", null));
    [Fact] public void OtherMacUserAndShared() => Assert.Equal("~/a /Users/Shared/b", F("/Users/bob/a /Users/Shared/b", null, null));
    [Fact] public void HomeLinux() => Assert.Equal("~/.config/x", F("/home/jane/.config/x", "/home/jane", null));
    [Fact] public void HomeWindowsBothSlashes() { Assert.Equal("~\\AppData", F("C:\\Users\\jane\\AppData", null, null)); Assert.Equal("~/AppData", F("c:/Users/jane/AppData", null, null)); Assert.Equal("~\\x ~/x", F("C:\\Home\\j\\x C:/Home/j/x", "C:\\Home\\j", null)); }
    [Fact] public void UserNameWholeWordOnly() => Assert.Equal("<user> opened; janet stays; Jo stays", F("Jane opened; janet stays; Jo stays", null, "jane"));
    [Fact] public void ShortUserNameIsKept() => Assert.Equal("al stays", F("al stays", null, "al"));

    [Fact]
    public void ReportHasEveryField()
    {
        var t = ProblemReport.Text(Sample, new[] { "a", "b" });
        foreach (var s in new[] { "Calendar Desk problem report", "App: Calendar Desk 0.3.1 (build 301)", "System: macOS", "Chip: Apple M2 (arm64)", "Runs translated: no", "Free disk space: 12.3 GB", "Setup stage: Couldn't install", "Time: 2026-12-04 14:30 +07:00", "Last log lines:\na\nb" })
            Assert.Contains(s, t);
    }

    [Fact] public void ReportKeepsTheLast60Lines() { var l = Enumerable.Range(1, 100).Select(i => "L" + i).ToList(); var t = ProblemReport.Text(Sample, l); Assert.DoesNotContain("L40\n", t + "\n"); Assert.EndsWith("L41\n" + string.Join("\n", l.Skip(41)), t); }

    [Fact]
    public void IssueUrlIsShortAndEncoded()
    {
        foreach (var f in new[] { Sample, Sample with { Stage = new string('S', 3000) }, Sample with { Stage = "" }, Sample with { System = new string('é', 500) } })
        {
            var u = ProblemReport.IssueUrl(f);
            Assert.True(u.Length <= 1900, u.Length.ToString());
            Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?title=", u);
            Assert.Matches("^[A-Za-z0-9\\-._~:/?=&%]+$", u);
        }
        Assert.Contains("title=Problem%20report&", ProblemReport.IssueUrl(Sample with { Stage = "" }));
        Assert.Contains("%C3%9C", ProblemReport.IssueUrl(Sample with { Stage = "Ü" }));
        Assert.DoesNotContain("Last%20log", ProblemReport.IssueUrl(Sample));
    }

    [Fact]
    public void LongTitleIsCutAt120()
    {
        var t = ProblemReport.IssueTitle(Sample with { Stage = new string('S', 3000) });
        Assert.Equal(120, t.Length); Assert.EndsWith("…", t);
    }

    [Theory]
    [InlineData("profile", "Couldn't set up the Calendar Desk window's profile.")]
    [InlineData("site", "Couldn't install the Calendar Desk window.")]
    [InlineData("settings", "Couldn't save the Calendar Desk window's settings.")]
    [InlineData("first-start", "The Calendar Desk window couldn't start for the first time.")]
    [InlineData("engine", "Couldn't download the browser engine for the Calendar Desk window. Check your internet connection.")]
    [InlineData("nothing", "Couldn't open the Calendar Desk window.")]
    [InlineData(null, "Couldn't open the Calendar Desk window.")]
    public void EachStepHasItsOwnLine(string? id, string line) => Assert.Equal(line, ProblemReport.Step(id).Line);

    [Fact] public void StepLinesAreDistinct() => Assert.Equal(6, Steps().Distinct().Count());
    static IEnumerable<string> Steps() => ProblemReport.Steps.Select(s => s.Line).Append(ProblemReport.UnknownStep.Line);

    [Fact]
    public void StageTextMatchesTheSample()
    {
        Assert.Equal(Sample.Stage, ProblemReport.StageText("site", "firefoxpwa site install", 1));
        Assert.Equal("Couldn't save the Calendar Desk window's settings", ProblemReport.StageText("settings", null, null));
        Assert.Equal("Couldn't download the browser engine for the Calendar Desk window (get, exit status 2)", ProblemReport.StageText("engine", "get", 2));
    }

    [Fact]
    public void LogLineHasTheSpecFormatAndIsFiltered()
    {
        var l = ProblemReport.LogLine("site", "/Users/jane/fx site install", 1, string.Join("\n", Enumerable.Range(1, 12).Select(i => "line" + i)) + "\nbad jane@example.com in /Users/jane/y\n", "/Users/jane", "jane");
        Assert.Equal("setup failed: step=site command=\"~/fx site install\" exit=1 output: line4 | line5 | line6 | line7 | line8 | line9 | line10 | line11 | line12 | bad <email> in ~/y", l);
        Assert.StartsWith("setup failed: step=settings command=\"x\" exit=none output: oops", ProblemReport.LogLine("settings", "x", null, "oops", null, null));
    }

    [Fact]
    public void StageNeverHoldsAPathAnAddressOrAnId()
    {
        var win = ProblemReport.StageText("settings", "write C:\\Users\\jane\\AppData\\Roaming\\firefoxpwa\\profiles\\01HZY3K9V8Q2W5T7R4N6M1B0CD\\user.js", null);
        Assert.Equal("Couldn't save the Calendar Desk window's settings (write user.js)", win);
        var linux = ProblemReport.StageText("site", "firefoxpwa site install data:application/manifest+json;base64,eyJuYW1lIjoiQ2FsZW5kYXIgRGVzayJ9 --document-url https://calendar.google.com/calendar/u/0/r --name \"Calendar Desk\" --profile 01HZY3K9V8Q2W5T7R4N6M1B0CD", 1);
        Assert.Equal("Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)", linux);
        Assert.Equal("Couldn't open the Calendar Desk window (firefoxpwa.exe site launch, exit status 3)", ProblemReport.StageText("unknown", "\"C:\\Program Files\\FirefoxPWA\\firefoxpwa.exe\" site launch 01HZY3K9V8Q2W5T7R4N6M1B0CD", 3));
        Assert.Equal("Couldn't open the Calendar Desk window", ProblemReport.StageText("unknown", "", null));
    }

    [Fact]
    public void LastLinesTakesTheLast60BeforeFiltering()
    {
        var text = string.Join("\n", Enumerable.Range(1, 200).Select(i => "line" + i + " jane"));
        var l = ProblemReport.LastLines(text, null, "jane", null);
        Assert.Equal(60, l.Count); Assert.Equal("line141 <user>", l[0]); Assert.Equal("line200 <user>", l[^1]);
    }
}

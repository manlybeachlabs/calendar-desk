using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>The problem report (docs/spec-report-problem.md): the GitHub issue address and the step table. The filter tests moved to ScrubberTests (docs/spec-report-form.md).</summary>
public class ProblemReportTests
{
    static readonly ReportFacts Sample = new("0.3.1", "301", "macOS 15.1.1 (24B91)", "Apple M2 (arm64)", "no", 12345678901,
        "Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)", "2026-12-04 14:30 +07:00");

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
    public void LogLineHasTheSpecFormatAndIsScrubbed()
    {
        var lit = new ScrubLiterals(null, null, "no-such-host", "jane");
        var l = ProblemReport.LogLine("site", "/Users/jane/fx site install", 1, string.Join("\n", Enumerable.Range(1, 12).Select(i => "line" + i)) + "\nbad bob@example.com in /Users/jane/y\n", lit);
        Assert.Equal("setup failed: step=site command=\"~/fx site install\" exit=1 output: line4 | line5 | line6 | line7 | line8 | line9 | line10 | line11 | line12 | bad [email] in ~/y", l);
        Assert.StartsWith("setup failed: step=settings command=\"x\" exit=none output: oops", ProblemReport.LogLine("settings", "x", null, "oops", lit));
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
}

using CalendarDesk.Core;
using CalendarDesk.Linux;
using Xunit;

namespace CalendarDesk.Linux.Tests;

[CollectionDefinition("report-env", DisableParallelization = true)] public class ReportEnvCollection { }

/// <summary>Setup failures name their step, the log line follows the spec, and the senders write the address instead of opening it.</summary>
[Collection("report-env")]
public class ReportLinuxTests
{
    static readonly string[] Ids = { "profile", "site", "settings", "first-start", "engine" };

    [Theory]
    [InlineData("profile")] [InlineData("site")] [InlineData("settings")] [InlineData("first-start")] [InlineData("engine")]
    public void TheFakeHookFailsBeforeAnythingRuns(string step)
    {
        Environment.SetEnvironmentVariable("NEXTCAL_FAKE_SETUP_FAIL", step);
        try
        {
            var f = Assert.Throws<SetupFailure>(() => CalendarSetup.Setup());
            Assert.Equal(step, f.Step); Assert.Equal(1, f.Exit); Assert.Equal(ProblemReport.Step(step).Line, f.Line); Assert.Contains("@", f.Output);
            Assert.Throws<SetupFailure>(() => Requirements.Install(_ => { }));
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_FAKE_SETUP_FAIL", null); }
    }

    [Fact]
    public void FailureIsLoggedFilteredInTheSpecFormat()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-lr-" + Guid.NewGuid().ToString("N"));
        Environment.SetEnvironmentVariable("XDG_DATA_HOME", dir);
        try
        {
            CalendarSetup.LogFailure(new SetupFailure("profile", "firefoxpwa profile create", 2, "Error: bad jane.doe@gmail.com in /home/x/y\nlast"));
            var log = File.ReadAllText(Env.LogFile);
            Assert.Contains("setup failed: step=profile command=\"firefoxpwa profile create\" exit=2 output: Error: bad <email> in ~/y | last", log);
            Assert.DoesNotContain("jane.doe", log);
        }
        finally { Environment.SetEnvironmentVariable("XDG_DATA_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public void SendersWriteTheAddressWhenAskedTo()
    {
        var file = Path.Combine(Path.GetTempPath(), "cdesk-url-" + Guid.NewGuid().ToString("N") + ".txt");
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", file);
        string? copied = null;
        try
        {
            var facts = ReportInfo.Facts(false);
            Assert.Null(ReportSenders.Secondary.Send(facts, "report text", t => copied = t));
            Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?title=", File.ReadAllText(file)); Assert.Equal("report text", copied);
            Assert.Null(ReportSenders.Primary.Send(facts, "report text", _ => { }));
            Assert.StartsWith("mailto:" + SupportContact.Email + "?subject=", File.ReadAllText(file));
            Assert.Equal("report text\n", File.ReadAllText(ReportSenders.ReportFile));
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", null); try { File.Delete(file); } catch (IOException) { } }
    }

    [Fact]
    public void TheReportHasEveryFact()
    {
        var t = ReportInfo.Text(false);
        foreach (var s in new[] { "App: Calendar Desk ", "System: ", "Chip: ", "Runs translated: no", "Free disk space: ", "Setup stage: ", "Time: ", "Last log lines:" }) Assert.Contains(s, t);
        Assert.Matches("Chip: .* \\((x64|arm64)\\)", t);
    }
}

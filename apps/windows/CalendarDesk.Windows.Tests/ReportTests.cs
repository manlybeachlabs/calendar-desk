using System;
using System.IO;
using CalendarDesk.Core;
using CalendarDesk.Windows;
using Xunit;

namespace CalendarDesk.Windows.Tests;

[CollectionDefinition("report-env", DisableParallelization = true)] public class ReportEnvCollection { }

/// <summary>Setup failures name their step, the log line follows the spec, and the report senders write the address instead of opening it.</summary>
[Collection("report-env")]
public class ReportTests
{
    [Theory]
    [InlineData("profile")] [InlineData("site")] [InlineData("settings")] [InlineData("first-start")] [InlineData("engine")]
    public void TheFakeHookFailsOnlyTheNamedStep(string step)
    {
        Environment.SetEnvironmentVariable("NEXTCAL_FAKE_SETUP_FAIL", step);
        try
        {
            var f = Assert.Throws<SetupFailure>(() => Pwa.FailIfFake(step));
            Assert.Equal(step, f.Step); Assert.Equal(1, f.Exit); Assert.Equal(ProblemReport.Step(step).Line, f.Line);
            Assert.Contains("@", f.Output);
            foreach (var other in new[] { "profile", "site", "settings", "first-start", "engine" }) if (other != step) Pwa.FailIfFake(other);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_FAKE_SETUP_FAIL", null); }
    }

    [Fact]
    public void FailureIsLoggedFilteredInTheSpecFormat()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-rt-" + Guid.NewGuid().ToString("N"));
        Environment.SetEnvironmentVariable("NEXTCAL_HOME", dir);
        try
        {
            Pwa.LogFailure(new SetupFailure("site", "firefoxpwa site install", 1, "Error: locked by jane.doe@gmail.com\nsecond"));
            var log = File.ReadAllText(Path.Combine(dir, "manly-calendar.log"));
            Assert.Contains("setup failed: step=site command=\"firefoxpwa site install\" exit=1 output: Error: locked by <email> | second", log);
            Assert.DoesNotContain("jane.doe", log);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public void SendersWriteTheAddressWhenAskedTo()
    {
        var file = Path.Combine(Path.GetTempPath(), "cdesk-url-" + Guid.NewGuid().ToString("N") + ".txt");
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", file);
        try
        {
            var facts = ReportInfo.Facts(null);
            ReportSenders.Secondary.Send(facts, "report text");
            Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?title=", File.ReadAllText(file));
            ReportSenders.Primary.Send(facts, "report text");
            Assert.StartsWith("mailto:" + SupportContact.Email + "?subject=", File.ReadAllText(file));
            Assert.Equal("report text\n", File.ReadAllText(ReportSenders.ReportFile));
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", null); try { File.Delete(file); } catch (IOException) { } }
    }

    [Fact]
    public void TheReportHasEveryFact()
    {
        var t = ReportInfo.Text(null);
        foreach (var s in new[] { "App: Calendar Desk ", "System: Windows ", "Chip: ", "Runs translated: ", "Free disk space: ", "Setup stage: ", "Time: ", "Last log lines:" }) Assert.Contains(s, t);
    }
}

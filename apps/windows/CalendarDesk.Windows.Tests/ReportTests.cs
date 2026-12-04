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
            Pwa.LogFailure(new SetupFailure("site", "firefoxpwa site install", 1, "Error: locked by jane.doe@example.com\nsecond"));
            var log = File.ReadAllText(Path.Combine(dir, "manly-calendar.log"));
            Assert.Contains("setup failed: step=site command=\"firefoxpwa site install\" exit=1 output: Error: locked by <email> | second", log);
            Assert.DoesNotContain("jane.doe", log);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public async System.Threading.Tasks.Task GitHubSenderWritesTheAddressWhenAskedTo()
    {
        var file = Path.Combine(Path.GetTempPath(), "cdesk-url-" + Guid.NewGuid().ToString("N") + ".txt");
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", file);
        try
        {
            var said = await ReportSenders.Secondary.Send(ReportInfo.Request(null));
            Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?title=", File.ReadAllText(file));
            Assert.Equal("Paste the details into the issue", said);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", null); try { File.Delete(file); } catch (IOException) { } }
    }

    [Fact]
    public async System.Threading.Tasks.Task SendReportPostsToTheOverriddenAddress()
    {
        var l = new System.Net.HttpListener(); var port = new Func<int>(() => { var t = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Loopback, 0); t.Start(); var p = ((System.Net.IPEndPoint)t.LocalEndpoint).Port; t.Stop(); return p; })();
        l.Prefixes.Add($"http://127.0.0.1:{port}/"); l.Start();
        string? got = null;
        var serve = System.Threading.Tasks.Task.Run(async () =>
        {
            var c = await l.GetContextAsync(); using (var rd = new StreamReader(c.Request.InputStream)) got = await rd.ReadToEndAsync();
            var b = System.Text.Encoding.UTF8.GetBytes("{\"id\":\"w-1\"}"); await c.Response.OutputStream.WriteAsync(b); c.Response.Close();
        });
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL", $"http://127.0.0.1:{port}/v1/report");
        try
        {
            var said = await ReportSenders.Primary.Send(ReportInfo.Request(null, "note", "a@b.c"));
            await serve;
            Assert.Equal("Sent. Thank you. Report w-1", said);
            Assert.Contains("\"os\":\"windows\"", got); Assert.Contains("\"message\":\"note\"", got); Assert.Contains("\"email\":\"a@b.c\"", got);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL", null); l.Close(); }
    }

    [Fact]
    public void TheReportHasEveryFact()
    {
        var t = ReportInfo.Text(null);
        foreach (var s in new[] { "App: Calendar Desk ", "System: Windows ", "Chip: ", "Runs translated: ", "Free disk space: ", "Setup stage: ", "Time: ", "Last log lines:" }) Assert.Contains(s, t);
    }

    [Fact]
    public void AnErrorThatIsNotAStepKeepsItsOwnShortMessageFiltered()
    {
        var f = SetupFailure.From(new InvalidOperationException("Windows was waiting for permission to install it. Press Install to try again."), "C:\\Users\\jane", "jane");
        Assert.Equal("Windows was waiting for permission to install it. Press Install to try again.", f.Line); Assert.Equal("unknown", f.Step);
        var p = SetupFailure.From(new UnauthorizedAccessException("Access to C:\\Users\\jane\\x is denied"), "C:\\Users\\jane", "jane");
        Assert.DoesNotContain("jane", p.Line);
        Assert.Equal("That did not finish. Try again.", SetupFailure.From(new Exception(new string('x', 200)), null, null).Line);
        Assert.Equal("Couldn't install the Calendar Desk window.", SetupFailure.From(new SetupFailure("site", "c", 1, "o"), null, null).Line);
    }
}

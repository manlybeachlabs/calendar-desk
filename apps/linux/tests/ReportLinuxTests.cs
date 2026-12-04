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
            CalendarSetup.LogFailure(new SetupFailure("profile", "firefoxpwa profile create", 2, "Error: bad jane.doe@example.com in /home/x/y\nlast"));
            var log = File.ReadAllText(Env.LogFile);
            Assert.Contains("setup failed: step=profile command=\"firefoxpwa profile create\" exit=2 output: Error: bad <email> in ~/y | last", log);
            Assert.DoesNotContain("jane.doe", log);
        }
        finally { Environment.SetEnvironmentVariable("XDG_DATA_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public async Task GitHubSenderWritesTheAddressWhenAskedTo()
    {
        var file = Path.Combine(Path.GetTempPath(), "cdesk-url-" + Guid.NewGuid().ToString("N") + ".txt");
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", file);
        string? copied = null;
        try
        {
            var r = ReportInfo.Request(false);
            var said = await ReportSenders.Secondary.Send(r, t => copied = t);
            Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?title=", File.ReadAllText(file));
            Assert.Equal(r.Report, copied); Assert.Equal("Paste the details into the issue", said);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", null); try { File.Delete(file); } catch (IOException) { } }
    }

    [Fact]
    public async Task SendReportPostsToTheOverriddenAddress()
    {
        var port = new Func<int>(() => { var t = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Loopback, 0); t.Start(); var p = ((System.Net.IPEndPoint)t.LocalEndpoint).Port; t.Stop(); return p; })();
        using var l = new System.Net.HttpListener(); l.Prefixes.Add($"http://127.0.0.1:{port}/"); l.Start();
        string? got = null;
        var serve = Task.Run(async () =>
        {
            var c = await l.GetContextAsync(); using (var rd = new StreamReader(c.Request.InputStream)) got = await rd.ReadToEndAsync();
            var b = System.Text.Encoding.UTF8.GetBytes("{\"id\":\"l-1\"}"); await c.Response.OutputStream.WriteAsync(b); c.Response.Close();
        });
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL", $"http://127.0.0.1:{port}/v1/report");
        try
        {
            var said = await ReportSenders.Primary.Send(ReportInfo.Request(false, null, "note", "a@b.c"), _ => { });
            await serve;
            Assert.Equal("Sent. Thank you. Report l-1", said);
            Assert.Contains("\"os\":\"linux\"", got); Assert.Contains("\"message\":\"note\"", got); Assert.Contains("\"email\":\"a@b.c\"", got);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL", null); }
    }

    [Fact]
    public void TheReportHasEveryFact()
    {
        var t = ReportInfo.Text(false);
        foreach (var s in new[] { "App: Calendar Desk ", "System: ", "Chip: ", "Runs translated: no", "Free disk space: ", "Setup stage: ", "Time: ", "Last log lines:" }) Assert.Contains(s, t);
        Assert.Matches("Chip: .* \\((x64|arm64)\\)", t);
    }

    [Fact]
    public void AnErrorThatIsNotAStepKeepsItsOwnShortMessageFiltered()
    {
        var f = SetupFailure.From(new InvalidOperationException("Windows was waiting for permission to install it. Press Install to try again."), "/home/jane", "jane");
        Assert.Equal("Windows was waiting for permission to install it. Press Install to try again.", f.Line); Assert.Equal("unknown", f.Step);
        var p = SetupFailure.From(new UnauthorizedAccessException("Access to /home/jane\\x is denied"), "/home/jane", "jane");
        Assert.DoesNotContain("jane", p.Line);
        Assert.Equal("That did not finish. Try again.", SetupFailure.From(new Exception(new string('x', 200)), null, null).Line);
        Assert.Equal("Couldn't install the Calendar Desk window.", SetupFailure.From(new SetupFailure("site", "c", 1, "o"), null, null).Line);
    }
}

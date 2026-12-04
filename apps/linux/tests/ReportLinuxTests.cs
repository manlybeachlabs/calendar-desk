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

    static string Temp(string name) => Path.Combine(Path.GetTempPath(), name + Guid.NewGuid().ToString("N"));

    [Fact]
    public void FailureIsLoggedScrubbedInTheSpecFormat()
    {
        var dir = Temp("cdesk-lr-");
        Environment.SetEnvironmentVariable("XDG_DATA_HOME", dir);
        try
        {
            CalendarSetup.LogFailure(new SetupFailure("profile", "firefoxpwa profile create", 2, "Error: bad bob@example.com in /home/x/y\nlast"));
            var log = File.ReadAllText(Env.LogFile);
            Assert.Contains("setup failed: step=profile command=\"firefoxpwa profile create\" exit=2 output: Error: bad [email] in ~/y | last", log);
            Assert.DoesNotContain("bob@", log);
        }
        finally { Environment.SetEnvironmentVariable("XDG_DATA_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public void TheSetupLogHasOneLinePerCommandAndIsScrubbed()
    {
        var dir = Temp("cdesk-sl-");
        Environment.SetEnvironmentVariable("XDG_DATA_HOME", dir);
        var fake = Path.Combine(dir, "fakepwa.sh"); Directory.CreateDirectory(dir);
        File.WriteAllText(fake, "#!/bin/sh\necho \"Profile created: 01ABC\"\necho mail bob@example.org\nexit 1\n");
        File.SetUnixFileMode(fake, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        Environment.SetEnvironmentVariable("CALDESK_FIREFOXPWA", fake);
        try
        {
            CalendarSetup.StartSetupLog();
            var f = Assert.Throws<SetupFailure>(() => CalendarSetup.Setup());
            CalendarSetup.LogFailure(f); CalendarSetup.FinishSetupLog();
            var lines = File.ReadAllLines(Env.SetupLogFile);
            Assert.Contains("setup start (version", lines[0]);
            Assert.Contains(lines, l => l.Contains("run step=profile command=\"fakepwa.sh profile create --name Calendar Desk\""));
            Assert.Contains(lines, l => l.Contains("done step=profile exit=1 output: Profile created: 01ABC | mail [email]"));
            Assert.Contains(lines, l => l.Contains("setup failed: step=profile"));
            Assert.EndsWith("setup finished", lines[^1]);
            Assert.DoesNotContain("bob@", string.Join("\n", lines));
        }
        finally { CalendarSetup.SetupLogger = null; Environment.SetEnvironmentVariable("CALDESK_FIREFOXPWA", null); Environment.SetEnvironmentVariable("XDG_DATA_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public void TheFormHasTheFactsAndFiles()
    {
        var dir = Temp("cdesk-rf-"); Directory.CreateDirectory(Path.Combine(dir, "calendar-desk"));
        Environment.SetEnvironmentVariable("XDG_DATA_HOME", dir);
        try
        {
            File.WriteAllText(Env.LogFile, "one\ntwo\n");
            ReportInfo.Failure = new SetupFailureInfo("site", "firefoxpwa site install", 1);
            var f = ReportInfo.Form("error", new[] { "Weekly Sync" }, false);
            Assert.Equal(new[] { "about.txt", "app.log" }, f.Files.ConvertAll(x => x.Name));
            foreach (var s in new[] { "App: Calendar Desk ", "System: ", "Chip: ", "Runs translated: unknown", "Free disk space: ", "Setup stage: Couldn't install the Calendar Desk window.", "Web app tool: ", "Browser engine: " }) Assert.Contains(s, f.Files[0].Text);
            Assert.Equal("one\ntwo\n", f.Files[1].Text);
            var json = System.Text.Json.Nodes.JsonNode.Parse(f.BuildJson(ReportForm.TestChallenge, "1"))!;
            Assert.Equal("linux", (string)json["os"]!); Assert.Equal("setup", (string)json["stage"]!); Assert.Equal("install web app", (string)json["step"]!);
            Assert.Null(json["translated"]); Assert.Equal("setup.site_failed", (string)json["issues"]![0]!["code"]!);
        }
        finally { ReportInfo.Failure = null; Environment.SetEnvironmentVariable("XDG_DATA_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public void FeedbackHasNoIssuesAndOnlyAboutTicked()
    {
        var f = ReportInfo.Form("feedback", null, true);
        Assert.Empty(f.Issues); Assert.True(f.Files[0].Included); Assert.All(f.Files.Skip(1), x => Assert.False(x.Included));
        Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?labels=feedback&title=Feedback%3A%20&body=", ReportInfo.FeedbackUrl());
    }

    [Fact]
    public void OpenWritesTheAddressWhenAskedTo()
    {
        var file = Temp("cdesk-url-") + ".txt";
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", file);
        try { ReportSenders.Open(ReportInfo.FeedbackUrl()); Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?labels=feedback", File.ReadAllText(file)); }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", null); try { File.Delete(file); } catch (IOException) { } }
    }

    [Fact]
    public async Task SendAgainstTheFakeServerChecksTheProofOfWorkAndSchema()
    {
        using var server = new CalendarDesk.Core.Tests.FakeReportServer();
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL", server.Url);
        try
        {
            var f = ReportInfo.Form("menu", null, true); f.Note = "note"; f.Email = "a@example.org";
            var ses = new ReportSession(f, ReportSenders.ServiceUrl); await ses.SendAsync();
            Assert.Equal("Sent. Report number r-123", ses.Status); Assert.Empty(server.Problems);
            Assert.Contains("\"os\":\"linux\"", server.Body); Assert.Contains("\"message\":\"note\"", server.Body); Assert.Contains("\"email\":\"a@example.org\"", server.Body);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL", null); }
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

using System;
using System.IO;
using System.Linq;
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
    public void FailureIsLoggedScrubbedInTheSpecFormat()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-rt-" + Guid.NewGuid().ToString("N"));
        Environment.SetEnvironmentVariable("NEXTCAL_HOME", dir);
        try
        {
            Pwa.LogFailure(new SetupFailure("site", "firefoxpwa site install", 1, "Error: locked by jane.doe@example.com\nsecond"));
            var log = File.ReadAllText(Path.Combine(dir, "manly-calendar.log"));
            Assert.Contains("setup failed: step=site command=\"firefoxpwa site install\" exit=1 output: Error: locked by [email] | second", log);
            Assert.DoesNotContain("jane.doe", log);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public void TheSetupLogHasOneLinePerCommandAndIsScrubbed()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-sl-" + Guid.NewGuid().ToString("N"));
        Environment.SetEnvironmentVariable("NEXTCAL_HOME", dir);
        try
        {
            Pwa.StartSetupLog();
            var (st, _) = Pwa.Run("cmd.exe", new[] { "/c", "echo", "mail", "bob@example.org" }, step: "site");
            Pwa.LogFailure(new SetupFailure("site", "firefoxpwa site install", 1, "bad"));
            Pwa.Setup!.Finished();
            var lines = File.ReadAllLines(Path.Combine(dir, "setup.log"));
            Assert.Contains("setup start (version", lines[0]);
            Assert.Contains(lines, l => l.Contains("run step=site command=\"cmd.exe /c echo mail [email]\""));
            Assert.Contains(lines, l => l.Contains("done step=site exit=0 output: mail [email]"));
            Assert.Contains(lines, l => l.Contains("setup failed: step=site"));
            Assert.EndsWith("setup finished", lines[^1]);
            Assert.DoesNotContain("bob@", string.Join("\n", lines));
        }
        finally { Pwa.Setup = null; Environment.SetEnvironmentVariable("NEXTCAL_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public void TheFormHasTheFactsAndFiles()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-rf-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(dir);
        Environment.SetEnvironmentVariable("NEXTCAL_HOME", dir);
        try
        {
            File.WriteAllText(Path.Combine(dir, "manly-calendar.log"), "one\r\ntwo\r\n");
            ReportInfo.Failure = new SetupFailureInfo("engine", "firefoxpwa runtime install", 2);
            var f = ReportInfo.Form("error", null, new[] { "Weekly Sync" }, false);
            Assert.Equal(new[] { "about.txt", "app.log" }, f.Files.ConvertAll(x => x.Name));
            var about = f.Files[0].Text;
            foreach (var s in new[] { "App: Calendar Desk ", "System: Windows ", "Chip: ", "Runs translated: ", "Free disk space: ", "Setup stage: Couldn't download the browser engine", "Web app tool: ", "Browser engine: " }) Assert.Contains(s, about);
            Assert.Equal("one\ntwo\n", f.Files[1].Text);
            Assert.Equal("setup.engine_failed", f.Issues[0].Code);
            var json = System.Text.Json.Nodes.JsonNode.Parse(f.BuildJson(ReportForm.TestChallenge, "1"))!;
            Assert.Equal("windows", (string)json["os"]!); Assert.Equal("setup", (string)json["stage"]!); Assert.Equal("download engine", (string)json["step"]!);
            Assert.Equal("windows", (string)json["os"]!);
        }
        finally { ReportInfo.Failure = null; Environment.SetEnvironmentVariable("NEXTCAL_HOME", null); try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public void FeedbackHasNoIssuesAndOnlyAboutTicked()
    {
        var f = ReportInfo.Form("feedback", null, null, true);
        Assert.Empty(f.Issues); Assert.True(f.Files[0].Included); Assert.All(f.Files.Skip(1), x => Assert.False(x.Included));
        Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?labels=feedback&title=Feedback%3A%20&body=", ReportInfo.FeedbackUrl());
    }

    [Fact]
    public void OpenWritesTheAddressWhenAskedTo()
    {
        var file = Path.Combine(Path.GetTempPath(), "cdesk-url-" + Guid.NewGuid().ToString("N") + ".txt");
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", file);
        try { ReportSenders.Open(ReportInfo.FeedbackUrl()); Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?labels=feedback", File.ReadAllText(file)); }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT", null); try { File.Delete(file); } catch (IOException) { } }
    }

    [Fact]
    public async System.Threading.Tasks.Task SendAgainstTheFakeServerChecksTheProofOfWorkAndSchema()
    {
        using var server = new CalendarDesk.Core.Tests.FakeReportServer();
        Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL", server.Url);
        try
        {
            var f = ReportInfo.Form("menu", null, null, true); f.Note = "note"; f.Email = "a@example.org";
            var ses = new ReportSession(f, ReportSenders.ServiceUrl); await ses.SendAsync();
            Assert.Equal("Sent. Report number r-123", ses.Status); Assert.Empty(server.Problems);
            Assert.Contains("\"os\":\"windows\"", server.Body); Assert.Contains("\"message\":\"note\"", server.Body); Assert.Contains("\"email\":\"a@example.org\"", server.Body);
            Assert.StartsWith("CalendarDesk/", server.UserAgent);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_REPORT_URL", null); }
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

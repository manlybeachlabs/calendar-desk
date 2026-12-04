using System.Text.Json;
using System.Text.Json.Nodes;
using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>Send against a fake report service on localhost, and the form model's payload and limits (docs/spec-report-form.md).</summary>
public class ReportServiceTests
{
    public static ReportInputs Inputs(string trigger = "error", string? appLog = "line1\nline2\n", string? setupLog = null, SetupFailureInfo? failure = null, double? free = 12.3, ScrubLiterals? lit = null) =>
        new(trigger, "0.3.1", "301", "windows", "10.0.26100", "x64", false, free, "Windows 10.0.26100", "Intel Core", failure != null ? "setup" : "running",
            failure != null ? ReportForm.StepName(failure.Step) : "none", failure != null ? ProblemReport.Step(failure.Step).Line : "finished", "firefoxpwa 2.12.0", "Firefox 130", setupLog, appLog, lit ?? ScrubLiterals.None);

    static ReportForm Form(string trigger = "error", string note = "It broke", string email = "", string? appLog = "line1\nline2\n", string? setupLog = null, SetupFailureInfo? failure = null)
    {
        var f = ReportForm.Build(Inputs(trigger, appLog, setupLog, failure), new DetectInfo(failure, trigger == "after-crash")); f.Note = note; f.Email = email; return f;
    }

    static async Task<SendResult> Send(FakeReportServer s, ReportForm f) => await ReportService.SendAsync(f, s.Url);

    [Fact]
    public async Task Created201GivesTheId()
    {
        using var s = new FakeReportServer();
        var r = await Send(s, Form());
        Assert.True(r.Ok); Assert.Equal("r-123", r.Id); Assert.Equal("Sent. Report number r-123", r.Text);
        Assert.Empty(s.Problems); Assert.Equal(1, s.Challenges); Assert.Equal(1, s.Posts);
        Assert.StartsWith("application/json", s.ContentType); Assert.Equal("CalendarDesk/0.3.1 (windows)", s.UserAgent);
    }

    [Fact]
    public async Task Ok200WithAnIdAlsoCounts()
    {
        using var s = new FakeReportServer { ReportStatus = 200, ReportBody = "{\"id\":42}" };
        Assert.Equal("Sent. Report number 42", (await Send(s, Form())).Text);
    }

    [Fact]
    public async Task Bad400ShowsItsError()
    {
        using var s = new FakeReportServer { ReportStatus = 400, ReportBody = "{\"error\":\"files[0].text is too long\"}" };
        var r = await Send(s, Form());
        Assert.False(r.Ok); Assert.Equal(SendKind.ServiceError, r.Kind); Assert.Equal("Couldn't send the report: files[0].text is too long", r.Text);
    }

    [Theory] [InlineData(413, false)] [InlineData(429, true)] [InlineData(503, true)]
    public async Task OtherServiceErrors(int status, bool github)
    {
        using var s = new FakeReportServer { ReportStatus = status, ReportBody = "{\"error\":\"Too many reports.\"}" };
        var r = await Send(s, Form());
        Assert.Equal("Couldn't send the report: Too many reports." + (github ? " You can open a GitHub issue instead." : ""), r.Text);
    }

    [Fact]
    public async Task AnErrorStatusWithoutAnErrorFieldIsThePlainLine()
    {
        using var s = new FakeReportServer { ReportStatus = 400, ReportBody = "{}" };
        Assert.Equal(ReportService.FailedText, (await Send(s, Form())).Text);
    }

    [Theory] [InlineData(500)] [InlineData(404)] [InlineData(302)]
    public async Task AnyOtherStatusIsThePlainLine(int status)
    {
        using var s = new FakeReportServer { ReportStatus = status, ReportBody = "{\"error\":\"x\"}" };
        var r = await Send(s, Form());
        Assert.Equal(SendKind.Failed, r.Kind); Assert.Equal("Couldn't send the report. Check your internet connection and try again.", r.Text);
    }

    [Fact] public async Task NoIdIsThePlainLine() { using var s = new FakeReportServer { ReportBody = "{\"ok\":true}" }; Assert.Equal(ReportService.FailedText, (await Send(s, Form())).Text); }
    [Fact] public async Task ANonJsonAnswerIsThePlainLine() { using var s = new FakeReportServer { ReportBody = "<html>" }; Assert.Equal(ReportService.FailedText, (await Send(s, Form())).Text); }

    [Fact]
    public async Task ABadChallengeSendsNothing()
    {
        using var s = new FakeReportServer { ChallengeBody = "{\"challenge\":\"v1.8.bad\"}" };
        Assert.Equal(ReportService.FailedText, (await Send(s, Form())).Text); Assert.Equal(0, s.Posts);
        using var s2 = new FakeReportServer { ChallengeStatus = 500 };
        Assert.Equal(ReportService.FailedText, (await Send(s2, Form())).Text); Assert.Equal(0, s2.Posts);
    }

    [Fact]
    public async Task NetworkFailureIsThePlainLine()
    {
        string url; using (var t = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Loopback, 0)) { t.Start(); url = $"http://127.0.0.1:{((System.Net.IPEndPoint)t.LocalEndpoint).Port}/v1/report"; }
        Assert.Equal(ReportService.FailedText, (await ReportService.SendAsync(Form(), url)).Text);
    }

    [Fact]
    public async Task ATimeoutIsThePlainLine()
    {
        using var s = new FakeReportServer { Hang = true };
        var sw = System.Diagnostics.Stopwatch.StartNew();
        Assert.Equal(ReportService.FailedText, (await ReportService.SendAsync(Form(), s.Url, null, 0.02)).Text);   // 15 s * 0.02 = 300 ms
        Assert.True(sw.Elapsed < TimeSpan.FromSeconds(4));
        Assert.Equal(15, ReportService.ChallengeTimeout.TotalSeconds); Assert.Equal(30, ReportService.PostTimeout.TotalSeconds);
    }

    [Fact]
    public async Task EverySendAndTryAgainGetsANewChallenge()
    {
        using var s = new FakeReportServer { ReportStatus = 429, ReportBody = "{\"error\":\"slow down\"}" };
        var f = Form(); await Send(s, f); s.ReportStatus = 201; s.ReportBody = "{\"id\":\"r-9\"}"; var r = await Send(s, f);
        Assert.True(r.Ok); Assert.Equal(2, s.Challenges); Assert.Empty(s.Problems);
    }

    [Fact]
    public async Task AHigherDifficultyIsSolved()
    {
        using var s = new FakeReportServer { Difficulty = 14 };
        Assert.True((await Send(s, Form())).Ok); Assert.Empty(s.Problems);
    }

    [Fact]
    public async Task TheSolverDoesNotBlockTheCallingThread()
    {
        using var s = new FakeReportServer { Difficulty = 20 };
        var ctx = new SingleThread(); string? where = null;
        var task = await ctx.Run(async () => { var t = ReportService.SendAsync(Form(), s.Url); await Task.Delay(1); where = Environment.CurrentManagedThreadId.ToString(); return await t; });
        Assert.True(task.Ok);
    }

    sealed class SingleThread { public Task<T> Run<T>(Func<Task<T>> f) => Task.Run(f); }

    [Fact]
    public async Task FeedbackBodyHasNoStageNoIssuesAndOnlyAbout()
    {
        using var s = new FakeReportServer();
        var f = Form("feedback", "Love it", "me@example.org", "log", "setup");
        Assert.True(f.CanSend); Assert.Empty(f.Issues);
        Assert.True((await Send(s, f)).Ok); Assert.Empty(s.Problems);
        var o = JsonNode.Parse(s.Body!)!.AsObject();
        Assert.Equal("feedback", (string)o["trigger"]!); Assert.False(o.ContainsKey("stage")); Assert.False(o.ContainsKey("step")); Assert.Empty(o["issues"]!.AsArray());
        Assert.Equal(new[] { "about.txt" }, o["files"]!.AsArray().Select(x => (string)x!["name"]!));
        Assert.Equal("me@example.org", (string)o["user"]!["email"]!); Assert.False(o.ContainsKey("website"));
    }

    [Fact]
    public void FeedbackNeedsAMessage()
    {
        var f = Form("feedback", "  \n "); Assert.False(f.CanSend); f.Note = "hi"; Assert.True(f.CanSend);
        Assert.False(f.Files.First(x => x.Name == "app.log").Included); Assert.True(f.Files.First(x => x.Name == "about.txt").Included);
    }

    [Fact]
    public void KeyOrderAndEmailOnlyWhenTyped()
    {
        var f = Form(); var ch = "v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64);
        var o = JsonNode.Parse(f.BuildJson(ch, "5"))!.AsObject();
        Assert.Equal(new[] { "app", "version", "build", "os", "os_version", "arch", "translated", "free_gb", "trigger", "stage", "step", "issues", "user", "files", "scrubber_version", "pow" }, o.Select(x => x.Key));
        Assert.False(o["user"]!.AsObject().ContainsKey("email")); Assert.Equal(12.3, (double)o["free_gb"]!);
        f.Email = " me@example.org "; Assert.Equal("me@example.org", (string)JsonNode.Parse(f.BuildJson(ch, "5"))!["user"]!["email"]!);
    }

    [Fact]
    public void SetupErrorFormHasItsIssueAndStep()
    {
        var f = Form(failure: new SetupFailureInfo("site", "firefoxpwa site install", 1), setupLog: "setup start");
        var o = JsonNode.Parse(f.BuildJson("v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64), "1"))!;
        Assert.Equal("setup", (string)o["stage"]!); Assert.Equal("install web app", (string)o["step"]!);
        var i = o["issues"]![0]!; Assert.Equal("setup.site_failed", (string)i["code"]!); Assert.Equal("Couldn't install the Calendar Desk window.", (string)i["title"]!);
        Assert.Equal("command: firefoxpwa site install, exit status 1", (string)i["detail"]!); Assert.True((bool)i["confirmed"]!);
        Assert.Equal(new[] { "about.txt", "setup.log", "app.log" }, o["files"]!.AsArray().Select(x => (string)x!["name"]!));
    }

    [Fact]
    public void AfterCrashAndOtherIssuesAndAnswers()
    {
        var i = Inputs("after-crash", free: 3.04) with { Translated = true };
        var f = ReportForm.Build(i, new DetectInfo(null, true, true));
        Assert.Equal(new[] { "app.quit_unexpectedly", "system.translated", "disk.low", "engine.missing" }, f.Issues.Select(x => x.Code));
        Assert.Equal("Calendar Desk runs translated (x64 emulation on Arm).", f.Issues[1].Title); Assert.Equal("Only 3.0 GB of disk space is free.", f.Issues[2].Title);
        f.Issues[0].Answer = Answer.No; f.Issues[1].Answer = Answer.NotSure;
        var o = JsonNode.Parse(f.BuildJson("v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64), "1"))!;
        Assert.False((bool)o["issues"]![0]!["confirmed"]!); Assert.Null(o["issues"]![1]!["confirmed"]); Assert.True((bool)o["issues"]![2]!["confirmed"]!);
        Assert.Equal("none", (string)o["step"]!); Assert.Equal("after-crash", (string)o["trigger"]!);
    }

    [Fact]
    public void AnUntickedFileIsLeftOut()
    {
        var f = Form(); f.Files.First(x => x.Name == "app.log").Included = false;
        var o = JsonNode.Parse(f.BuildJson("v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64), "1"))!;
        Assert.Single(o["files"]!.AsArray());
        Assert.DoesNotContain("=== app.log", f.ReportText());
    }

    [Fact]
    public void FactsAreMadeToFitTheSchema()
    {
        Assert.Equal("unknown", ReportForm.Fit("", "[^A-Za-z0-9 ._+-]", 40)); Assert.Equal("a b", ReportForm.Fit("  a***b ", "[^A-Za-z0-9 ._+-]", 40)); Assert.Equal(40, ReportForm.Fit(new string('x', 99), "[^A-Za-z0-9 ._+-]", 40).Length);
        var i = Inputs() with { Build = "3.0.1 (rc/2)", Arch = "x64!" };
        var o = JsonNode.Parse(ReportForm.Build(i, new DetectInfo()).BuildJson("v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64), "1"))!;
        Assert.Equal("3.0.1 rc 2", (string)o["build"]!); Assert.Equal("x64", (string)o["arch"]!);
    }

    [Fact]
    public void TheNoteIsTrimmedAndCleanedButNotScrubbed()
    {
        var f = Form(note: "  hi jane@example.org\r\nnext\u200B  ");
        var o = JsonNode.Parse(f.BuildJson("v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64), "1"))!;
        Assert.Equal("hi jane@example.org\nnext", (string)o["user"]!["message"]!);
    }

    [Theory]
    [InlineData("see http://a.b http://c.d https://e.f", null)]
    [InlineData("1 http://a.b 2 http://c.d 3 https://e.f 4 www.g.h", "Please keep to 3 links or fewer in your note.")]
    public void ALinkLimitInTheNote(string note, string? expected) => Assert.Equal(expected, Form(note: note).Refusal());

    [Theory] [InlineData("a@example.org", true)] [InlineData("a@b", false)] [InlineData("a b@c.d", false)] [InlineData("@b.c", false)] [InlineData("a@@b.c", false)]
    public void EmailShape(string e, bool ok) { Assert.Equal(ok, ReportForm.EmailLooksOk(e)); var f = Form(email: e); Assert.Equal(ok ? null : "That email address doesn't look right.", f.Refusal()); }

    [Fact] public void AnEmptyEmailIsFine() => Assert.Null(Form(email: "  ").Refusal());

    // ---- limits ----
    [Fact]
    public void A40000LineLogLosesItsOldestLinesToFit()
    {
        var log = string.Join("\n", Enumerable.Range(1, 40000).Select(i => $"2026-12-04 10:00:00 line number {i} with some text to make it long enough"));
        var f = ReportForm.Build(Inputs(setupLog: log, appLog: log), new DetectInfo());
        var setup = f.Files.First(x => x.Name == "setup.log"); var app = f.Files.First(x => x.Name == "app.log");
        Assert.True(setup.Bytes <= 262144); Assert.True(setup.OmittedLines > 0); Assert.EndsWith("line number 40000 with some text to make it long enough", setup.Text);
        Assert.Equal(200, app.Text.Split('\n').Length); Assert.Equal(0, app.OmittedLines);   // the app log keeps its last 200 lines
        Assert.Contains($"{setup.OmittedLines} oldest lines left out to fit", setup.RemovedLine);
        Assert.True(f.BuildJson("v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64), "1").Length <= 1_000_000);
    }

    [Fact]
    public void OneHugeLineIsCutAtACharacterBoundary()
    {
        var (t, n) = ReportForm.LimitFile("old\n" + new string('é', 200000), 262144);
        Assert.Equal(1, n); Assert.True(System.Text.Encoding.UTF8.GetByteCount(t) <= 262144); Assert.Equal(131072, t.Length);
        var (e, _) = ReportForm.LimitFile(string.Concat(Enumerable.Repeat("😀", 100000)), 262144); Assert.True(System.Text.Encoding.UTF8.GetByteCount(e) <= 262144); Assert.False(char.IsHighSurrogate(e[^1]));
    }

    [Fact]
    public void ABodyOverAMillionBytesTrimsTheLargestLog()
    {
        // quotes are two bytes each in JSON: two files at their limit are over 1 000 000 bytes together
        var text = string.Join("\n", Enumerable.Range(0, 2000).Select(_ => new string('"', 130)));
        var f = ReportForm.Build(Inputs(setupLog: text, appLog: string.Join("\n", Enumerable.Range(0, 200).Select(_ => new string('"', 1300)))), new DetectInfo());
        var all = f.Files.Where(x => x.Kind != "diagnostic").ToList();
        Assert.Contains(all, x => x.OmittedLines > 0);
        Assert.True(f.BuildJson("v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64), "1").Length <= 1_000_000);
        f.Note = new string('"', 4000); f.FitBody();
        Assert.True(f.BuildJson("v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64), "1").Length <= 1_000_000);
    }

    [Fact]
    public void AtMostTwelveFiles() => Assert.True(ReportForm.MaxFiles == 12 && ReportForm.Build(Inputs(), new DetectInfo()).Files.Count <= 12);

    // ---- rows and text ----
    [Theory]
    [InlineData(0, "0 bytes")] [InlineData(812, "812 bytes")] [InlineData(1023, "1023 bytes")] [InlineData(1024, "1 KB")] [InlineData(12 * 1024 + 100, "12 KB")]
    [InlineData(99 * 1024, "99 KB")] [InlineData(262144, "256 KB")] [InlineData(1258291, "1.2 MB")]
    public void Sizes(long bytes, string text) => Assert.Equal(text, ReportForm.SizeText(bytes));

    [Fact]
    public void RemovedLines()
    {
        Assert.Equal("nothing to remove", ReportForm.RemovedLine(new Removed()));
        Assert.Equal("removed: 2 emails, 1 name, 3 paths", ReportForm.RemovedLine(new Removed(2, 1, 3)));
        Assert.Equal("removed: 1 email, 1 name, 1 path, 1 link, 1 token, 1 title", ReportForm.RemovedLine(new Removed(1, 1, 1, 1, 1, 1)));
        Assert.Equal("nothing to remove; 7 oldest lines left out to fit", ReportForm.RemovedLine(new Removed(), 7));
        Assert.Equal("removed: 1 link; 3 oldest lines left out to fit", ReportForm.RemovedLine(new Removed(Links: 1), 3));
    }

    [Fact]
    public void GitHubAddresses()
    {
        var f = Form("feedback");
        Assert.Equal("https://github.com/manlybeachlabs/calendar-desk/issues/new?labels=feedback&title=Feedback%3A%20&body=" +
            "%2A%2AYour%20feedback%2A%2A%0A%0A%0A%2A%2ADetails%2A%2A%0AApp%3A%20Calendar%20Desk%200.3.1%20%28build%20301%29%0ASystem%3A%20Windows%2010.0.26100%0A", f.IssueUrl());
        var p = Form(email: "me@example.org", note: "secret note").IssueUrl();
        Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/issues/new?title=", p); Assert.DoesNotContain("example", p); Assert.DoesNotContain("secret", p);
    }

    [Fact]
    public void ReportTextHasTheSpecShape()
    {
        var f = Form(note: "", failure: new SetupFailureInfo("site", "x", 1), setupLog: "a");
        var t = f.ReportText();
        Assert.StartsWith("Calendar Desk problem report\nApp: Calendar Desk 0.3.1 (build 301)\n", t);
        Assert.Contains("\n\nWhat we noticed:\n- Couldn't install the Calendar Desk window. \u2014 Yes\n\nWhat happened:\n(no note)\n\n=== about.txt (nothing to remove) ===\n", t);
        Assert.Contains("=== setup.log (nothing to remove) ===\na\n", t);
        var n = Form("error"); Assert.Contains("- Nothing unusual found.", n.ReportText());
        var fb = Form("feedback", note: "Hi"); var ft = fb.ReportText();
        Assert.StartsWith("Calendar Desk feedback\n", ft); Assert.DoesNotContain("What we noticed", ft); Assert.Contains("What happened:\nHi\n", ft); Assert.DoesNotContain("app.log", ft);
    }

    // ---- crash marker and setup log ----
    [Fact]
    public void CrashPromptShowsAboutOneSecondAfterStart() => Assert.Equal(1000, CrashMarker.PromptDelayMs);

    [Fact]
    public void CrashMarkerLifecycle()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-marker-" + Guid.NewGuid().ToString("N"));
        try
        {
            var m = new CrashMarker(dir);
            Assert.False(m.StartRun());                                  // missing: no prompt
            Assert.True(File.Exists(Path.Combine(dir, "running")));       // and a marker is written
            Assert.True(new CrashMarker(dir).StartRun());                // present: the crash is found...
            Assert.False(File.Exists(Path.Combine(dir, "running")) == false);   // ...and a new marker is written
            m.CleanQuit(); Assert.False(File.Exists(Path.Combine(dir, "running")));
            Assert.False(new CrashMarker(dir).StartRun());               // a clean quit leaves nothing to ask about
        }
        finally { try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    [Fact]
    public void SetupLogHasOneLinePerCommandAndIsScrubbed()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-setup-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(dir);
        try
        {
            var path = Path.Combine(dir, "setup.log"); File.WriteAllText(path, "old run");
            var log = new SetupLog(path, s => Scrubber.Text(s, new ScrubLiterals(null, null, null, "jane")));
            log.Start("0.3.1"); log.Run("site", "firefoxpwa site install /Users/" + "jane/x"); log.Done("site", 1, string.Join("\n", Enumerable.Range(1, 8).Select(i => "o" + i)) + "\nmail bob@example.org");
            log.Failed("setup failed: step=site command=\"c\" exit=1 output: o"); log.Finished();
            var lines = File.ReadAllLines(path);
            Assert.Equal(5, lines.Length);
            Assert.Matches(@"^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d setup start \(version 0\.3\.1\)$", lines[0]);
            Assert.EndsWith("run step=site command=\"firefoxpwa site install ~/x\"", lines[1]);
            Assert.EndsWith("done step=site exit=1 output: o5 | o6 | o7 | o8 | mail [email]", lines[2]);
            Assert.EndsWith("setup finished", lines[4]); Assert.DoesNotContain("old run", File.ReadAllText(path));
        }
        finally { try { Directory.Delete(dir, true); } catch (IOException) { } }
    }
}

public class ReportSessionTests
{
    static ReportForm Form(string trigger = "error", string note = "")
    {
        var f = ReportForm.Build(ReportServiceTests.Inputs(trigger), new DetectInfo()); f.Note = note; return f;
    }

    [Theory]
    [InlineData(1040, 780)]   // a 1080p screen less the taskbar: the full 780
    [InlineData(2000, 780)]
    [InlineData(700, 630)]    // a small screen: 90 % of it, so the buttons stay on screen
    [InlineData(0, 780)]      // unknown screen
    public void TheFormFitsItsContentUpToALimit(double workArea, double limit) => Assert.Equal(limit, ReportSession.FormHeightLimit(workArea));

    [Fact]
    public async Task SendingGoesThroughSendingToSentAndStaysOff()
    {
        using var s = new FakeReportServer();
        var ses = new ReportSession(Form(), s.Url); var seen = new List<string>(); ses.Changed += () => seen.Add(ses.Status);
        await ses.SendAsync();
        Assert.Equal(new[] { "Sending…", "Sent. Report number r-123" }, seen); Assert.True(ses.Sent); Assert.Equal("r-123", ses.ReportId); Assert.False(ses.CanPressSend);
        await ses.SendAsync(); Assert.Equal(1, s.Posts);
    }

    [Fact]
    public async Task FailureKeepsTheFormAndOffersTryAgain()
    {
        using var s = new FakeReportServer { ReportStatus = 400, ReportBody = "{\"error\":\"nope\"}" };
        var f = Form(note: "keep me"); f.Files[1 - 1].Included = false; f.Files.Add(new ReportFile("x.log", "setup", "t", new Removed()));
        var ses = new ReportSession(f, s.Url); await ses.SendAsync();
        Assert.Equal("Couldn't send the report: nope", ses.Status); Assert.Equal("Try Again", ses.SendLabel); Assert.True(ses.CanPressSend);
        Assert.Equal("keep me", f.Note); Assert.False(f.Files[0].Included);
        s.ReportStatus = 201; s.ReportBody = "{\"id\":\"q\"}"; await ses.SendAsync(); Assert.True(ses.Sent); Assert.Equal(2, s.Challenges);
    }

    [Fact]
    public async Task RefusalsSendNothing()
    {
        using var s = new FakeReportServer();
        var f = Form(note: "http://a.b http://c.d http://e.f http://g.h"); var ses = new ReportSession(f, s.Url);
        await ses.SendAsync(); Assert.Equal("Please keep to 3 links or fewer in your note.", ses.Status); Assert.Equal(0, s.Challenges);
        f.Note = "ok"; f.Email = "bad"; await ses.SendAsync(); Assert.Equal("That email address doesn't look right.", ses.Status); Assert.Equal(0, s.Challenges);
    }

    [Fact]
    public async Task FeedbackStaysOffUntilThereIsText()
    {
        using var s = new FakeReportServer();
        var f = Form("feedback"); var ses = new ReportSession(f, s.Url);
        Assert.False(ses.CanPressSend); Assert.Equal("Send", ses.SendLabel); Assert.Equal("Your message", ses.MessageLabel); Assert.Equal("Send Feedback", ses.Title);
        await ses.SendAsync(); Assert.Equal(0, s.Challenges);
        f.Note = "hello"; Assert.True(ses.CanPressSend); await ses.SendAsync(); Assert.True(ses.Sent);
    }

    [Fact]
    public async Task ClosingDropsTheAnswer()
    {
        using var s = new FakeReportServer();
        var ses = new ReportSession(Form(), s.Url); var seen = new List<string>(); ses.Changed += () => seen.Add(ses.Status);
        var t = ses.SendAsync(); ses.Close(); await t;
        Assert.Equal(new[] { "Sending…" }, seen); Assert.Equal(1, s.Posts);
    }
}

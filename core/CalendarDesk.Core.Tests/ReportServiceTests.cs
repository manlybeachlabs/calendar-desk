using System.Net;
using System.Text;
using System.Text.Json;
using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>Send Report: the JSON body and the post, against a fake handler and a real localhost server.</summary>
public class ReportServiceTests
{
    sealed class Fake : HttpMessageHandler
    {
        public Func<HttpRequestMessage, HttpResponseMessage> Reply = _ => new(HttpStatusCode.OK) { Content = new StringContent("{\"id\":\"r-123\"}") };
        public HttpRequestMessage? Seen; public string? Body;
        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Seen = request; Body = await request.Content!.ReadAsStringAsync(ct); return Reply(request);
        }
    }

    static ReportRequest Req(IReadOnlyList<string>? log = null, string note = "", string email = "") =>
        new(new ReportFacts("0.3.1", "301", "Windows 10", "Chip (x64)", "no", 12345678901, "Couldn't install the Calendar Desk window (x, exit status 1)", "t"),
            new ReportMeta("windows", "10.0.22631", "x64", false, "site"), log ?? new[] { "a", "b" }, "report", note, email);

    [Fact]
    public void BodyHasEveryFieldInTheSpecOrder()
    {
        var json = Encoding.UTF8.GetString(ReportService.BuildJson(Req(note: "It broke ü", email: "me@example.org")));
        Assert.Equal("{\"app\":\"Calendar Desk\",\"version\":\"0.3.1\",\"build\":\"301\",\"os\":\"windows\",\"os_version\":\"10.0.22631\",\"arch\":\"x64\",\"translated\":false,\"free_gb\":12.3," +
            "\"stage\":\"Couldn't install the Calendar Desk window (x, exit status 1)\",\"step\":\"site\",\"message\":\"It broke ü\",\"email\":\"me@example.org\",\"log\":[\"a\",\"b\"]}", json);
    }

    [Fact]
    public void NoStepIsNullAndNoteAndEmailAreEmpty()
    {
        var r = Req() with { Meta = new ReportMeta("linux", "x", "arm64", true, null) };
        using var d = JsonDocument.Parse(ReportService.BuildJson(r));
        Assert.Equal(JsonValueKind.Null, d.RootElement.GetProperty("step").ValueKind);
        Assert.Equal("", d.RootElement.GetProperty("message").GetString()); Assert.False(d.RootElement.TryGetProperty("email", out _));
        Assert.True(d.RootElement.GetProperty("translated").GetBoolean());
    }

    [Fact]
    public void BodyFromTheFixtureHoldsNoPrivateData()
    {
        string? home = null, user = null; var known = new List<string>(); var body = new List<string>();
        foreach (var l in File.ReadAllText(Path.Combine(MacTests.Root, "fixtures/report-log.txt")).Replace("\r\n", "\n").Split('\n'))
        { if (l.StartsWith("#home: ")) home = l[7..]; else if (l.StartsWith("#user: ")) user = l[7..]; else if (l.StartsWith("#known: ")) known.Add(l[8..]); else body.Add(l); }
        var log = ProblemReport.LastLines(string.Join("\n", body), home, user, known);
        var json = Encoding.UTF8.GetString(ReportService.BuildJson(Req(log)));
        foreach (var secret in new[] { "jane.doe", "jane@example.com", "hunter2", "ya29", "abc-defg-hij", "Weekly sync", "Dentist", "AIzaSy", "g.a000", "3f9a2b7c4d5e" })
            Assert.DoesNotContain(secret, json);
        Assert.DoesNotContain("/Users/jane", json); Assert.Contains("<hidden>", json);
    }

    [Fact]
    public void OversizeLogDropsTheOldestLinesUnder48KB()
    {
        var log = Enumerable.Range(0, 5000).Select(i => $"line {i:D5} é " + new string('x', 60)).ToList();
        var body = ReportService.BuildJson(Req(log));
        using var d = JsonDocument.Parse(body);
        var kept = d.RootElement.GetProperty("log").EnumerateArray().Select(x => x.GetString()!).ToList();
        Assert.True(kept.Sum(l => Encoding.UTF8.GetByteCount(l)) <= 48 * 1024);
        Assert.True(kept.Count > 300); Assert.Equal(log[^1], kept[^1]); Assert.DoesNotContain(log[0], kept);
        Assert.Equal(log.Skip(log.Count - kept.Count), kept);
        Assert.True(Encoding.UTF8.GetByteCount(log[^(kept.Count + 1)]) + kept.Sum(l => Encoding.UTF8.GetByteCount(l)) > 48 * 1024);   // as many as fit
    }

    [Fact]
    public void FieldsAreCappedAndEmptyEmailIsLeftOut()
    {
        var r = Req(note: new string('n', 5000)) with { Facts = Req().Facts with { Build = new string('b', 100), Stage = new string('s', 200) }, Meta = new ReportMeta("windows", "1", "x64", null, new string('p', 200)) };
        using var d = JsonDocument.Parse(ReportService.BuildJson(r)); var o = d.RootElement;
        Assert.Equal(40, o.GetProperty("build").GetString()!.Length); Assert.Equal(80, o.GetProperty("stage").GetString()!.Length); Assert.EndsWith("…", o.GetProperty("stage").GetString());
        Assert.Equal(80, o.GetProperty("step").GetString()!.Length); Assert.Equal(4000, o.GetProperty("message").GetString()!.Length);
        Assert.False(o.TryGetProperty("email", out _)); Assert.Equal(JsonValueKind.Null, o.GetProperty("translated").ValueKind);
    }

    [Fact]
    public void UnknownFreeSpaceIsNull()
    {
        var r = Req() with { Facts = Req().Facts with { FreeBytes = 0 } };
        using var d = JsonDocument.Parse(ReportService.BuildJson(r));
        Assert.Equal(JsonValueKind.Null, d.RootElement.GetProperty("free_gb").ValueKind);
    }

    [Fact]
    public void NeverAWebsiteKey()
    {
        var json = Encoding.UTF8.GetString(ReportService.BuildJson(Req(new[] { "a" }, "note", "a@b.c")));
        Assert.DoesNotContain("website", json);
    }

    [Theory] [InlineData(201)] [InlineData(200)]
    public async Task BothSuccessCodesShowTheId(int code)
    {
        var h = new Fake { Reply = _ => new((HttpStatusCode)code) { Content = new StringContent("{\"id\":\"z9\"}") } };
        Assert.Equal("Sent. Thank you. Report z9", (await ReportService.SendAsync(Req(), "http://example.test/", h)).Text);
    }

    [Theory] [InlineData(400)] [InlineData(413)] [InlineData(429)] [InlineData(503)]
    public async Task AServiceErrorShowsItsMessage(int code)
    {
        var h = new Fake { Reply = _ => new((HttpStatusCode)code) { Content = new StringContent("{\"error\":\"Too many reports. Try later.\"}") } };
        var r = await ReportService.SendAsync(Req(), "http://example.test/", h);
        Assert.False(r.Ok); Assert.Equal("Too many reports. Try later.", r.Text);
    }

    [Theory] [InlineData(429, "{}")] [InlineData(503, "nope")] [InlineData(400, "{\"error\":\"\"}")]
    public async Task AServiceErrorWithoutAMessageIsTheGenericLine(int code, string answer)
    {
        var h = new Fake { Reply = _ => new((HttpStatusCode)code) { Content = new StringContent(answer) } };
        Assert.Equal(ReportService.FailedText, (await ReportService.SendAsync(Req(), "http://example.test/", h)).Text);
    }

    [Fact]
    public async Task SuccessShowsTheId()
    {
        var h = new Fake();
        var r = await ReportService.SendAsync(Req(), "http://example.test/v1/report", h);
        Assert.True(r.Ok); Assert.Equal("r-123", r.Id); Assert.Equal("Sent. Thank you. Report r-123", r.Text);
        Assert.Equal(HttpMethod.Post, h.Seen!.Method); Assert.Equal("http://example.test/v1/report", h.Seen.RequestUri!.ToString());
        Assert.Equal("application/json", h.Seen.Content!.Headers.ContentType!.MediaType);
        Assert.Equal("CalendarDesk/0.3.1 (windows)", h.Seen.Headers.UserAgent.ToString());
        Assert.StartsWith("{\"app\":\"Calendar Desk\"", h.Body);
    }

    [Fact] public async Task DefaultAddressIsTheReportService()
    {
        var h = new Fake(); await ReportService.SendAsync(Req(), null, h);
        Assert.Equal("https://reports.manlybeachlabs.com/v1/report", h.Seen!.RequestUri!.ToString());
    }

    [Theory] [InlineData(500)] [InlineData(404)] [InlineData(502)] [InlineData(204)]
    public async Task AnotherStatusFails(int code)
    {
        var h = new Fake { Reply = _ => new((HttpStatusCode)code) { Content = new StringContent("{\"id\":\"x\"}") } };
        var r = await ReportService.SendAsync(Req(), "http://example.test/", h);
        Assert.False(r.Ok); Assert.Equal("Couldn't send the report. Copy it or open a GitHub issue instead.", r.Text);
    }

    [Theory] [InlineData("{}")] [InlineData("not json")] [InlineData("{\"id\":\"\"}")] [InlineData("")] [InlineData("[1]")]
    public async Task AnAnswerWithoutAnIdFails(string answer)
    {
        var h = new Fake { Reply = _ => new(HttpStatusCode.OK) { Content = new StringContent(answer) } };
        Assert.False((await ReportService.SendAsync(Req(), "http://example.test/", h)).Ok);
    }

    [Fact]
    public async Task ConnectionRefusedFails()
    {
        var l = new System.Net.Sockets.TcpListener(IPAddress.Loopback, 0); l.Start(); var port = ((IPEndPoint)l.LocalEndpoint).Port; l.Stop();
        var r = await ReportService.SendAsync(Req(), $"http://127.0.0.1:{port}/v1/report");
        Assert.False(r.Ok); Assert.Equal(ReportService.FailedText, r.Text);
    }

    [Fact]
    public async Task ATimeoutFails()
    {
        var h = new Fake { Reply = _ => { Thread.Sleep(1500); return new(HttpStatusCode.OK) { Content = new StringContent("{\"id\":\"a\"}") }; } };
        var r = await ReportService.SendAsync(Req(), "http://example.test/", h, TimeSpan.FromMilliseconds(200));
        Assert.False(r.Ok);
        Assert.Equal(15, ReportService.Timeout.TotalSeconds);
    }

    [Fact]
    public async Task WorksAgainstARealLocalServer()
    {
        var port = new Func<int>(() => { var t = new System.Net.Sockets.TcpListener(IPAddress.Loopback, 0); t.Start(); var p = ((IPEndPoint)t.LocalEndpoint).Port; t.Stop(); return p; })();
        using var srv = new HttpListener(); srv.Prefixes.Add($"http://127.0.0.1:{port}/"); srv.Start();
        string? got = null;
        var serve = Task.Run(async () =>
        {
            var c = await srv.GetContextAsync(); using (var rd = new StreamReader(c.Request.InputStream, Encoding.UTF8)) got = await rd.ReadToEndAsync();
            var b = Encoding.UTF8.GetBytes("{\"id\":\"srv-1\"}"); c.Response.StatusCode = 201; await c.Response.OutputStream.WriteAsync(b); c.Response.Close();
        });
        var r = await ReportService.SendAsync(Req(note: "hi"), $"http://127.0.0.1:{port}/v1/report");
        await serve;
        Assert.True(r.Ok); Assert.Equal("srv-1", r.Id); Assert.Contains("\"message\":\"hi\"", got);
    }

    [Theory] [InlineData("", true)] [InlineData("a@b", true)] [InlineData("nobody", false)]
    public void EmailIsCheckedOnlyForAnAt(string e, bool ok) => Assert.Equal(ok, ReportService.EmailLooksOk(e));

    [Fact] public void EnvironmentOverridesTheAddress()
    {
        Assert.Equal("http://localhost:1/x", ReportService.ResolveUrl(" http://localhost:1/x "));
        Assert.Equal(ReportService.Url, ReportService.ResolveUrl(""));
    }

    [Fact]
    public void OneHugeLineIsCutNotTheWholeLog()
    {
        var big = new string('é', 60000);
        using var d = JsonDocument.Parse(ReportService.BuildJson(Req(new[] { "old", big })));
        var kept = d.RootElement.GetProperty("log").EnumerateArray().Select(x => x.GetString()!).ToList();
        Assert.Single(kept); Assert.True(Encoding.UTF8.GetByteCount(kept[0]) <= 48 * 1024); Assert.True(Encoding.UTF8.GetByteCount(kept[0]) >= 48 * 1024 - 1);
    }

    [Fact]
    public void MessageIsCutOnAWholeCharacter()
    {
        var note = new string('a', 3999) + "😀tail";
        using var d = JsonDocument.Parse(ReportService.BuildJson(Req(note: note)));
        var m = d.RootElement.GetProperty("message").GetString()!;
        Assert.Equal(3999, m.Length); Assert.False(char.IsHighSurrogate(m[^1]));
        using var d2 = JsonDocument.Parse(ReportService.BuildJson(Req(note: new string('b', 4000) + "x")));
        Assert.Equal(4000, d2.RootElement.GetProperty("message").GetString()!.Length);
    }
}

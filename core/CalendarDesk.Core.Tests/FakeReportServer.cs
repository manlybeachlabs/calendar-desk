using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using CalendarDesk.Core;

namespace CalendarDesk.Core.Tests;

/// <summary>A report service on localhost for tests: GET /v1/challenge, POST /v1/report. It checks the proof of work (each challenge once) and that the body follows the v1.1 schema; problems are collected in <see cref="Problems"/>.</summary>
public sealed class FakeReportServer : IDisposable
{
    readonly HttpListener _l = new(); readonly CancellationTokenSource _cts = new();
    public string Url { get; }
    public int Difficulty { get; set; } = 8;
    public int ChallengeStatus { get; set; } = 200;
    public string? ChallengeBody { get; set; }
    public int ReportStatus { get; set; } = 201;
    public string ReportBody { get; set; } = "{\"id\":\"r-123\"}";
    public bool Hang { get; set; }
    public int Challenges, Posts;
    public string? Body; public string? UserAgent; public string? ContentType;
    public List<string> Problems { get; } = new();
    readonly HashSet<string> _issued = new();

    public FakeReportServer()
    {
        int port;
        using (var t = new System.Net.Sockets.TcpListener(IPAddress.Loopback, 0)) { t.Start(); port = ((IPEndPoint)t.LocalEndpoint).Port; }
        Url = $"http://127.0.0.1:{port}/v1/report";
        _l.Prefixes.Add($"http://127.0.0.1:{port}/"); _l.Start();
        _ = Task.Run(Loop);
    }

    async Task Loop()
    {
        while (!_cts.IsCancellationRequested)
        {
            HttpListenerContext c;
            try { c = await _l.GetContextAsync(); } catch { return; }
            _ = Task.Run(() => Handle(c));
        }
    }

    static void Reply(HttpListenerContext c, int status, string body)
    {
        var b = Encoding.UTF8.GetBytes(body); c.Response.StatusCode = status; c.Response.ContentType = "application/json"; c.Response.ContentLength64 = b.Length;
        c.Response.OutputStream.Write(b); c.Response.Close();
    }

    void Handle(HttpListenerContext c)
    {
        try
        {
            if (Hang) { Thread.Sleep(5000); }
            UserAgent = c.Request.UserAgent;
            if (c.Request.Url!.AbsolutePath == "/v1/challenge" && c.Request.HttpMethod == "GET")
            {
                Interlocked.Increment(ref Challenges);
                if (ChallengeStatus != 200) { Reply(c, ChallengeStatus, "{}"); return; }
                var ch = ChallengeBody ?? Fresh();
                Reply(c, 200, ch); return;
            }
            if (c.Request.Url.AbsolutePath == "/v1/report" && c.Request.HttpMethod == "POST")
            {
                Interlocked.Increment(ref Posts);
                ContentType = c.Request.ContentType;
                using var sr = new StreamReader(c.Request.InputStream, Encoding.UTF8); Body = sr.ReadToEnd();
                Check(Body);
                Reply(c, ReportStatus, ReportBody); return;
            }
            Reply(c, 404, "{}");
        }
        catch (Exception e) { lock (Problems) Problems.Add("server: " + e.Message); try { c.Response.Abort(); } catch { } }
    }

    string Fresh()
    {
        var ch = "v1." + Difficulty + ".1764838800000." + Convert.ToHexString(RandomNumberGenerator.GetBytes(16)).ToLowerInvariant() + "." + Convert.ToHexString(RandomNumberGenerator.GetBytes(32)).ToLowerInvariant();
        lock (_issued) _issued.Add(ch);
        return JsonSerializer.Serialize(new { challenge = ch, difficulty = Difficulty });
    }

    void P(string s) { lock (Problems) Problems.Add(s); }

    void Check(string body)
    {
        if (Encoding.UTF8.GetByteCount(body) > 1_048_576) P("body over 1 MB");
        using var d = JsonDocument.Parse(body); var o = d.RootElement;
        foreach (var k in new[] { "app", "version", "build", "os", "os_version", "arch", "trigger", "issues", "user", "files", "scrubber_version", "pow" })
            if (!o.TryGetProperty(k, out _)) P("missing " + k);
        if (o.TryGetProperty("website", out var w) && w.GetString() != "") P("website filled");
        string S(string k) => o.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString()! : "";
        if (!Regex.IsMatch(S("app"), "^[a-z0-9][a-z0-9-]{1,39}$")) P("app");
        if (!Regex.IsMatch(S("version"), @"^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$")) P("version " + S("version"));
        if (!Regex.IsMatch(S("build"), "^[A-Za-z0-9 ._+-]+$") || S("build").Length > 40) P("build");
        if (!new[] { "macos", "windows", "linux" }.Contains(S("os"))) P("os");
        if (S("os_version").Length is < 1 or > 80) P("os_version");
        if (!Regex.IsMatch(S("arch"), "^[A-Za-z0-9_.-]{1,16}$")) P("arch");
        var trigger = S("trigger");
        if (!new[] { "error", "menu", "after-crash", "feedback" }.Contains(trigger)) P("trigger");
        if (trigger != "feedback") foreach (var k in new[] { "stage", "step" }) if (!Regex.IsMatch(S(k), @"^[A-Za-z0-9 _.,'()/-]{1,80}$")) P(k + " " + S(k));
        if (o.GetProperty("issues").GetArrayLength() > 20) P("issues");
        foreach (var i in o.GetProperty("issues").EnumerateArray())
        {
            if (!Regex.IsMatch(i.GetProperty("code").GetString()!, "^[a-z0-9][a-z0-9_.-]{0,63}$")) P("issue code");
            var tl = i.GetProperty("title").GetString()!; if (tl.Length is < 1 or > 200) P("issue title");
            if (i.TryGetProperty("detail", out var dt) && dt.GetString()!.Length > 2000) P("detail");
            if (i.GetProperty("confirmed").ValueKind is not (JsonValueKind.True or JsonValueKind.False or JsonValueKind.Null)) P("confirmed");
            foreach (var p in i.EnumerateObject()) if (p.Name is not ("code" or "title" or "detail" or "confirmed")) P("issue key " + p.Name);
        }
        var u = o.GetProperty("user");
        var msg = u.GetProperty("message").GetString()!; if (msg.Length > 4000) P("message too long"); if (trigger == "feedback" && msg.Length == 0) P("feedback without message");
        if (u.TryGetProperty("email", out var em) && em.GetString()!.Length > 254) P("email");
        foreach (var p in u.EnumerateObject()) if (p.Name is not ("message" or "email")) P("user key " + p.Name);
        var files = o.GetProperty("files"); if (files.GetArrayLength() > 12) P("files");
        foreach (var f in files.EnumerateArray())
        {
            if (!Regex.IsMatch(f.GetProperty("name").GetString()!, "^[A-Za-z0-9][A-Za-z0-9 ._-]{0,119}$")) P("file name");
            if (!new[] { "app-log", "system-log", "crash", "diagnostic", "setup" }.Contains(f.GetProperty("kind").GetString())) P("file kind");
            if (Encoding.UTF8.GetByteCount(f.GetProperty("text").GetString()!) > 262144) P("file text too big");
            var r = f.GetProperty("removed"); int n = 0;
            foreach (var p in r.EnumerateObject()) { n++; if (p.Value.GetInt32() is < 0 or > 1000000) P("count"); }
            if (n != 6) P("removed keys");
        }
        if (S("scrubber_version") != "2") P("scrubber_version");
        var pow = o.GetProperty("pow"); var ch = pow.GetProperty("challenge").GetString()!; var nonce = pow.GetProperty("nonce").GetString()!;
        bool known; lock (_issued) known = _issued.Remove(ch);
        if (!known) P("challenge not issued or used twice");
        if (!Regex.IsMatch(nonce, "^[0-9]{1,20}$")) P("nonce");
        else if (!ProofOfWork.Check(ch, nonce, Math.Max(Difficulty, int.Parse(ch.Split('.')[1])))) P("proof of work does not hold");
    }

    public void Dispose() { _cts.Cancel(); try { _l.Close(); } catch { } }
}

using System.Net;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;

namespace CalendarDesk.Core;

/// <summary>What the JSON body needs besides the facts: the system as the service wants it, and the failed setup step (or null).</summary>
public sealed record ReportMeta(string Os, string OsVersion, string Arch, bool? Translated, string? Step);

/// <summary>Everything a sender needs: the facts, the filtered log lines, the shown report text, and what the person typed.</summary>
public sealed record ReportRequest(ReportFacts Facts, ReportMeta Meta, IReadOnlyList<string> Log, string Report, string Note = "", string Email = "");

public sealed record SendResult(bool Ok, string? Id, string Text);

/// <summary>Send Report: the JSON body (docs/spec-report-problem.md section 2) and the post to the report service. Nothing here runs unless the person pressed Send Report.</summary>
public static class ReportService
{
    public const string Url = "https://reports.manlybeachlabs.com/v1/report";
    /// <summary>The log lines of a report are at most this many UTF-8 bytes in total (the oldest are dropped).</summary>
    public const int LogMaxBytes = 48 * 1024;
    public static readonly TimeSpan Timeout = TimeSpan.FromSeconds(15);
    public const string FailedText = "Couldn't send the report. Copy it or open a GitHub issue instead.";

    /// <summary>NEXTCAL_REPORT_URL (a test server) or the real address.</summary>
    public static string ResolveUrl(string? overrideUrl) => string.IsNullOrWhiteSpace(overrideUrl) ? Url : overrideUrl.Trim();

    public static string UserAgent(string version, string os) => $"CalendarDesk/{version} ({os})";

    public static string SentText(string id) => "Sent. Thank you. Report " + id;

    /// <summary>Only an "@" is checked: an empty email is fine.</summary>
    public static bool EmailLooksOk(string email) => email.Trim().Length == 0 || email.Contains('@');

    /// <summary>Cuts to n UTF-16 units, backing off one when that would split a surrogate pair.</summary>
    static string Cap(string s, int n)
    {
        if (s.Length <= n) return s;
        int end = n; if (end > 0 && char.IsHighSurrogate(s[end - 1])) end--;
        return s[..end];
    }

    /// <summary>Cuts to at most n UTF-8 bytes on a whole character.</summary>
    static string CapBytes(string s, int n)
    {
        if (Encoding.UTF8.GetByteCount(s) <= n) return s;
        int bytes = 0, i = 0;
        while (i < s.Length)
        {
            int len = char.IsHighSurrogate(s[i]) && i + 1 < s.Length ? 2 : 1;
            int b = Encoding.UTF8.GetByteCount(s.AsSpan(i, len));
            if (bytes + b > n) break;
            bytes += b; i += len;
        }
        return s[..i];
    }
    static bool IsServiceError(HttpStatusCode c) => c is HttpStatusCode.BadRequest or HttpStatusCode.RequestEntityTooLarge or (HttpStatusCode)429 or HttpStatusCode.ServiceUnavailable;

    static byte[] Write(ReportRequest r, IReadOnlyList<string> log)
    {
        var f = r.Facts; var m = r.Meta;
        using var ms = new MemoryStream();
        using (var w = new Utf8JsonWriter(ms, new JsonWriterOptions { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping }))
        {
            w.WriteStartObject();
            w.WriteString("app", "Calendar Desk"); w.WriteString("version", f.Version); w.WriteString("build", ProblemReport.Cap(f.Build, 40));
            w.WriteString("os", m.Os); w.WriteString("os_version", m.OsVersion); w.WriteString("arch", m.Arch);
            if (m.Translated is { } t) w.WriteBoolean("translated", t); else w.WriteNull("translated");
            if (f.FreeBytes > 0) w.WriteNumber("free_gb", Math.Round(f.FreeBytes / 1e9, 1, MidpointRounding.AwayFromZero)); else w.WriteNull("free_gb");
            w.WriteString("stage", ProblemReport.Cap(f.Stage, 80));
            if (string.IsNullOrEmpty(m.Step)) w.WriteNull("step"); else w.WriteString("step", ProblemReport.Cap(m.Step, 80));
            w.WriteString("message", Cap(r.Note, 4000));
            if (r.Email.Trim().Length > 0) w.WriteString("email", Cap(r.Email.Trim(), 320));
            w.WriteStartArray("log"); foreach (var l in log) w.WriteStringValue(l); w.WriteEndArray();
            w.WriteEndObject();
        }
        return ms.ToArray();
    }

    /// <summary>The body, UTF-8: the log lines are at most 48 KB in total, the oldest lines dropped until they fit.</summary>
    public static byte[] BuildJson(ReportRequest r)
    {
        var log = r.Log.Select(l => CapBytes(l, LogMaxBytes)).ToList();   // one huge line is cut, not the whole log dropped
        long bytes = log.Sum(l => (long)Encoding.UTF8.GetByteCount(l));
        int first = 0;
        while (bytes > LogMaxBytes && first < log.Count) { bytes -= Encoding.UTF8.GetByteCount(log[first]); first++; }
        return Write(r, first == 0 ? log : log.Skip(first).ToList());
    }

    public static async Task<SendResult> SendAsync(ReportRequest r, string? url = null, HttpMessageHandler? handler = null, TimeSpan? timeout = null)
    {
        try
        {
            using var http = handler != null ? new HttpClient(handler, false) : new HttpClient();
            http.Timeout = timeout ?? Timeout;
            using var req = new HttpRequestMessage(HttpMethod.Post, ResolveUrl(url)) { Content = new ByteArrayContent(BuildJson(r)) };
            req.Content.Headers.ContentType = new System.Net.Http.Headers.MediaTypeHeaderValue("application/json");
            req.Headers.TryAddWithoutValidation("User-Agent", UserAgent(r.Facts.Version, r.Meta.Os));
            using var resp = await http.SendAsync(req).ConfigureAwait(false);
            bool ok = resp.StatusCode is HttpStatusCode.OK or HttpStatusCode.Created;
            if (!ok && !IsServiceError(resp.StatusCode)) return new(false, null, FailedText);
            var text = await resp.Content.ReadAsStringAsync().ConfigureAwait(false);
            using var doc = JsonDocument.Parse(text);
            if (!ok)
                return doc.RootElement.ValueKind == JsonValueKind.Object && doc.RootElement.TryGetProperty("error", out var err) && err.ValueKind == JsonValueKind.String && err.GetString() is { Length: > 0 } msg
                    ? new(false, null, msg) : new(false, null, FailedText);
            if (doc.RootElement.ValueKind == JsonValueKind.Object && doc.RootElement.TryGetProperty("id", out var id)
                && (id.ValueKind == JsonValueKind.String ? id.GetString() : id.ValueKind == JsonValueKind.Number ? id.GetRawText() : null) is { Length: > 0 } s)
                return new(true, s, SentText(s));
            return new(false, null, FailedText);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or OperationCanceledException or JsonException or InvalidOperationException or IOException)
        {
            return new(false, null, FailedText);
        }
    }
}

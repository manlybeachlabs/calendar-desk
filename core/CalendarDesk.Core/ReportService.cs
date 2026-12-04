using System.Globalization;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;

namespace CalendarDesk.Core;

/// <summary>What the JSON body needs besides the facts: the system as the service wants it, and the failed setup step (or null).</summary>
public sealed record ReportMeta(string Os, string OsVersion, string Arch, bool Translated, string? Step);

/// <summary>Everything a sender needs: the facts, the filtered log lines, the shown report text, and what the person typed.</summary>
public sealed record ReportRequest(ReportFacts Facts, ReportMeta Meta, IReadOnlyList<string> Log, string Report, string Note = "", string Email = "");

public sealed record SendResult(bool Ok, string? Id, string Text);

/// <summary>Send Report: the JSON body (docs/spec-report-problem.md section 2) and the post to the report service. Nothing here runs unless the person pressed Send Report.</summary>
public static class ReportService
{
    public const string Url = "https://reports.manlybeachlabs.com/v1/report";
    public const int MaxBytes = 64 * 1024;
    public static readonly TimeSpan Timeout = TimeSpan.FromSeconds(15);
    public const string FailedText = "Couldn't send the report. Copy it or open a GitHub issue instead.";

    /// <summary>NEXTCAL_REPORT_URL (a test server) or the real address.</summary>
    public static string ResolveUrl(string? overrideUrl) => string.IsNullOrWhiteSpace(overrideUrl) ? Url : overrideUrl.Trim();

    public static string UserAgent(string version, string os) => $"CalendarDesk/{version} ({os})";

    public static string SentText(string id) => "Sent. Thank you. Report " + id;

    /// <summary>Only an "@" is checked: an empty email is fine.</summary>
    public static bool EmailLooksOk(string email) => email.Trim().Length == 0 || email.Contains('@');

    static string Cap(string s, int n) => s.Length <= n ? s : s[..n];

    static byte[] Write(ReportRequest r, IReadOnlyList<string> log)
    {
        var f = r.Facts; var m = r.Meta;
        using var ms = new MemoryStream();
        using (var w = new Utf8JsonWriter(ms, new JsonWriterOptions { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping }))
        {
            w.WriteStartObject();
            w.WriteString("app", "Calendar Desk"); w.WriteString("version", f.Version); w.WriteString("build", f.Build);
            w.WriteString("os", m.Os); w.WriteString("os_version", m.OsVersion); w.WriteString("arch", m.Arch); w.WriteBoolean("translated", m.Translated);
            w.WriteNumber("free_gb", Math.Round(f.FreeBytes / 1e9, 1, MidpointRounding.AwayFromZero));
            w.WriteString("stage", f.Stage);
            if (m.Step == null) w.WriteNull("step"); else w.WriteString("step", m.Step);
            w.WriteString("message", Cap(r.Note, 2000)); w.WriteString("email", Cap(r.Email.Trim(), 200));
            w.WriteStartArray("log"); foreach (var l in log) w.WriteStringValue(l); w.WriteEndArray();
            w.WriteEndObject();
        }
        return ms.ToArray();
    }

    /// <summary>The body: UTF-8, at most 64 KB; the oldest log lines are dropped until it fits.</summary>
    public static byte[] BuildJson(ReportRequest r)
    {
        var log = r.Log.ToList();
        var body = Write(r, log);
        // drop in bigger steps first (the body can be far over), then line by line
        while (body.Length > MaxBytes && log.Count > 0)
        {
            int drop = Math.Max(1, log.Count / 8);
            if (body.Length - MaxBytes < 2048) drop = 1;
            log.RemoveRange(0, Math.Min(drop, log.Count));
            body = Write(r, log);
        }
        return body;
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
            if (!resp.IsSuccessStatusCode) return new(false, null, FailedText);
            var text = await resp.Content.ReadAsStringAsync().ConfigureAwait(false);
            using var doc = JsonDocument.Parse(text);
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

using System.Globalization;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace CalendarDesk.Core;

/// <summary>The proof of work of the report service (docs/spec-report-form.md section 4): the first n whose SHA-256 of challenge+n has enough leading zero bits.</summary>
public static class ProofOfWork
{
    public static readonly Regex ChallengeShape = new(@"^v1\.[0-9]{1,2}\.[0-9]{13}\.[0-9a-f]{32}\.[0-9a-f]{64}\z", RegexOptions.CultureInvariant);

    public static bool LeadingZeroBits(ReadOnlySpan<byte> hash, int bits)
    {
        int full = bits / 8;
        for (int i = 0; i < full; i++) if (hash[i] != 0) return false;
        int rest = bits % 8;
        return rest == 0 || (hash[full] >> (8 - rest)) == 0;
    }

    public static bool Check(string challenge, string nonce, int difficulty)
    {
        Span<byte> h = stackalloc byte[32];
        SHA256.HashData(Encoding.UTF8.GetBytes(challenge + nonce), h);
        return LeadingZeroBits(h, difficulty);
    }

    /// <summary>Finds the nonce. CPU only, no UI: call it from a worker thread.</summary>
    public static string Solve(string challenge, int difficulty, CancellationToken ct = default)
    {
        var prefix = Encoding.UTF8.GetBytes(challenge);
        var buf = new byte[prefix.Length + 20];
        Buffer.BlockCopy(prefix, 0, buf, 0, prefix.Length);
        Span<byte> hash = stackalloc byte[32];
        for (ulong n = 0; ; n++)
        {
            if ((n & 0xFFFF) == 0) ct.ThrowIfCancellationRequested();
            var digits = n.ToString(CultureInfo.InvariantCulture);
            int len = Encoding.ASCII.GetBytes(digits, 0, digits.Length, buf, prefix.Length);
            SHA256.HashData(new ReadOnlySpan<byte>(buf, 0, prefix.Length + len), hash);
            if (LeadingZeroBits(hash, difficulty)) return digits;
        }
    }
}

public enum SendKind { Sent, ServiceError, Failed }

/// <summary>What the form shows after a send: the status line, and the report number when sent.</summary>
public sealed record SendResult(SendKind Kind, string? Id, string Text)
{
    public bool Ok => Kind == SendKind.Sent;
}

/// <summary>Send Report: challenge, proof of work, and the post to the report service. Nothing here runs unless the person pressed Send.</summary>
public static class ReportService
{
    public const string Url = "https://reports.manlybeachlabs.com/v1/report";
    public static readonly TimeSpan ChallengeTimeout = TimeSpan.FromSeconds(15), PostTimeout = TimeSpan.FromSeconds(30);
    public const string FailedText = "Couldn't send the report. Check your internet connection and try again.";
    public const string GitHubHint = " You can open a GitHub issue instead.";

    /// <summary>NEXTCAL_REPORT_URL (a test server) or the real address.</summary>
    public static string ResolveUrl(string? overrideUrl) => string.IsNullOrWhiteSpace(overrideUrl) ? Url : overrideUrl.Trim();
    public static string ChallengeUrl(string? overrideUrl) => ResolveUrl(overrideUrl).Replace("/v1/report", "/v1/challenge", StringComparison.Ordinal);
    public static string UserAgent(string version, string os) => $"CalendarDesk/{version} ({os})";
    public static string SentText(string id) => "Sent. Report number " + id;
    public static string ErrorText(string error, int status) => "Couldn't send the report: " + error + (status is 429 or 503 ? GitHubHint : "");

    /// <summary>Checks a challenge answer; returns the challenge and the difficulty to solve, or null when it is not acceptable.</summary>
    public static (string Challenge, int Difficulty)? ParseChallenge(string json)
    {
        try
        {
            using var d = JsonDocument.Parse(json);
            var o = d.RootElement;
            if (o.ValueKind != JsonValueKind.Object || !o.TryGetProperty("challenge", out var c) || c.ValueKind != JsonValueKind.String) return null;
            var ch = c.GetString()!;
            if (!ProofOfWork.ChallengeShape.IsMatch(ch)) return null;
            int diff = int.Parse(ch.Split('.')[1], CultureInfo.InvariantCulture);
            if (o.TryGetProperty("difficulty", out var dv) && dv.ValueKind == JsonValueKind.Number && dv.TryGetInt32(out var n)) diff = Math.Max(n, diff);
            return diff is >= 0 and <= 32 ? (ch, diff) : null;
        }
        catch (Exception e) when (e is JsonException or FormatException or OverflowException) { return null; }
    }

    static bool IsServiceError(HttpStatusCode c) => c is HttpStatusCode.BadRequest or HttpStatusCode.RequestEntityTooLarge or (HttpStatusCode)429 or HttpStatusCode.ServiceUnavailable;

    /// <summary>Gets a new challenge, solves it off the calling thread, posts the report. Never throws for network trouble. <paramref name="timeoutScale"/> shortens both timeouts (tests).</summary>
    public static async Task<SendResult> SendAsync(ReportForm form, string? url = null, HttpMessageHandler? handler = null, double timeoutScale = 1, CancellationToken ct = default)
    {
        var failed = new SendResult(SendKind.Failed, null, FailedText);
        try
        {
            using var http = handler != null ? new HttpClient(handler, false) : new HttpClient();
            http.Timeout = Timeout.InfiniteTimeSpan;
            var i = form.Inputs;
            string ua = UserAgent(i.Version, i.Os);

            using var cts1 = CancellationTokenSource.CreateLinkedTokenSource(ct); cts1.CancelAfter(ChallengeTimeout * timeoutScale);
            using var creq = new HttpRequestMessage(HttpMethod.Get, ChallengeUrl(url));
            creq.Headers.TryAddWithoutValidation("User-Agent", ua);
            string ctext;
            using (var cresp = await http.SendAsync(creq, cts1.Token).ConfigureAwait(false))
            {
                if (cresp.StatusCode != HttpStatusCode.OK) return failed;
                ctext = await cresp.Content.ReadAsStringAsync(cts1.Token).ConfigureAwait(false);
            }
            if (ParseChallenge(ctext) is not { } ch) return failed;

            var nonce = await Task.Run(() => ProofOfWork.Solve(ch.Challenge, ch.Difficulty, ct), ct).ConfigureAwait(false);

            form.FitBody();
            var body = form.BuildJson(ch.Challenge, nonce);
            using var cts2 = CancellationTokenSource.CreateLinkedTokenSource(ct); cts2.CancelAfter(PostTimeout * timeoutScale);
            using var req = new HttpRequestMessage(HttpMethod.Post, ResolveUrl(url)) { Content = new ByteArrayContent(body) };
            req.Content.Headers.ContentType = new System.Net.Http.Headers.MediaTypeHeaderValue("application/json");
            req.Headers.TryAddWithoutValidation("User-Agent", ua);
            using var resp = await http.SendAsync(req, cts2.Token).ConfigureAwait(false);
            bool ok = resp.StatusCode is HttpStatusCode.OK or HttpStatusCode.Created;
            if (!ok && !IsServiceError(resp.StatusCode)) return failed;
            var text = await resp.Content.ReadAsStringAsync(cts2.Token).ConfigureAwait(false);
            using var doc = JsonDocument.Parse(text);
            var root = doc.RootElement;
            if (!ok)
                return root.ValueKind == JsonValueKind.Object && root.TryGetProperty("error", out var err) && err.ValueKind == JsonValueKind.String && err.GetString() is { Length: > 0 } msg
                    ? new(SendKind.ServiceError, null, ErrorText(msg, (int)resp.StatusCode)) : failed;
            if (root.ValueKind == JsonValueKind.Object && root.TryGetProperty("id", out var id)
                && (id.ValueKind == JsonValueKind.String ? id.GetString() : id.ValueKind == JsonValueKind.Number ? id.GetRawText() : null) is { Length: > 0 } s)
                return new(SendKind.Sent, s, SentText(s));
            return failed;
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or OperationCanceledException or JsonException or InvalidOperationException or IOException)
        {
            return failed;
        }
    }
}

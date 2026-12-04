using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>The report form against the goldens of the Python reference (shared/tests/report_reference.py): the payload as parsed JSON, the rows, the Copy text and the GitHub addresses, the literals and the filter.</summary>
public class ReportFormGoldenTests
{
    static string Norm(string s) => s.Replace("\r\n", "\n");
    static string Fixture(string n) => Path.Combine(MacTests.Root, "fixtures", n);
    static string Golden(string n) => Norm(File.ReadAllText(MacTests.Expected(n)));

    public static IEnumerable<object[]> Scenarios() => new[] { "error", "menu", "after-crash", "feedback", "limits" }.Select(x => new object[] { x });

    static string? S(JsonNode? n) => n?.GetValue<string>();

    static string? LogText(JsonNode fx, string key)
    {
        if (fx[key] is JsonArray a) return string.Concat(a.Select(l => S(l) + "\n"));
        if (fx[key + "_generate"] is JsonNode g)
        {
            var t = S(g["template"])!; int count = g["count"]!.GetValue<int>();
            return string.Concat(Enumerable.Range(1, count).Select(i => t.Replace("{n}", i.ToString()) + "\n"));
        }
        return null;
    }

    public static ScrubLiterals Literals(JsonNode? l) => l == null ? ScrubLiterals.None
        : new ScrubLiterals((l["titles"] as JsonArray)?.Select(x => S(x)!).ToList(), S(l["name"]), S(l["computer"]), S(l["account"]));

    public static ReportForm Load(string name)
    {
        var fx = JsonNode.Parse(File.ReadAllText(Fixture($"report-form-{name}.json")))!;
        var f = fx["facts"]!; var a = fx["about"]!;
        var inputs = new ReportInputs(S(fx["trigger"])!, S(f["version"])!, S(f["build"])!, S(f["os"])!, S(f["os_version"])!, S(f["arch"])!,
            f["translated"]?.GetValue<bool>(), f["free_gb"]?.GetValue<double>(), S(f["system"])!, S(f["chip"])!,
            S(fx["stage"]) ?? "", S(fx["step"]) ?? "", S(a["setup_stage"])!, S(a["web_tool"])!, S(a["engine"])!, LogText(fx, "setup_log"), LogText(fx, "app_log"), Literals(fx["literals"]));
        var issues = (fx["issues"] as JsonArray ?? new JsonArray()).Select(i =>
        {
            var x = new Issue(S(i!["code"])!, S(i["title"])!, S(i["detail"]));
            var c = i["confirmed"]?.GetValue<bool>(); x.Answer = c == true ? Answer.Yes : c == false ? Answer.No : Answer.NotSure; return x;
        });
        var ticked = (fx["ticked"] as JsonArray)?.Select(x => S(x)!).ToList();
        var form = ReportForm.Create(inputs, issues, ticked);   // fits the body as the form does when it opens: note and email empty, 30 000 bytes kept free
        form.Note = S(fx["note"]) ?? ""; form.Email = S(fx["email"]) ?? "";
        form.FitBody(0);
        return form;
    }

    [Theory, MemberData(nameof(Scenarios))]
    public void PayloadEqualsTheReferenceAsJson(string name)
    {
        var form = Load(name);
        var mine = JsonNode.Parse(form.BuildJson(ReportForm.TestChallenge, "121421"))!;
        if (name == "limits") SummarizePayload(mine);   // the big scenario's golden holds sizes and SHA-256 of the file texts
        var expected = JsonNode.Parse(File.ReadAllText(Path.Combine(MacTests.Root, "expected", $"report-form-{name}.json")))!;
        Assert.True(JsonNode.DeepEquals(expected, mine), $"payload of {name} differs:\n{mine.ToJsonString(new JsonSerializerOptions { WriteIndented = true, Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping }).Take(3000).Aggregate("", (a, c) => a + c)}");
        Assert.Equal(expected.AsObject().Select(x => x.Key), mine.AsObject().Select(x => x.Key));
        Assert.True(form.BuildJson(ReportForm.TestChallenge, "121421").Length <= 1_000_000);
    }

    static string Sha(string t) => Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(Encoding.UTF8.GetBytes(t))).ToLowerInvariant();

    static void SummarizePayload(JsonNode p)
    {
        foreach (var f in p["files"]!.AsArray())
        {
            var t = S(f!["text"])!;
            f["text"] = new JsonObject { ["sha256"] = Sha(t), ["bytes"] = Encoding.UTF8.GetByteCount(t) };
        }
    }

    /// <summary>The Copy text of the big scenario is replaced by its size and SHA-256 (as the reference's summarize_text).</summary>
    static string SummarizeText(ReportForm form, string rows, string copy, string urls)
    {
        var bytes = Encoding.UTF8.GetByteCount(copy);
        return rows + "---\n" + $"copy text: {bytes} bytes, sha256 {Sha(copy)}\n" + urls;
    }

    [Theory, MemberData(nameof(Scenarios))]
    public void RowsCopyTextAndAddressesEqualTheReference(string name)
    {
        var form = Load(name);
        var urls = "---\nproblem " + form.ProblemIssueUrl() + "\nfeedback " + form.FeedbackIssueUrl() + "\n";
        var text = name == "limits" ? SummarizeText(form, form.RowsText(), form.ReportText(), urls)
            : form.RowsText() + "---\n" + form.ReportText() + urls;
        Assert.Equal(Golden($"report-form-{name}"), text);
    }

    [Fact]
    public void LiteralsMatchTheGolden()
    {
        var (lit, body) = Header(Fixture("report-scrub-literals.txt"));
        var (t, r) = Scrubber.Scrub(body, lit);
        var counts = $"{{\"emails\":{r.Emails},\"names\":{r.Names},\"paths\":{r.Paths},\"links\":{r.Links},\"tokens\":{r.Tokens},\"titles\":{r.Titles}}}";
        Assert.Equal(Golden("report-scrub-literals"), t + "\n---\n" + counts + "\n");
    }

    [Fact]
    public void TheOldLogFixtureMatchesTheRegeneratedFilterGolden()
    {
        var (lit, body) = Header(Fixture("report-log.txt"));
        Assert.Equal(Golden("report-filter"), Scrubber.Scrub(body, lit).Text + "\n");
    }

    static (ScrubLiterals, string) Header(string file)
    {
        var titles = new List<string>(); string? name = null, computer = null, account = null; var body = new List<string>();
        foreach (var l in Norm(File.ReadAllText(file)).Split('\n'))
        {
            var m = System.Text.RegularExpressions.Regex.Match(l, "^#(title|known|name|computer|account|user|home): (.*)$");
            if (!m.Success) body.Add(l);
            else switch (m.Groups[1].Value)
            {
                case "title" or "known": titles.Add(m.Groups[2].Value); break;
                case "account" or "user": account = m.Groups[2].Value; break;
                case "name": name = m.Groups[2].Value; break;
                case "computer": computer = m.Groups[2].Value; break;
            }
        }
        return (new ScrubLiterals(titles, name, computer, account), string.Join("\n", body).TrimEnd('\n'));
    }

    /// <summary>The step 1 report text, kept here only to check the unchanged address part of report-sample.txt.</summary>
    [Fact]
    public void ProblemAddressesMatchTheSampleGolden()
    {
        string Url(string version, string build, string system, string chip, string translated, long free, string stage) =>
            ProblemReport.IssueUrl(new ReportFacts(version, build, system, chip, translated, free, stage, ""));
        var stage = "Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)";
        var urls = new[] { Url("0.3.1", "301", "macOS 15.1.1 (24B91)", "Apple M2 (arm64)", "no", 12345678901, stage),
            Url("0.3.1", "301", "Ünïcode système \U0001F680", "Apple M2 (arm64)", "no", 12345678901, new string('S', 3000)),
            Url("0.3.1", "301", "macOS 15.1.1 (24B91)", "Apple M2 (arm64)", "no", 0, "") };
        var golden = Golden("report-sample").Split("\n---\n");
        Assert.Equal(4, golden.Length);
        Assert.Equal(urls[0], golden[1]); Assert.Equal(urls[1], golden[2]); Assert.Equal(urls[2], golden[3].TrimEnd('\n'));
    }
}

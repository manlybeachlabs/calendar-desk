using System.Text;
using System.Text.Json;
using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>The scrubber (docs/spec-report-form.md section 1) against the contract copy in shared/tests/report-contract.</summary>
public class ScrubberTests
{
    static string Contract => System.IO.Path.Combine(MacTests.Root, "report-contract");
    static string Norm(string s) => s.Replace("\r\n", "\n");

    [Fact]
    public void RulesTableEqualsRulesJson()
    {
        using var d = JsonDocument.Parse(File.ReadAllText(System.IO.Path.Combine(Contract, "rules.json")));
        Assert.Equal(Scrubber.Version, d.RootElement.GetProperty("version").GetString());
        var json = d.RootElement.GetProperty("rules").EnumerateArray().ToList();
        Assert.Equal(json.Count, Scrubber.Rules.Count);
        for (int i = 0; i < json.Count; i++)
        {
            var r = Scrubber.Rules[i];
            Assert.Equal(json[i].GetProperty("id").GetString(), r.Id);
            Assert.Equal(json[i].GetProperty("category").GetString(), r.Category);
            Assert.Equal(json[i].GetProperty("pattern").GetString(), r.Pattern);
            Assert.Equal(json[i].GetProperty("flags").GetString(), r.Flags);
            Assert.Equal(json[i].GetProperty("replacement").GetString(), r.Replacement);
        }
    }

    public static IEnumerable<object[]> Cases() =>
        Directory.GetDirectories(System.IO.Path.Combine(MacTests.Root, "report-contract", "scrub-cases")).OrderBy(x => x, StringComparer.Ordinal).Select(x => new object[] { System.IO.Path.GetFileName(x) });

    static Removed Counts(string file)
    {
        using var d = JsonDocument.Parse(File.ReadAllText(file)); var o = d.RootElement;
        return new Removed(o.GetProperty("emails").GetInt32(), o.GetProperty("names").GetInt32(), o.GetProperty("paths").GetInt32(), o.GetProperty("links").GetInt32(), o.GetProperty("tokens").GetInt32(), o.GetProperty("titles").GetInt32());
    }

    [Theory, MemberData(nameof(Cases))]
    public void EveryScrubCaseByteForByte(string name)
    {
        var dir = System.IO.Path.Combine(Contract, "scrub-cases", name);
        var (text, removed) = Scrubber.Scrub(File.ReadAllText(System.IO.Path.Combine(dir, "input.txt")));
        var expected = File.ReadAllText(System.IO.Path.Combine(dir, "expected.txt"));
        Assert.Equal(Norm(expected), text);
        Assert.Equal(Counts(System.IO.Path.Combine(dir, "removed.json")), removed);
        var (again, none) = Scrubber.Scrub(text);
        Assert.Equal(text, again); Assert.True(none.IsNone);
    }

    [Fact] public void CasesExist() => Assert.True(Cases().Count() >= 9);

    [Fact]
    public void CleanNormalisesLineEndingsAndDropsRefusedCharacters()
    {
        Assert.Equal("a\nb\nc\n", Scrubber.Clean("a\r\nb\rc\n"));
        Assert.Equal("ab", Scrubber.Clean("a\u0000\u0008\u000B\u000C\u000E\u001F\u007F\u00AD\u061C\u200B\u200F\u2028\u202E\u2060\u2069\uFEFFb"));
        Assert.Equal("a\tb\nc \u2010\u00A0", Scrubber.Clean("a\tb\nc \u2010\u00A0"));
    }

    [Fact]
    public void LiteralsInTheSpecOrderWithCounts()
    {
        var lit = new ScrubLiterals(new[] { "Weekly Sync", "ab" }, "Jane Q Public", "Jane's MacBook Pro", "jane");
        var (t, r) = Scrubber.Scrub("weekly SYNC with Jane Q Public on Jane's MacBook Pro / Janes-MacBook-Pro; jane janet ab", lit);
        Assert.Equal("[title] with [name] on [host] / [host]; [user] janet ab", t);
        Assert.Equal(new Removed(Names: 4, Titles: 1), r);
    }

    [Fact] public void HostFormsLongestFirstEachOnce() =>
        Assert.Equal(new[] { "Jane's MacBook Pro", "Jane's-MacBook-Pro", "Janes-MacBook-Pro" }, Scrubber.HostForms("Jane's MacBook Pro"));

    [Fact] public void ShortLiteralsAreSkipped() => Assert.Equal("al and bo", Scrubber.Text("al and bo", new ScrubLiterals(new[] { "al" }, "bo", "xy", "al")));

    [Fact]
    public void ALongLineWithoutBreaksIsFast()
    {
        var sw = System.Diagnostics.Stopwatch.StartNew();
        var big = new string('a', 262144) + "@" + new string('b', 100000);
        Scrubber.Scrub(big); Scrubber.Scrub(new string('/', 200000)); Scrubber.Scrub("Bearer " + new string('x', 200000));
        Assert.True(sw.Elapsed < TimeSpan.FromSeconds(20), sw.Elapsed.ToString());
    }

    [Fact]
    public void ProofOfWorkTestVector()
    {
        var ch = "v1.16.1764838800000." + new string('0', 32) + "." + new string('0', 64);
        Assert.Equal("121421", ProofOfWork.Solve(ch, 16));
        Assert.True(ProofOfWork.Check(ch, "121421", 16)); Assert.False(ProofOfWork.Check(ch, "121420", 16));
    }

    [Fact]
    public void ADifficulty8ChallengeIsSolvedAndChecked()
    {
        var ch = "v1.8.1764838800000." + new string('a', 32) + "." + new string('b', 64);
        var n = ProofOfWork.Solve(ch, 8);
        Assert.True(ProofOfWork.Check(ch, n, 8));
        Assert.Matches("^[0-9]{1,20}$", n);
    }

    [Fact]
    public void ChallengeAnswersAreChecked()
    {
        string C(int d) => "v1." + d + ".1764838800000." + new string('a', 32) + "." + new string('b', 64);
        Assert.Equal((C(8), 8), ReportService.ParseChallenge("{\"challenge\":\"" + C(8) + "\",\"difficulty\":8}"));
        Assert.Equal((C(8), 12), ReportService.ParseChallenge("{\"challenge\":\"" + C(8) + "\",\"difficulty\":12}"));
        Assert.Equal((C(12), 12), ReportService.ParseChallenge("{\"challenge\":\"" + C(12) + "\",\"difficulty\":8}"));
        Assert.Null(ReportService.ParseChallenge("{\"challenge\":\"" + C(33) + "\"}"));
        Assert.Null(ReportService.ParseChallenge("{\"challenge\":\"" + C(8) + "\",\"difficulty\":40}"));
        Assert.Null(ReportService.ParseChallenge("{\"challenge\":\"nope\"}")); Assert.Null(ReportService.ParseChallenge("not json")); Assert.Null(ReportService.ParseChallenge("{}"));
    }
}

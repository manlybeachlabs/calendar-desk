using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace CalendarDesk.Core;

/// <summary>The facts of a problem report (docs/spec-report-problem.md). <see cref="Translated"/> is "no", "yes (Rosetta)" or "yes (x64 on Arm)".</summary>
public sealed record ReportFacts(string Version, string Build, string System, string Chip, string Translated, long FreeBytes, string Stage, string Time);

/// <summary>One step of the Calendar window's setup: its id, the plain line shown in Welcome, and the short stage text of the report.</summary>
public sealed record SetupStep(string Id, string Line)
{
    /// <summary>The line up to its first sentence, without the final full stop ("Couldn't install the Calendar Desk window").</summary>
    public string Short { get { var i = Line.IndexOf(". ", StringComparison.Ordinal); var s = i >= 0 ? Line[..i] : Line; return s.TrimEnd('.'); } }
}

/// <summary>The problem report: the private-data filter, the report text, the GitHub issue address and the mail address, the setup step table and
/// the log line. Pure; it must give the same text as shared/tests/report_reference.py byte for byte.</summary>
public static class ProblemReport
{
    public const string IssueBase = "https://github.com/manlybeachlabs/calendar-desk/issues/new";
    public const int MaxAddress = 1900;

    // ---- setup steps ----
    public static readonly IReadOnlyList<SetupStep> Steps = new[]
    {
        new SetupStep("profile", "Couldn't set up the Calendar Desk window's profile."),
        new SetupStep("site", "Couldn't install the Calendar Desk window."),
        new SetupStep("settings", "Couldn't save the Calendar Desk window's settings."),
        new SetupStep("first-start", "The Calendar Desk window couldn't start for the first time."),
        new SetupStep("engine", "Couldn't download the browser engine for the Calendar Desk window. Check your internet connection."),
    };
    public static readonly SetupStep UnknownStep = new("", "Couldn't open the Calendar Desk window.");

    /// <summary>The step with this id; the "anything else" step for an id that is not in the table.</summary>
    public static SetupStep Step(string? id) => Steps.FirstOrDefault(s => s.Id == id) ?? UnknownStep;
    public static bool IsStep(string? id) => Steps.Any(s => s.Id == id);

    static readonly Regex Word = new(@"^[a-z][a-z-]*$", RegexOptions.CultureInvariant);

    /// <summary>The command as the stage names it: the program's file name and its sub-command words ("firefoxpwa site install"), or "write user.js" for a file it could not write. Never a path, address or id.</summary>
    public static string ShortCommand(string? command)
    {
        var c = (command ?? "").Trim();
        if (c.Length == 0) return "";
        string Leaf(string p) { p = p.Trim().Trim('"', '\''); var i = Math.Max(p.LastIndexOf('/'), p.LastIndexOf('\\')); return i >= 0 ? p[(i + 1)..] : p; }
        if (c.StartsWith("write ", StringComparison.Ordinal)) return "write " + Leaf(c[6..].Trim());
        // the program may be a quoted path with spaces
        string prog, rest;
        if (c[0] == '"' && c.IndexOf('"', 1) is var q and > 0) { prog = c[1..q]; rest = c[(q + 1)..]; }
        else { var sp = c.IndexOf(' '); prog = sp < 0 ? c : c[..sp]; rest = sp < 0 ? "" : c[(sp + 1)..]; }
        var parts = new List<string> { Leaf(prog) };
        foreach (var w in rest.Split(' ', StringSplitOptions.RemoveEmptyEntries))
        {
            if (parts.Count >= 3 || !Word.IsMatch(w)) break;
            parts.Add(w);
        }
        return string.Join(" ", parts);
    }

    /// <summary>"Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)". The command is shortened and the whole text filtered.</summary>
    public static string StageText(string? id, string? command, int? exit)
    {
        var s = Step(id).Short;
        var parts = new List<string>();
        if (ShortCommand(command) is { Length: > 0 } sc) parts.Add(sc);
        if (exit != null) parts.Add("exit status " + exit.Value.ToString(CultureInfo.InvariantCulture));
        return Filter(parts.Count == 0 ? s : $"{s} ({string.Join(", ", parts)})", ScrubLiterals.None);
    }

    /// <summary><c>setup failed: step=&lt;id&gt; command="…" exit=&lt;status|none&gt; output: &lt;last 10 lines joined with " | "&gt;</c>, filtered.</summary>
    public static string LogLine(string? id, string command, int? exit, string output, ScrubLiterals? literals = null)
    {
        var lines = output.Replace("\r", "").Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0).ToList();
        var last = string.Join(" | ", lines.Skip(Math.Max(0, lines.Count - 10)));
        var exitText = exit == null ? "none" : exit.Value.ToString(CultureInfo.InvariantCulture);
        return Filter($"setup failed: step={(string.IsNullOrEmpty(id) ? "unknown" : id)} command=\"{command}\" exit={exitText} output: {last}", literals);
    }

    // ---- the scrubber (docs/spec-report-form.md section 1) ----
    /// <summary>The literals every log line is scrubbed with: this computer's name, the account name, the person's full name, the meeting titles the app holds. Apps may set the two providers.</summary>
    public static Func<string?>? FullNameProvider { get; set; }
    public static Func<IEnumerable<string>>? TitleProvider { get; set; }
    static string? _fullName; static bool _fullNameRead;

    public static ScrubLiterals Ambient()
    {
        if (!_fullNameRead) { try { _fullName = FullNameProvider?.Invoke(); } catch (Exception) { _fullName = null; } _fullNameRead = FullNameProvider != null; }
        IReadOnlyList<string>? titles = null;
        try { titles = TitleProvider?.Invoke().Where(t => !string.IsNullOrEmpty(t)).Distinct().ToList(); } catch (Exception) { }
        return new ScrubLiterals(titles, _fullName, Environment.MachineName, Environment.UserName);
    }

    /// <summary>The line (or text) scrubbed: with these literals, or the ambient ones. Every log line written to disk goes through this.</summary>
    public static string Filter(string text, ScrubLiterals? literals = null) => Scrubber.Text(text, literals ?? Ambient());

    // ---- the report ----
    public static string GB(long bytes) => (bytes / 1e9).ToString("0.0", CultureInfo.InvariantCulture) + " GB";

    public static string FormatTime(DateTimeOffset t) => t.ToString("yyyy-MM-dd HH:mm zzz", CultureInfo.InvariantCulture);

    // ---- addresses ----
    /// <summary>Cuts to n characters (code points) with "…" as the last one.</summary>
    public static string Cap(string s, int n = 120, bool ellipsis = true)
    {
        var runes = s.EnumerateRunes().ToList();
        if (runes.Count <= n) return s;
        var sb = new StringBuilder();
        foreach (var r in runes.Take(ellipsis ? n - 1 : n)) sb.Append(r.ToString());
        return ellipsis ? sb.Append('…').ToString() : sb.ToString();
    }

    /// <summary>Percent-encodes UTF-8; only A-Z a-z 0-9 - . _ ~ stay.</summary>
    public static string Encode(string s)
    {
        var sb = new StringBuilder();
        foreach (var b in Encoding.UTF8.GetBytes(s))
        {
            char c = (char)b;
            if (b < 128 && (char.IsAsciiLetterOrDigit(c) || c is '-' or '.' or '_' or '~')) sb.Append(c);
            else sb.Append('%').Append(b.ToString("X2", CultureInfo.InvariantCulture));
        }
        return sb.ToString();
    }

    public static string IssueTitle(ReportFacts f) => Cap(string.IsNullOrEmpty(f.Stage) ? "Problem report" : "Problem: " + f.Stage);

    static string[] Facts(ReportFacts f) => new[]
    {
        $"App: Calendar Desk {f.Version} (build {f.Build})", "System: " + f.System, "Chip: " + f.Chip, "Runs translated: " + f.Translated,
        "Free disk space: " + GB(f.FreeBytes), "Setup stage: " + f.Stage,
    };

    public static string IssueUrl(ReportFacts f) => IssueUrl(Facts(f), f.Stage);

    /// <summary>Step 1 rules: title "Problem: &lt;stage&gt;", six short facts, the log never in the address.</summary>
    public static string IssueUrl(string[] facts, string stage)
    {
        const string head = "**What happened?**\n(Describe what you did and what you saw.)\n\n";
        const string tail = "\nThe full report is on your clipboard: paste it below.\n\n";
        var title = Encode(Cap(string.IsNullOrEmpty(stage) ? "Problem report" : "Problem: " + stage));
        var body = head + "**Details**\n" + string.Join("\n", facts.Select(x => Cap(x))) + "\n" + tail;
        var u = IssueBase + "?title=" + title + "&body=" + Encode(body);
        if (u.Length > MaxAddress) u = IssueBase + "?title=" + title + "&body=" + Encode(head + tail.TrimStart('\n'));
        return u;
    }
}

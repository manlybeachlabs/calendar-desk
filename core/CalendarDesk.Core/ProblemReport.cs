using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace CalendarDesk.Core;

/// <summary>Where a report goes by e-mail. A placeholder until the owner confirms the address.</summary>
public static class SupportContact
{
    public const string Email = "support@manlybeachlabs.com";
}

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

    /// <summary>"Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)".</summary>
    public static string StageText(string? id, string? command, int? exit)
    {
        var s = Step(id).Short;
        var parts = new List<string>();
        if (!string.IsNullOrEmpty(command)) parts.Add(command);
        if (exit != null) parts.Add("exit status " + exit.Value.ToString(CultureInfo.InvariantCulture));
        return parts.Count == 0 ? s : $"{s} ({string.Join(", ", parts)})";
    }

    /// <summary><c>setup failed: step=&lt;id&gt; command="…" exit=&lt;status|none&gt; output: &lt;last 10 lines joined with " | "&gt;</c>, filtered.</summary>
    public static string LogLine(string? id, string command, int? exit, string output, string? home, string? userName, IEnumerable<string>? known = null)
    {
        var lines = output.Replace("\r", "").Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0).ToList();
        var last = string.Join(" | ", lines.Skip(Math.Max(0, lines.Count - 10)));
        var exitText = exit == null ? "none" : exit.Value.ToString(CultureInfo.InvariantCulture);
        return Filter($"setup failed: step={(string.IsNullOrEmpty(id) ? "unknown" : id)} command=\"{command}\" exit={exitText} output: {last}", home, userName, known ?? Array.Empty<string>());
    }

    // ---- the filter ----
    const RegexOptions O = RegexOptions.CultureInvariant;
    const RegexOptions OI = RegexOptions.CultureInvariant | RegexOptions.IgnoreCase;
    static readonly Regex WinUsers = new(@"\b[A-Z]:[\\/]Users[\\/][^\\/\s""']+", OI);
    static readonly Regex MacUsers = new(@"/Users/(?!Shared\b)[^/\s""']+", O);
    static readonly Regex LinuxHome = new(@"/home/[^/\s""']+", O);
    static readonly Regex DataUri = new(@"data:[A-Za-z0-9.+/-]+;base64,[A-Za-z0-9+/=]+", O);
    static readonly Regex Web = new(@"\b(https?|wss?)://([A-Za-z0-9.-]+(:[0-9]+)?)(/[^\s""'<>)]*)?", OI);
    static readonly Regex Email = new(@"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}", O);
    static readonly Regex Secret = new(@"\b(cookie|set-cookie|authorization|token|access_token|refresh_token|id_token|api[_-]?key|private[_-]?key|secret[_-]?key|client_secret|secret|password|passwd|sid|hsid|ssid|apisid|sapisid|nid|__Secure-[A-Za-z0-9-]*)(\s*[:=]\s*)(Bearer\s+\S+|""[^""]*""|'[^']*'|[^\s;,&]+)", OI);
    static readonly Regex Bearer = new(@"\bBearer\s+[A-Za-z0-9._~+/=-]+", OI);
    static readonly Regex Titled = new(@"\b(title|summary|subject|event)(\s*[:=]\s*)(""[^""]*""|'[^']*')", OI);
    static readonly Regex CalLine = new(@"^(SUMMARY|DESCRIPTION|LOCATION|ATTENDEE|ORGANIZER)\b[^\n]*$", OI | RegexOptions.Multiline);
    static readonly Regex Long = new(@"\b[A-Za-z0-9_-]{32,}\b", O);

    /// <summary>Removes private data from log text, in the order of the spec (section 2).</summary>
    public static string Filter(string text, string? home, string? userName, IEnumerable<string>? known)
    {
        foreach (var k in known ?? Array.Empty<string>())
            if (!string.IsNullOrEmpty(k)) text = Regex.Replace(text, Regex.Escape(k), _ => "<meeting>", OI);
        text = WinUsers.Replace(text, _ => "~");
        if (!string.IsNullOrEmpty(home))
            foreach (var h in new[] { home, home.Replace('\\', '/'), home.Replace('/', '\\') }.Distinct()) text = text.Replace(h, "~", StringComparison.Ordinal);
        text = MacUsers.Replace(text, _ => "~");
        text = LinuxHome.Replace(text, _ => "~");
        text = DataUri.Replace(text, _ => "data:…");
        text = Web.Replace(text, m => !m.Groups[4].Success || m.Groups[4].Value.Length == 0 || m.Groups[4].Value == "/" ? m.Value : m.Groups[1].Value + "://" + m.Groups[2].Value + "/…");
        text = Email.Replace(text, _ => "<email>");
        text = Secret.Replace(text, m => m.Groups[1].Value + m.Groups[2].Value + "<hidden>");
        text = Bearer.Replace(text, _ => "Bearer <hidden>");
        text = Titled.Replace(text, m => m.Groups[1].Value + m.Groups[2].Value + "<hidden>");
        text = CalLine.Replace(text, m => m.Groups[1].Value + ":<hidden>");
        text = Long.Replace(text, _ => "<hidden>");
        if (!string.IsNullOrEmpty(userName) && userName.Length >= 3)
            text = Regex.Replace(text, @"\b" + Regex.Escape(userName) + @"\b", _ => "<user>", OI);
        return text;
    }

    /// <summary>The home folder, user name and known strings come from the caller; this reads the log file text and keeps the last 60 filtered lines.</summary>
    public static IReadOnlyList<string> LastLines(string logText, string? home, string? userName, IEnumerable<string>? known, int count = 60)
    {
        var lines = Filter(logText, home, userName, known).Replace("\r\n", "\n").TrimEnd('\n').Split('\n');
        return lines.Skip(Math.Max(0, lines.Length - count)).ToList();
    }

    // ---- the report ----
    public static string GB(long bytes) => (bytes / 1e9).ToString("0.0", CultureInfo.InvariantCulture) + " GB";

    public static string FormatTime(DateTimeOffset t) => t.ToString("yyyy-MM-dd HH:mm zzz", CultureInfo.InvariantCulture);

    public static string Text(ReportFacts f, IReadOnlyList<string> filteredLog)
    {
        var l = new List<string>
        {
            "Calendar Desk problem report",
            "(Private details are removed: email addresses, meeting titles and links, cookies, tokens, keys and your user name.)", "",
            $"App: Calendar Desk {f.Version} (build {f.Build})", "System: " + f.System, "Chip: " + f.Chip, "Runs translated: " + f.Translated,
            "Free disk space: " + GB(f.FreeBytes), "Setup stage: " + f.Stage, "Time: " + f.Time, "", "Last log lines:",
        };
        l.AddRange(filteredLog.Skip(Math.Max(0, filteredLog.Count - 60)));
        return string.Join("\n", l);
    }

    // ---- addresses ----
    /// <summary>Cuts to n characters (code points) with "…" as the last one.</summary>
    public static string Cap(string s, int n = 120)
    {
        var runes = s.EnumerateRunes().ToList();
        if (runes.Count <= n) return s;
        var sb = new StringBuilder();
        foreach (var r in runes.Take(n - 1)) sb.Append(r.ToString());
        return sb.Append('…').ToString();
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

    public static string IssueUrl(ReportFacts f)
    {
        const string head = "**What happened?**\n(Describe what you did and what you saw.)\n\n";
        const string tail = "\nThe full report is on your clipboard: paste it below.\n\n";
        var title = Encode(IssueTitle(f));
        var body = head + "**Details**\n" + string.Join("\n", Facts(f).Select(x => Cap(x))) + "\n" + tail;
        var u = IssueBase + "?title=" + title + "&body=" + Encode(body);
        if (u.Length > MaxAddress) u = IssueBase + "?title=" + title + "&body=" + Encode(head + tail.TrimStart('\n'));
        return u;
    }

    /// <summary><c>mailto:&lt;email&gt;?subject=&lt;issue title&gt;&amp;body=&lt;short facts and where the full report is saved&gt;</c>, at most 1900 characters (drops the facts when longer).</summary>
    public static string MailtoUrl(ReportFacts f, string email, string reportFile)
    {
        var head = "What happened? (Describe what you did and what you saw.)\n\n";
        var tail = $"\nThe full report is saved in {reportFile} — please attach it.\n";
        var title = Encode(IssueTitle(f));
        var body = head + string.Join("\n", Facts(f).Select(x => Cap(x))) + "\n" + tail;
        var u = $"mailto:{email}?subject={title}&body={Encode(body)}";
        if (u.Length > MaxAddress) u = $"mailto:{email}?subject={title}&body={Encode(head + tail.TrimStart('\n'))}";
        if (u.Length > MaxAddress) u = $"mailto:{email}?subject={title}";
        return u;
    }

    /// <summary>Plain text of the same mail for senders that take subject and body separately (xdg-email).</summary>
    public static (string Subject, string Body) MailParts(ReportFacts f, string reportFile) =>
        (IssueTitle(f), "What happened? (Describe what you did and what you saw.)\n\n" + string.Join("\n", Facts(f).Select(x => Cap(x))) + $"\n\nThe full report is saved in {reportFile} — please attach it.\n");
}

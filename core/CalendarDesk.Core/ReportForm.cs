using System.Globalization;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace CalendarDesk.Core;

/// <summary>The person's answer to "What we noticed".</summary>
public enum Answer { Yes, No, NotSure }

/// <summary>One thing the app noticed (docs/spec-report-form.md section 2) and the answer of the person; the answer starts on Yes.</summary>
public sealed class Issue
{
    public Issue(string code, string title, string? detail = null) { Code = code; Title = title; Detail = detail; }
    public string Code { get; }
    public string Title { get; }
    public string? Detail { get; }
    public Answer Answer { get; set; } = Answer.Yes;
    public bool? Confirmed => Answer switch { Answer.Yes => true, Answer.No => false, _ => null };
    public string AnswerText => Answer switch { Answer.Yes => "Yes", Answer.No => "No", _ => "Not sure" };
}

/// <summary>One file of the report: scrubbed once when the form opens; the text shown by View is the text sent. A file the person unticks is left out.</summary>
public sealed class ReportFile
{
    public ReportFile(string name, string kind, string text, Removed removed, int omittedLines = 0) { Name = name; Kind = kind; Text = text; Removed = removed; OmittedLines = omittedLines; }
    public string Name { get; }
    public string Kind { get; }
    public string Text { get; set; }
    public Removed Removed { get; }
    public int OmittedLines { get; set; }
    public bool Included { get; set; } = true;
    public int Bytes => Encoding.UTF8.GetByteCount(Text);
    public string SizeText => ReportForm.SizeText(Bytes);
    public string RemovedLine => ReportForm.RemovedLine(Removed, OmittedLines);
}

/// <summary>The setup step that failed in this run.</summary>
public sealed record SetupFailureInfo(string? Step, string Command, int? Exit);

/// <summary>What a system hands over when the form opens: the facts, the failed setup step, the logs and the literals to scrub. Nothing here is sent before Send.</summary>
public sealed record ReportInputs(
    string Trigger,                    // error | menu | after-crash | feedback
    string Version, string Build, string Os, string OsVersion, string Arch, bool? Translated, double? FreeGb,
    string Chip,                       // "Apple M2" / the processor name
    string Stage,                      // setup | welcome | running
    SetupFailureInfo? Failure,
    string SetupStageLine,             // the failed step's error line, "welcome" or "finished"
    bool Crashed, bool EngineMissing, string? WebAppTool, string? Engine,
    string? SetupLog, string? AppLog, ScrubLiterals Literals);

/// <summary>The problem report form's model: its issues, files, texts and addresses, and the JSON body. Pure; it must give the same text as shared/tests/report_reference.py.</summary>
public sealed class ReportForm
{
    public const int MaxFiles = 12, MaxFileBytes = 262144, MaxBodyBytes = 1_000_000, AppLogLines = 200, MaxNote = 4000;
    const int BodyReserve = 30_000;   // room for what the person types (the note and an email, escaped)

    public ReportInputs Inputs { get; }
    public bool IsFeedback => Inputs.Trigger == "feedback";
    public List<Issue> Issues { get; } = new();
    public List<ReportFile> Files { get; } = new();
    public string Note { get; set; } = "";
    public string Email { get; set; } = "";

    ReportForm(ReportInputs i) { Inputs = i; }

    // ---------------- building ----------------
    /// <summary>Reads the inputs once: the issues found, the files scrubbed and fitted to the limits.</summary>
    public static ReportForm Build(ReportInputs i)
    {
        var f = new ReportForm(i);
        if (!f.IsFeedback)
        {
            if (i.Failure is { } fail)
            {
                var id = ProblemReport.IsStep(fail.Step) ? fail.Step! : "unknown";
                var cmd = (Scrubber.Scrub("command: " + fail.Command + (fail.Exit != null ? ", exit status " + fail.Exit.Value.ToString(CultureInfo.InvariantCulture) : ""), i.Literals).Text);
                f.Issues.Add(new Issue("setup." + id + "_failed", ProblemReport.Step(id).Line, ProblemReport.Cap(cmd, 2000)));
            }
            if (i.Crashed) f.Issues.Add(new Issue("app.quit_unexpectedly", "Calendar Desk quit unexpectedly last time."));
            if (i.Translated == true) f.Issues.Add(new Issue("system.translated", "Calendar Desk runs translated " + (i.Os == "windows" ? "(x64 emulation on Arm)." : "(Rosetta).")));
            if (i.FreeGb is { } g && g < 5) f.Issues.Add(new Issue("disk.low", "Only " + g.ToString("0.0", CultureInfo.InvariantCulture) + " GB of disk space is free."));
            if (i.EngineMissing) f.Issues.Add(new Issue("engine.missing", "The browser engine is not installed."));
        }
        var files = new List<(string name, string kind, string text)> { ("about.txt", "diagnostic", AboutText(i)) };
        if (i.SetupLog != null) files.Add(("setup.log", "setup", i.SetupLog));
        if (i.AppLog != null) files.Add(("app.log", "app-log", LastLines(i.AppLog, AppLogLines)));
        foreach (var (name, kind, text) in files)
        {
            var (t, removed) = Scrubber.Scrub(text, i.Literals);
            var (fit, omitted) = FitBytes(t, MaxFileBytes);
            f.Files.Add(new ReportFile(name, kind, fit, removed, omitted) { Included = !(f.IsFeedback && kind != "diagnostic") });
        }
        f.FitBody(BodyReserve);
        return f;
    }

    public static string LastLines(string text, int count)
    {
        var lines = Scrubber.Clean(text).TrimEnd('\n').Split('\n');
        return string.Join("\n", lines.Skip(Math.Max(0, lines.Length - count)));
    }

    public static string TranslatedText(ReportInputs i) => i.Translated switch { null => "unknown", false => "no", true => i.Os == "windows" ? "yes (x64 emulation on Arm)" : "yes (Rosetta)" };

    public static string SystemText(ReportInputs i) => (i.Os switch { "macos" => "macOS", "windows" => "Windows", _ => "" }) is { Length: > 0 } n ? n + " " + i.OsVersion : i.OsVersion;

    public static string AboutText(ReportInputs i) => string.Join("\n", new[]
    {
        $"App: Calendar Desk {i.Version} (build {i.Build})",
        "System: " + SystemText(i),
        $"Chip: {i.Chip} ({i.Arch})",
        "Runs translated: " + TranslatedText(i),
        "Free disk space: " + (i.FreeGb is { } g ? g.ToString("0.0", CultureInfo.InvariantCulture) + " GB" : "unknown"),
        "Setup stage: " + i.SetupStageLine,
        "Web app tool: " + (i.WebAppTool is { Length: > 0 } w ? w : "not installed"),
        "Browser engine: " + (i.Engine is { Length: > 0 } e ? e : "not installed"),
    });

    // ---------------- limits ----------------
    /// <summary>A text over the limit loses its oldest lines first; one line over the limit is cut to it at a character boundary. Returns the text and the number of lines left out.</summary>
    public static (string Text, int Omitted) FitBytes(string text, int max)
    {
        if (Encoding.UTF8.GetByteCount(text) <= max) return (text, 0);
        var lines = text.Split('\n');
        long bytes = Encoding.UTF8.GetByteCount(text);
        int first = 0;
        while (first < lines.Length - 1 && bytes > max) { bytes -= Encoding.UTF8.GetByteCount(lines[first]) + 1; first++; }
        var kept = string.Join("\n", lines.Skip(first));
        if (Encoding.UTF8.GetByteCount(kept) > max) kept = CutBytes(kept, max);
        return (kept, first);
    }

    public static string CutBytes(string s, int max)
    {
        int bytes = 0, i = 0;
        while (i < s.Length)
        {
            int len = char.IsHighSurrogate(s[i]) && i + 1 < s.Length ? 2 : 1;
            int b = Encoding.UTF8.GetByteCount(s.AsSpan(i, len));
            if (bytes + b > max) break;
            bytes += b; i += len;
        }
        return s[..i];
    }

    /// <summary>When the JSON body (with <paramref name="reserve"/> bytes for the note and email) is over 1 000 000 bytes, the largest log file loses more of its oldest lines.</summary>
    public void FitBody(int reserve = 0)
    {
        for (int guard = 0; guard < 50; guard++)
        {
            long over = BodySize() + reserve - MaxBodyBytes;
            if (over <= 0) return;
            var big = Files.Where(f => f.Included && f.Kind != "diagnostic").OrderByDescending(f => f.Bytes).FirstOrDefault();
            if (big == null) return;
            var (t, n) = FitBytes(big.Text, (int)Math.Max(0, big.Bytes - over - over / 20 - 64));
            big.Text = t; big.OmittedLines += n;
        }
    }

    long BodySize() => BuildJson("v1.1.0000000000000.00000000000000000000000000000000.0000000000000000000000000000000000000000000000000000000000000000", "0").Length;

    // ---------------- rows and text ----------------
    public static string SizeText(long bytes)
    {
        if (bytes < 1024) return bytes.ToString(CultureInfo.InvariantCulture) + " bytes";
        if (bytes < 1024 * 1024) return Math.Round(bytes / 1024.0, MidpointRounding.AwayFromZero).ToString("0", CultureInfo.InvariantCulture) + " KB";
        return (bytes / 1048576.0).ToString("0.0", CultureInfo.InvariantCulture) + " MB";
    }

    public static string RemovedLine(Removed r, int omitted = 0)
    {
        var parts = new List<string>();
        void Add(int n, string one, string many) { if (n > 0) parts.Add(n.ToString(CultureInfo.InvariantCulture) + " " + (n == 1 ? one : many)); }
        Add(r.Emails, "email", "emails"); Add(r.Names, "name", "names"); Add(r.Paths, "path", "paths"); Add(r.Links, "link", "links"); Add(r.Tokens, "token", "tokens"); Add(r.Titles, "title", "titles");
        var s = parts.Count == 0 ? "nothing to remove" : "removed: " + string.Join(", ", parts);
        return omitted > 0 ? s + "; " + omitted.ToString(CultureInfo.InvariantCulture) + " oldest lines left out to fit" : s;
    }

    public string ReportText()
    {
        var sb = new StringBuilder();
        sb.Append(IsFeedback ? "Calendar Desk feedback" : "Calendar Desk problem report").Append('\n');
        sb.Append(AboutText(Inputs)).Append("\n\n");
        if (!IsFeedback)
        {
            sb.Append("What we noticed:\n");
            if (Issues.Count == 0) sb.Append("- Nothing unusual found.\n");
            foreach (var i in Issues) sb.Append("- ").Append(i.Title).Append(" — ").Append(i.AnswerText).Append('\n');
            sb.Append('\n');
        }
        sb.Append("What happened:\n").Append(Note.Trim().Length > 0 ? Scrubber.Clean(Note.Trim()) : "(no note)").Append('\n');
        foreach (var f in Files.Where(f => f.Included))
            sb.Append("\n=== ").Append(f.Name).Append(" (").Append(f.RemovedLine).Append(") ===\n").Append(f.Text).Append('\n');
        return sb.ToString();
    }

    // ---------------- addresses ----------------
    ReportFacts Legacy() => new(Inputs.Version, Inputs.Build, SystemText(Inputs), Inputs.Chip + " (" + Inputs.Arch + ")", TranslatedText(Inputs),
        Inputs.FreeGb is { } g ? (long)Math.Round(g * 1e9) : 0, Inputs.SetupStageLine == "finished" || Inputs.SetupStageLine == "welcome" ? "" : Inputs.SetupStageLine, "");

    public string IssueUrl() => IsFeedback ? FeedbackUrl(Inputs.Version, Inputs.Build, SystemText(Inputs)) : ProblemReport.IssueUrl(Legacy());

    public static string FeedbackUrl(string version, string build, string system)
    {
        var body = "**Your feedback**\n\n\n**Details**\n" + $"App: Calendar Desk {version} (build {build})\n" + "System: " + system + "\n";
        return ProblemReport.IssueBase + "?labels=feedback&title=" + ProblemReport.Encode("Feedback: ") + "&body=" + ProblemReport.Encode(body);
    }

    // ---------------- checks before sending ----------------
    static readonly Regex LinkWord = new(@"(?:https?://|www\.)\S", RegexOptions.CultureInvariant | RegexOptions.IgnoreCase);
    static readonly Regex EmailShape = new(@"^[^@\s]+@[^@\s]+\.[^@\s]+$", RegexOptions.CultureInvariant);
    public static bool EmailLooksOk(string email) => EmailShape.IsMatch(email.Trim());

    /// <summary>The line to show instead of sending, or null.</summary>
    public string? Refusal()
    {
        if (LinkWord.Matches(Note).Count > 3) return "Please keep to 3 links or fewer in your note.";
        if (Email.Trim().Length > 0 && !EmailLooksOk(Email)) return "That email address doesn't look right.";
        return null;
    }

    public bool CanSend => !IsFeedback || Note.Trim().Length > 0;

    // ---------------- the payload ----------------
    public static string Fit(string s, int limit, string allowed = @"[^A-Za-z0-9 ._+-]")
    {
        var t = Regex.Replace(s ?? "", allowed, " ", RegexOptions.CultureInvariant);
        t = Regex.Replace(t, " {2,}", " ", RegexOptions.CultureInvariant).Trim();
        if (t.Length > limit) t = t[..limit].Trim();
        return t.Length == 0 ? "unknown" : t;
    }

    public static string StepName(string? id) => id switch
    {
        "profile" => "create profile", "site" => "install web app", "settings" => "save settings", "first-start" => "first start", "engine" => "download engine",
        null or "" => "none", _ => "unknown step",
    };

    public byte[] BuildJson(string challenge, string nonce)
    {
        var i = Inputs;
        using var ms = new MemoryStream();
        using (var w = new Utf8JsonWriter(ms, new JsonWriterOptions { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping }))
        {
            w.WriteStartObject();
            w.WriteString("app", "calendar-desk"); w.WriteString("version", i.Version);
            w.WriteString("build", Fit(i.Build, 40)); w.WriteString("os", i.Os);
            w.WriteString("os_version", Fit(i.OsVersion, 80, @"[^\p{L}\p{N} ._()+,/-]")); w.WriteString("arch", Fit(i.Arch, 16, @"[^A-Za-z0-9_.-]"));
            if (i.Translated is { } t) w.WriteBoolean("translated", t); else w.WriteNull("translated");
            if (i.FreeGb is { } g) w.WriteNumber("free_gb", Math.Round(g, 1, MidpointRounding.AwayFromZero)); else w.WriteNull("free_gb");
            w.WriteString("trigger", i.Trigger);
            if (!IsFeedback)
            {
                w.WriteString("stage", i.Stage);
                w.WriteString("step", i.Failure == null ? "none" : StepName(ProblemReport.IsStep(i.Failure.Step) ? i.Failure.Step : "unknown"));
            }
            w.WriteStartArray("issues");
            foreach (var s in IsFeedback ? Enumerable.Empty<Issue>() : Issues)
            {
                w.WriteStartObject(); w.WriteString("code", s.Code); w.WriteString("title", s.Title);
                if (!string.IsNullOrEmpty(s.Detail)) w.WriteString("detail", s.Detail);
                if (s.Confirmed is { } c) w.WriteBoolean("confirmed", c); else w.WriteNull("confirmed");
                w.WriteEndObject();
            }
            w.WriteEndArray();
            w.WriteStartObject("user");
            w.WriteString("message", ProblemReport.Cap(Scrubber.Clean(Note).Trim(), MaxNote));
            if (Email.Trim().Length > 0) w.WriteString("email", Email.Trim());
            w.WriteEndObject();
            w.WriteStartArray("files");
            foreach (var f in Files.Where(f => f.Included).Take(MaxFiles))
            {
                w.WriteStartObject(); w.WriteString("name", f.Name); w.WriteString("kind", f.Kind); w.WriteString("text", f.Text);
                w.WriteStartObject("removed");
                w.WriteNumber("emails", f.Removed.Emails); w.WriteNumber("names", f.Removed.Names); w.WriteNumber("paths", f.Removed.Paths);
                w.WriteNumber("links", f.Removed.Links); w.WriteNumber("tokens", f.Removed.Tokens); w.WriteNumber("titles", f.Removed.Titles);
                w.WriteEndObject(); w.WriteEndObject();
            }
            w.WriteEndArray();
            w.WriteString("scrubber_version", Scrubber.Version);
            w.WriteStartObject("pow"); w.WriteString("challenge", challenge); w.WriteString("nonce", nonce); w.WriteEndObject();
            w.WriteEndObject();
        }
        return ms.ToArray();
    }
}

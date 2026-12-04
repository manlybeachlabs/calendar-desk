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
    public Removed Removed { get; private set; }
    internal void CountPlaceholders() => Removed = ReportForm.PlaceholderCounts(Text);
    public int OmittedLines { get; set; }
    public bool Included { get; set; } = true;
    public int Bytes => Encoding.UTF8.GetByteCount(Text);
    public string SizeText => ReportForm.SizeText(Bytes);
    public string RemovedLine => ReportForm.RemovedLine(Removed, OmittedLines);
}

/// <summary>The setup step that failed in this run.</summary>
public sealed record SetupFailureInfo(string? Step, string Command, int? Exit);

/// <summary>What a system hands over when the form opens (docs/spec-report-form.md section 2). Texts are what about.txt shows; nothing here is sent before Send.</summary>
public sealed record ReportInputs(
    string Trigger,                    // error | menu | after-crash | feedback
    string Version, string Build, string Os, string OsVersion, string Arch, bool? Translated, double? FreeGb,
    string System, string Chip,        // "System:" and "Chip:" in about.txt ("macOS 15.1.1 (24B91)", "Apple M2")
    string Stage, string Step,         // payload: setup | welcome | running; the failed step's plain name or "none" (left out for feedback)
    string SetupStage,                 // "Setup stage:" in about.txt: the failed step's error line, "welcome" or "finished"
    string WebTool, string Engine,     // "firefoxpwa 2.12.0" / "not installed"
    string? SetupLog, string? AppLog, ScrubLiterals Literals);

/// <summary>What the issues of "What we noticed" are found from.</summary>
public sealed record DetectInfo(SetupFailureInfo? Failure = null, bool Crashed = false, bool EngineMissing = false);

/// <summary>The problem report form's model: its issues, files, texts and addresses, and the JSON body. Pure; it must give the same text as shared/tests/report_reference.py.</summary>
public sealed class ReportForm
{
    public const int MaxFiles = 12, MaxFileBytes = 262144, MaxBodyBytes = 1_000_000, AppLogLines = 200, MaxNote = 4000, DefaultReserve = 30_000;
    public const string TestChallenge = "v1.16.1764838800000.00000000000000000000000000000000.0000000000000000000000000000000000000000000000000000000000000000";

    public ReportInputs Inputs { get; }
    public bool IsFeedback => Inputs.Trigger == "feedback";
    public List<Issue> Issues { get; } = new();
    public List<ReportFile> Files { get; } = new();
    public string Note { get; set; } = "";
    public string Email { get; set; } = "";

    ReportForm(ReportInputs i) { Inputs = i; }

    // ---------------- building ----------------
    /// <summary>Finds the issues from what the system noticed, then <see cref="Create"/>.</summary>
    public static ReportForm Build(ReportInputs i, DetectInfo d, int reserve = DefaultReserve) => Create(i, Detect(i, d), null, reserve);

    public static IEnumerable<Issue> Detect(ReportInputs i, DetectInfo d)
    {
        if (i.Trigger == "feedback") yield break;
        if (d.Failure is { } fail)
        {
            var id = ProblemReport.IsStep(fail.Step) ? fail.Step! : "unknown";
            yield return new Issue("setup." + id + "_failed", ProblemReport.Step(id).Line,
                "command: " + fail.Command + (fail.Exit != null ? ", exit status " + fail.Exit.Value.ToString(CultureInfo.InvariantCulture) : ""));
        }
        if (d.Crashed) yield return new Issue("app.quit_unexpectedly", "Calendar Desk quit unexpectedly last time.");
        if (i.Translated == true) yield return new Issue("system.translated", "Calendar Desk runs translated " + (i.Os == "windows" ? "(x64 emulation on Arm)." : "(Rosetta)."));
        if (i.FreeGb is { } g && g < 5) yield return new Issue("disk.low", "Only " + g.ToString("0.0", CultureInfo.InvariantCulture) + " GB of disk space is free.");
        if (d.EngineMissing) yield return new Issue("engine.missing", "The browser engine is not installed.");
    }

    /// <summary>The form with these issues; files scrubbed and fitted to the limits. <paramref name="ticked"/> null: the default (feedback: only about.txt). <paramref name="reserve"/> is room kept for the note and email (-1: do not fit the body yet).</summary>
    public static ReportForm Create(ReportInputs i, IEnumerable<Issue> issues, IEnumerable<string>? ticked = null, int reserve = DefaultReserve)
    {
        var f = new ReportForm(i);
        f.Issues.AddRange(issues);
        var raw = new List<(string name, string kind, string text)> { ("about.txt", "diagnostic", AboutText(i)) };
        if (i.SetupLog != null) raw.Add(("setup.log", "setup", i.SetupLog));
        if (i.AppLog != null) raw.Add(("app.log", "app-log", string.Concat(SplitLines(i.AppLog).TakeLast(AppLogLines))));
        foreach (var (name, kind, text) in raw)
        {
            var (t, _) = Scrubber.Scrub(text, i.Literals);
            var (fit, omitted) = LimitFile(t);
            var removed = PlaceholderCounts(fit);
            f.Files.Add(new ReportFile(name, kind, fit, removed, omitted) { Included = ticked != null ? ticked.Contains(name) : !(f.IsFeedback && kind != "diagnostic") });
        }
        if (reserve >= 0) f.FitBody(reserve);
        return f;
    }

    static readonly (string Cat, Regex Rx)[] CountPatterns =
    {
        ("emails", new(@"\[email\]", Opts)), ("names", new(@"\[(?:host|user|name|ip|mac)\]", Opts)),
        ("names", new(@"(?:^|(?<=[\s""'=(:/]))~(?=[/\\\s""']|$)", Opts)), ("paths", new(@"\[(?:temp|disk)\]", Opts)),
        ("links", new(@"\[meeting link\]", Opts)), ("links", new(@"\?\[removed\]", Opts)),
        ("tokens", new(@"\[token\]", Opts)), ("tokens", new(@"\[private key\]", Opts)), ("titles", new(@"\[title\]", Opts)),
    };
    const RegexOptions Opts = RegexOptions.Multiline | RegexOptions.CultureInvariant;

    /// <summary>The counts of a report (spec: Counts in a report): the placeholders in a file's final text.</summary>
    public static Removed PlaceholderCounts(string text)
    {
        var r = new Removed();
        foreach (var (cat, rx) in CountPatterns) r = r.Plus(cat, rx.Matches(text).Count);
        return r;
    }

    public static string TranslatedText(string os, bool? t) => t switch { null => "unknown", false => "no", true => os switch { "macos" => "yes (Rosetta)", "windows" => "yes (x64 emulation on Arm)", _ => "yes" } };

    public static string AboutText(ReportInputs i) =>
        $"App: Calendar Desk {i.Version} (build {i.Build})\nSystem: {i.System}\nChip: {i.Chip} ({i.Arch})\nRuns translated: {TranslatedText(i.Os, i.Translated)}\n" +
        $"Free disk space: {(i.FreeGb is { } g ? g.ToString("0.0", CultureInfo.InvariantCulture) + " GB" : "unknown")}\nSetup stage: {i.SetupStage}\nWeb app tool: {i.WebTool}\nBrowser engine: {i.Engine}\n";

    // ---------------- limits ----------------
    /// <summary>Lines with their "\n" kept (a last line without one stays as it is). Only "\n" separates lines.</summary>
    public static List<string> SplitLines(string text)
    {
        var parts = text.Split('\n'); var l = new List<string>();
        for (int k = 0; k < parts.Length - 1; k++) l.Add(parts[k] + "\n");
        if (parts[^1].Length > 0) l.Add(parts[^1]);
        return l;
    }

    public static int Utf8(string s) => Encoding.UTF8.GetByteCount(s);

    /// <summary>At most <paramref name="limit"/> bytes, a character split at the end is dropped.</summary>
    public static string CutBytes(string s, int limit)
    {
        if (Utf8(s) <= limit) return s;
        int bytes = 0, i = 0;
        while (i < s.Length)
        {
            int len = char.IsHighSurrogate(s[i]) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1]) ? 2 : 1;
            int b = Encoding.UTF8.GetByteCount(s.AsSpan(i, len));
            if (bytes + b > limit) break;
            bytes += b; i += len;
        }
        return s[..i];
    }

    /// <summary>At most 262144 bytes: oldest lines first; one line over the limit is cut at a character boundary. Returns the text and the lines left out.</summary>
    public static (string Text, int Omitted) LimitFile(string text, int limit = MaxFileBytes)
    {
        if (Utf8(text) <= limit) return (text, 0);
        var lines = SplitLines(text);
        long size = Utf8(text); int i = 0;
        while (size > limit && lines.Count - i > 1) { size -= Utf8(lines[i]); i++; }
        return (CutBytes(string.Concat(lines.Skip(i)), limit), i);
    }

    /// <summary>Whole body at most 1 000 000 bytes (plus <paramref name="reserve"/> kept for what the person types): while too big, the ticked log file with the most text loses its oldest line.</summary>
    public void FitBody(int reserve = 0)
    {
        long size = BuildJson(TestChallenge, "121421").Length + reserve;
        var lines = new Dictionary<string, List<string>>();
        while (size > MaxBodyBytes)
        {
            ReportFile? f = null;
            foreach (var c in Files) if (c.Included && c.Kind is "setup" or "app-log" && c.Text.Length > 0 && (f == null || c.Bytes > f.Bytes)) f = c;
            if (f == null) break;
            if (!lines.TryGetValue(f.Name, out var ls)) lines[f.Name] = ls = SplitLines(f.Text);
            if (ls.Count <= 1)
            {
                f.Text = CutBytes(f.Text, (int)Math.Max(0, f.Bytes - (size - MaxBodyBytes)));
                ls.Clear(); if (f.Text.Length > 0) ls.Add(f.Text);
                size = BuildJson(TestChallenge, "121421").Length + reserve;
                continue;
            }
            var gone = ls[0]; ls.RemoveAt(0);
            f.OmittedLines++; f.Text = string.Concat(ls);
            size -= EscapedLength(gone);
        }
        foreach (var f in Files) f.CountPlaceholders();   // the counts are those of the final text, also after the body was trimmed
    }

    // ---------------- JSON (as Python's json.dumps(ensure_ascii=False, separators=(',', ':')) writes it) ----------------
    static int EscapedLength(string s) => Utf8(Escape(s)) - 2;

    public static string Escape(string s)
    {
        var sb = new StringBuilder(s.Length + 2).Append('"');
        foreach (var c in s)
            switch (c)
            {
                case '"': sb.Append("\\\""); break;
                case '\\': sb.Append("\\\\"); break;
                case '\n': sb.Append("\\n"); break;
                case '\r': sb.Append("\\r"); break;
                case '\t': sb.Append("\\t"); break;
                case '\b': sb.Append("\\b"); break;
                case '\f': sb.Append("\\f"); break;
                default: if (c < 0x20) sb.Append("\\u").Append(((int)c).ToString("x4", CultureInfo.InvariantCulture)); else sb.Append(c); break;
            }
        return sb.Append('"').ToString();
    }

    // ---------------- rows and text ----------------
    public static string SizeText(long n)
    {
        if (n < 1024) return n.ToString(CultureInfo.InvariantCulture) + " bytes";
        long kb = (n + 512) / 1024;
        if (kb < 1024) return kb.ToString(CultureInfo.InvariantCulture) + " KB";
        long tenths = (n * 10 + 524288) / 1048576;
        return (tenths / 10).ToString(CultureInfo.InvariantCulture) + "." + (tenths % 10).ToString(CultureInfo.InvariantCulture) + " MB";
    }

    public static string RemovedLine(Removed r, int omitted = 0)
    {
        var parts = new List<string>();
        void Add(int n, string one, string many) { if (n > 0) parts.Add(n.ToString(CultureInfo.InvariantCulture) + " " + (n == 1 ? one : many)); }
        Add(r.Emails, "email", "emails"); Add(r.Names, "name", "names"); Add(r.Paths, "path", "paths"); Add(r.Links, "link", "links"); Add(r.Tokens, "token", "tokens"); Add(r.Titles, "title", "titles");
        var s = parts.Count == 0 ? "nothing to remove" : "removed: " + string.Join(", ", parts);
        return omitted > 0 ? s + "; " + omitted.ToString(CultureInfo.InvariantCulture) + " oldest lines left out to fit" : s;
    }

    /// <summary>The rows of the file list as a test prints them: <c>[x] name | size | removed line</c>.</summary>
    public string RowsText() => string.Concat(Files.Select(f => $"[{(f.Included ? "x" : " ")}] {f.Name} | {f.SizeText} | {f.RemovedLine}\n"));

    static string Strip(string s) => s.Trim(' ', '\t', '\n');

    /// <summary>The note as sent: cleaned, trimmed of spaces, tabs and line ends at both ends, at most 4000 characters.</summary>
    public string NoteText => ProblemReport.Cap(Strip(Scrubber.Clean(Note)), MaxNote, false);

    public string ReportText()
    {
        var sb = new StringBuilder();
        sb.Append(IsFeedback ? "Calendar Desk feedback\n" : "Calendar Desk problem report\n").Append(Files.First(f => f.Name == "about.txt").Text);
        if (!IsFeedback)
        {
            sb.Append("\nWhat we noticed:\n");
            if (Issues.Count == 0) sb.Append("- Nothing unusual found.\n");
            foreach (var i in Issues) sb.Append("- ").Append(i.Title).Append(" — ").Append(i.AnswerText).Append('\n');
        }
        var note = Strip(Scrubber.Clean(Note));
        sb.Append("\nWhat happened:\n").Append(note.Length > 0 ? note : "(no note)").Append('\n');
        foreach (var f in Files.Where(f => f.Included))
        {
            sb.Append("\n=== ").Append(f.Name).Append(" (").Append(f.RemovedLine).Append(") ===\n");
            if (f.Text.Length > 0) sb.Append(f.Text).Append(f.Text.EndsWith('\n') ? "" : "\n");
        }
        return sb.ToString();
    }

    // ---------------- addresses ----------------
    string[] AboutLines => Files.First(f => f.Name == "about.txt").Text.Split('\n');

    /// <summary>The GitHub issue of Open GitHub Issue…: for a problem the step 1 address (the first six lines of about.txt, titled by the setup stage); for feedback the feedback address.</summary>
    public string IssueUrl() => IsFeedback ? FeedbackIssueUrl() : ProblemIssueUrl();
    public string ProblemIssueUrl() => ProblemReport.IssueUrl(AboutLines.Take(6).ToArray(), AboutLines[5]["Setup stage: ".Length..]);
    public string FeedbackIssueUrl() => FeedbackUrl(AboutLines);

    /// <summary>The feedback address from the first two lines of about.txt, for the chooser that opens before any form.</summary>
    public static string FeedbackUrl(ReportInputs i) => FeedbackUrl(AboutText(i).Split('\n'));

    public static string FeedbackUrl(string[] about) =>
        ProblemReport.IssueBase + "?labels=feedback&title=" + ProblemReport.Encode("Feedback: ") + "&body=" + ProblemReport.Encode("**Your feedback**\n\n\n**Details**\n" + about[0] + "\n" + about[1] + "\n");

    // ---------------- checks before sending ----------------
    static readonly Regex LinkWord = new(@"\b(?:(?:https?|ftp)://|www\.)[^\s]+", RegexOptions.CultureInvariant | RegexOptions.IgnoreCase);
    static readonly Regex EmailShape = new(@"^[^@\s]+@[^@\s]+\.[^@\s]+$", RegexOptions.CultureInvariant);
    public static bool EmailLooksOk(string email) => EmailShape.IsMatch(email.Trim());

    /// <summary>The line to show instead of sending, or null.</summary>
    public string? Refusal()
    {
        if (LinkWord.Matches(Note).Count > 3) return "Please keep to 3 links or fewer in your note.";
        if (Email.Trim().Length > 0 && !EmailLooksOk(Email)) return "That email address doesn't look right.";
        return null;
    }

    public bool CanSend => !IsFeedback || Strip(Scrubber.Clean(Note)).Length > 0;

    // ---------------- the payload ----------------
    /// <summary>Characters outside the set become <paramref name="replace"/>, runs of spaces become one, trimmed, cut to the limit; empty becomes "unknown".</summary>
    public static string Fit(string s, string badChars, int limit, string replace = " ")
    {
        var t = Regex.Replace(s ?? "", badChars, replace, RegexOptions.CultureInvariant);
        t = Regex.Replace(t, " +", " ", RegexOptions.CultureInvariant).Trim(' ');
        t = ProblemReport.Cap(t, limit, false).Trim(' ');
        return t.Length == 0 ? "unknown" : t;
    }

    public static string StepName(string? id) => id switch
    {
        "profile" => "create profile", "site" => "install web app", "settings" => "save settings", "first-start" => "first start", "engine" => "download engine",
        null or "" or "none" => "none", _ => "unknown step",
    };

    public byte[] BuildJson(string challenge, string nonce)
    {
        var i = Inputs; var sb = new StringBuilder();
        void Str(string k, string v) => sb.Append(Escape(k)).Append(':').Append(Escape(v));
        sb.Append('{');
        Str("app", "calendar-desk"); sb.Append(','); Str("version", i.Version); sb.Append(','); Str("build", Fit(i.Build, "[^A-Za-z0-9 ._+-]", 40)); sb.Append(',');
        Str("os", i.Os); sb.Append(','); Str("os_version", Fit(i.OsVersion, "[\\x00-\\x1f\\x7f]", 80)); sb.Append(',');
        Str("arch", Fit(i.Arch, "[^A-Za-z0-9_.-]", 16, "")); sb.Append(',');
        sb.Append("\"translated\":").Append(i.Translated is { } t ? (t ? "true" : "false") : "null").Append(',');
        sb.Append("\"free_gb\":").Append(i.FreeGb is { } g ? Number(g) : "null").Append(',');
        Str("trigger", i.Trigger); sb.Append(',');
        if (!IsFeedback) { Str("stage", i.Stage); sb.Append(','); Str("step", i.Step); sb.Append(','); }
        sb.Append("\"issues\":[");
        bool first = true;
        foreach (var s in IsFeedback ? Enumerable.Empty<Issue>() : Issues)
        {
            if (!first) sb.Append(','); first = false;
            sb.Append('{'); Str("code", s.Code); sb.Append(','); Str("title", s.Title); sb.Append(',');
            if (!string.IsNullOrEmpty(s.Detail)) { Str("detail", ProblemReport.Cap(Scrubber.Scrub(s.Detail, i.Literals).Text, 2000, false)); sb.Append(','); }
            sb.Append("\"confirmed\":").Append(s.Confirmed is { } c ? (c ? "true" : "false") : "null").Append('}');
        }
        sb.Append("],\"user\":{"); Str("message", NoteText);
        var email = Strip(Email); if (email.Length > 254) email = email[..254]; if (email.Length > 0) { sb.Append(','); Str("email", email); }
        sb.Append("},\"files\":[");
        first = true;
        foreach (var f in Files.Where(f => f.Included).Take(MaxFiles))
        {
            if (!first) sb.Append(','); first = false;
            sb.Append('{'); Str("name", f.Name); sb.Append(','); Str("kind", f.Kind); sb.Append(','); Str("text", f.Text);
            var r = f.Removed;
            sb.Append($",\"removed\":{{\"emails\":{r.Emails},\"names\":{r.Names},\"paths\":{r.Paths},\"links\":{r.Links},\"tokens\":{r.Tokens},\"titles\":{r.Titles}}}}}");
        }
        sb.Append("],"); Str("scrubber_version", Scrubber.Version);
        sb.Append(",\"pow\":{"); Str("challenge", challenge); sb.Append(','); Str("nonce", nonce); sb.Append("}}");
        return Encoding.UTF8.GetBytes(sb.ToString());
    }

    static string Number(double g) => g.ToString("R", CultureInfo.InvariantCulture);
}

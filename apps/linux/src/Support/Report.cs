using System.Diagnostics;
using System.Runtime.InteropServices;
using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>The facts and text of a problem report (docs/spec-report-problem.md): the text is built from the facts and the last 60 filtered log lines.</summary>
public static class ReportInfo
{
    /// <summary>The Welcome stage or the last setup failure, as the report names it. "finished" once the set-up is done.</summary>
    public static string? WelcomeStage { get; set; }

    public static string Version => SettingsWindow.Version;
    public static string Build => Version.Replace(".", "");

    static string? OsRelease(string key)
    {
        try
        {
            foreach (var l in File.ReadLines("/etc/os-release"))
                if (l.StartsWith(key + "=")) return l[(key.Length + 1)..].Trim().Trim('"');
        }
        catch (IOException) { }
        return null;
    }

    public static string System() => (OsRelease("PRETTY_NAME") ?? "Linux") + ", Linux " + RuntimeInformation.OSDescription.Split(' ').Skip(1).FirstOrDefault();

    public static string Arch => RuntimeInformation.OSArchitecture.ToString().ToLowerInvariant();

    public static string Chip()
    {
        string name = "";
        try
        {
            foreach (var l in File.ReadLines("/proc/cpuinfo"))
                if (l.StartsWith("model name") || l.StartsWith("Model") || l.StartsWith("Hardware")) { name = l[(l.IndexOf(':') + 1)..].Trim(); break; }
        }
        catch (IOException) { }
        return (name.Length > 0 ? name : "unknown processor") + " (" + Arch + ")";
    }

    public static string Translated() => RuntimeInformation.ProcessArchitecture == Architecture.X64 && RuntimeInformation.OSArchitecture == Architecture.Arm64 ? "yes (x64 on Arm)" : "no";

    public static long FreeBytes()
    {
        foreach (var path in new[] { Env.Home, "/" })
            try { return new DriveInfo(path).AvailableFreeSpace; } catch (Exception e) when (e is IOException or ArgumentException or UnauthorizedAccessException) { }
        return 0;
    }

    public static ReportFacts Facts(bool setupDone) =>
        new(Version, Build, System(), Chip(), Translated(), FreeBytes(), setupDone ? "finished" : WelcomeStage ?? "Welcome not finished", ProblemReport.FormatTime(DateTimeOffset.Now));

    public static string Text(bool setupDone, IEnumerable<string>? known = null)
    {
        string log = "";
        try { if (File.Exists(Env.LogFile)) log = File.ReadAllText(Env.LogFile); } catch (IOException) { }
        return ProblemReport.Text(Facts(setupDone), ProblemReport.LastLines(log, Env.Home, Environment.UserName, known));
    }
}

/// <summary>One way to send a report. The two kinds are chosen in <see cref="ReportSenders"/>, the only place that knows them.</summary>
public interface IReportSender
{
    string Label { get; }
    /// <summary>What the window says after the button.</summary>
    string Done { get; }
    /// <summary>Sends (opens) the report; copy puts text on the clipboard. Returns the text to say when it differs from <see cref="Done"/>.</summary>
    string? Send(ReportFacts facts, string report, Action<string> copy);
}

public static class ReportSenders
{
    public static readonly IReportSender Primary = new EmailSender();
    public static readonly IReportSender Secondary = new GitHubIssueSender();

    public static string? UrlOut => Environment.GetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT") is { Length: > 0 } f ? f : null;
    public static string ReportFile => Path.Combine(Path.GetTempPath(), "Calendar Desk report.txt");

    /// <summary>NEXTCAL_REPORT_URL_OUT=&lt;file&gt;: the address that would open is written there instead (tests).</summary>
    public static void Open(string url)
    {
        if (UrlOut is { } f) { try { File.WriteAllText(f, url + "\n"); } catch (IOException) { } return; }
        Start("xdg-open", url);
    }

    static void Start(string exe, params string[] args)
    {
        var psi = new ProcessStartInfo(exe) { UseShellExecute = false };
        foreach (var a in args) psi.ArgumentList.Add(a);
        try { Process.Start(psi)?.Dispose(); } catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { Env.Log("report: could not start " + exe); }
    }

    sealed class GitHubIssueSender : IReportSender
    {
        public string Label => "Open GitHub Issue…";
        public string Done => "Paste the details into the issue";
        public string? Send(ReportFacts facts, string report, Action<string> copy) { copy(report); Open(ProblemReport.IssueUrl(facts)); return null; }
    }

    sealed class EmailSender : IReportSender
    {
        public string Label => "Email Report…";
        public string Done => "Attach the saved report to the email";
        public string? Send(ReportFacts facts, string report, Action<string> copy)
        {
            var file = ReportFile;
            try { File.WriteAllText(file, report + "\n"); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Env.Log("report: could not save the report file"); }
            copy(report);
            var mailto = ProblemReport.MailtoUrl(facts, SupportContact.Email, file);
            if (UrlOut != null) { Open(mailto); return null; }
            if (Env.Which("xdg-email") is { } x)
            {
                var (subject, body) = ProblemReport.MailParts(facts, file);
                Start(x, "--subject", subject, "--body", body, "--attach", file, SupportContact.Email);
                return null;
            }
            Open(mailto);
            return "The report is saved in " + file + ": attach it to the email";
        }
    }
}

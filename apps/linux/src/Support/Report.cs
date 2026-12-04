using System.Diagnostics;
using System.Runtime.InteropServices;
using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>The facts and text of a problem report (docs/spec-report-problem.md): the text is built from the facts and the last 60 filtered log lines.</summary>
public static class ReportInfo
{
    /// <summary>The Welcome stage or the last setup failure, as the report names it. "finished" once the set-up is done.</summary>
    public static string? WelcomeStage { get; set; }

    /// <summary>The person's full name from the passwd file (the GECOS field before its first comma), or "".</summary>
    public static string FullName()
    {
        try
        {
            foreach (var l in File.ReadLines("/etc/passwd"))
            {
                var f = l.Split(':');
                if (f.Length >= 5 && f[0] == Environment.UserName) return f[4].Split(',')[0].Trim();
            }
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        return "";
    }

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

    /// <summary>The setup step that failed (an id of <see cref="ProblemReport.Steps"/>), or null. Set by the Welcome window.</summary>
    public static string? Step { get; set; }

    public static ReportFacts Facts(bool setupDone) =>
        new(Version, Build, System(), Chip(), Translated(), FreeBytes(), setupDone ? "finished" : WelcomeStage ?? "Welcome not finished", ProblemReport.FormatTime(DateTimeOffset.Now));

    public static ReportMeta Meta(bool setupDone)
    {
        var rel = RuntimeInformation.OSDescription.Split(' ').Skip(1).FirstOrDefault() ?? "";
        return new ReportMeta("linux", (OsRelease("PRETTY_NAME") ?? "Linux") + ", Linux " + rel, Arch, Translated() != "no", setupDone ? null : Step);
    }

    public static IReadOnlyList<string> Lines(IEnumerable<string>? known = null)
    {
        string log = "";
        try { if (File.Exists(Env.LogFile)) log = File.ReadAllText(Env.LogFile); } catch (IOException) { }
        return ProblemReport.LastLines(log, Env.Home, Environment.UserName, (known ?? Enumerable.Empty<string>()).Append(FullName()).Where(t => !string.IsNullOrEmpty(t)).Distinct().ToList());
    }

    public static string Text(bool setupDone, IEnumerable<string>? known = null) => ProblemReport.Text(Facts(setupDone), Lines(known));

    public static ReportRequest Request(bool setupDone, IEnumerable<string>? known = null, string note = "", string email = "")
    {
        var facts = Facts(setupDone); var lines = Lines(known);
        return new ReportRequest(facts, Meta(setupDone), lines, ProblemReport.Text(facts, lines), note, email);
    }
}

/// <summary>One way to send a report. The kinds are chosen in <see cref="ReportSenders"/>, the only place that knows them, so another way can replace one later.</summary>
public interface IReportSender
{
    string Label { get; }
    /// <summary>Sends (opens) the report and says what happened, in words for the window. <paramref name="copy"/> puts text on the clipboard (call it before the first await).</summary>
    Task<string> Send(ReportRequest request, Action<string> copy);
}

public static class ReportSenders
{
    public static readonly IReportSender Primary = new ServiceSender();
    public static readonly IReportSender Secondary = new GitHubIssueSender();

    public static string? UrlOut => Environment.GetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT") is { Length: > 0 } f ? f : null;

    /// <summary>NEXTCAL_REPORT_URL_OUT=&lt;file&gt;: the address that would open is written there instead (tests).</summary>
    public static void Open(string url)
    {
        if (UrlOut is { } f) { try { File.WriteAllText(f, url + "\n"); } catch (IOException) { } return; }
        var psi = new ProcessStartInfo("xdg-open") { UseShellExecute = false };
        psi.ArgumentList.Add(url);
        try { Process.Start(psi)?.Dispose(); } catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { Env.Log("report: could not start xdg-open"); }
    }

    sealed class GitHubIssueSender : IReportSender
    {
        public string Label => "Open GitHub Issue…";
        public Task<string> Send(ReportRequest r, Action<string> copy) { copy(r.Report); Open(ProblemReport.IssueUrl(r.Facts)); return Task.FromResult("Paste the details into the issue"); }
    }

    /// <summary>Posts the shown report to the report service (NEXTCAL_REPORT_URL overrides the address).</summary>
    sealed class ServiceSender : IReportSender
    {
        public string Label => "Send Report";
        public async Task<string> Send(ReportRequest r, Action<string> copy) => (await ReportService.SendAsync(r, Environment.GetEnvironmentVariable("NEXTCAL_REPORT_URL"))).Text;
    }
}

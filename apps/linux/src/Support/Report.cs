using System.Diagnostics;
using System.Runtime.InteropServices;
using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>What Linux hands over when the report form opens (docs/spec-report-form.md section 2). Nothing here is sent before Send.</summary>
public static class ReportInfo
{
    /// <summary>The setup step that failed in this run (set by the Welcome window), or null.</summary>
    public static SetupFailureInfo? Failure { get; set; }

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

    public static string SystemName() => OsRelease("PRETTY_NAME") ?? "Linux";
    public static string Arch => RuntimeInformation.OSArchitecture == Architecture.Arm64 ? "arm64" : RuntimeInformation.OSArchitecture == Architecture.X64 ? "x64" : RuntimeInformation.OSArchitecture.ToString().ToLowerInvariant();

    public static string ProcessorName()
    {
        try
        {
            foreach (var l in File.ReadLines("/proc/cpuinfo"))
                if (l.StartsWith("model name") || l.StartsWith("Model") || l.StartsWith("Hardware")) { var n = l[(l.IndexOf(':') + 1)..].Trim(); if (n.Length > 0) return n; }
        }
        catch (IOException) { }
        return "unknown processor";
    }

    /// <summary>Free space of the home volume in GB (bytes / 10^9), one decimal; null when unknown.</summary>
    public static double? FreeGb()
    {
        foreach (var path in new[] { Env.Home, "/" })
            try { return Math.Round(new DriveInfo(path).AvailableFreeSpace / 1e9, 1, MidpointRounding.AwayFromZero); } catch (Exception e) when (e is IOException or ArgumentException or UnauthorizedAccessException) { }
        return null;
    }

    static string? Read(string file) { try { return File.Exists(file) ? File.ReadAllText(file) : null; } catch (IOException) { return null; } }

    public static ScrubLiterals Literals(IEnumerable<string>? titles) => new(titles?.Where(t => !string.IsNullOrEmpty(t)).Distinct().ToList(), FullName(), Environment.MachineName, Environment.UserName);

    static string WebTool()
    {
        var bin = CalendarSetup.FirefoxPwa; if (bin == null) return "not installed";
        try
        {
            var psi = new ProcessStartInfo(bin, "--version") { RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false };
            using var p = Process.Start(psi)!;
            var read = p.StandardOutput.ReadToEndAsync(); if (!p.WaitForExit(5000)) { try { p.Kill(); } catch { } return "unknown"; }
            var o = read.GetAwaiter().GetResult();
            var l = o.Split('\n', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault()?.Trim();
            return p.ExitCode == 0 && !string.IsNullOrEmpty(l) ? l : "installed";
        }
        catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException or IOException) { return "installed"; }
    }

    static string Engine()
    {
        if (!CalendarSetup.RuntimeInstalled) return "not installed";
        try
        {
            var ini = Directory.EnumerateFiles(CalendarSetup.RuntimeDir, "application.ini", SearchOption.AllDirectories).FirstOrDefault();
            var v = ini == null ? null : File.ReadLines(ini).FirstOrDefault(l => l.StartsWith("Version="))?[8..].Trim();
            return string.IsNullOrEmpty(v) ? "Firefox" : "Firefox " + v;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return "Firefox"; }
    }

    /// <summary>Reads the facts, the failed step and the logs once. It runs a tool: call it off the UI thread. <paramref name="titles"/> are the meeting titles the app holds.</summary>
    /// <summary>This run started after an unexpected quit: every form of the run lists it (spec section 5).</summary>
    public static bool CrashFoundAtStart;

    public static (ReportInputs Inputs, DetectInfo Detect) Collect(string trigger, IEnumerable<string>? titles, bool setUpDone, bool crashed = false)
    {
        var fail = Failure; var webTool = WebTool(); var engine = Engine();
        var inputs = new ReportInputs(trigger, Version, Build, "linux", SystemName(), Arch, null, FreeGb(), SystemName(), ProcessorName(),
            fail != null && trigger == "error" ? "setup" : setUpDone ? "running" : "welcome", fail != null ? ReportForm.StepName(ProblemReport.IsStep(fail.Step) ? fail.Step : "unknown") : "none",
            fail != null ? ProblemReport.Step(fail.Step).Line : setUpDone ? "finished" : "welcome", webTool, engine,
            Read(Env.SetupLogFile), Read(Env.LogFile), Literals(titles));
        return (inputs, new DetectInfo(trigger == "feedback" ? null : fail, crashed || CrashFoundAtStart, engine == "not installed" || webTool == "not installed"));
    }

    public static ReportForm Form(string trigger, IEnumerable<string>? titles, bool setUpDone, bool crashed = false)
    {
        var (i, d) = Collect(trigger, titles, setUpDone, crashed);
        return ReportForm.Build(i, d);
    }

    /// <summary>The address for Send Feedback…'s GitHub choice: needs only the app and system lines.</summary>
    public static string FeedbackUrl() => ReportForm.FeedbackUrl(new[] { $"App: Calendar Desk {Version} (build {Build})", "System: " + SystemName() });
}

public static class ReportSenders
{
    public static string? UrlOut => Environment.GetEnvironmentVariable("NEXTCAL_REPORT_URL_OUT") is { Length: > 0 } f ? f : null;

    /// <summary>NEXTCAL_REPORT_URL (a test server) or the real address.</summary>
    public static string? ServiceUrl => Environment.GetEnvironmentVariable("NEXTCAL_REPORT_URL") is { Length: > 0 } u ? u : null;

    /// <summary>NEXTCAL_REPORT_URL_OUT=&lt;file&gt;: the address that would open is written there instead (tests).</summary>
    public static void Open(string url)
    {
        if (UrlOut is { } f) { try { File.AppendAllText(f, url + "\n"); } catch (IOException) { } return; }
        var psi = new ProcessStartInfo("xdg-open") { UseShellExecute = false };
        psi.ArgumentList.Add(url);
        try { Process.Start(psi)?.Dispose(); } catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { Env.Log("report: could not start xdg-open"); }
    }
}

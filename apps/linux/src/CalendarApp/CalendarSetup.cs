using System.Diagnostics;
using System.Text;
using System.Text.Json;
using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>
/// The Calendar window: calendar.google.com run as its own app by firefoxpwa (a real Firefox engine, so Google sign-in works).
/// Same steps as the Mac app's CalendarSetup: own profile, web app from a data: manifest, profile prefs, one headless first start.
/// </summary>
public static class CalendarSetup
{
    public const string StartUrl = "https://calendar.google.com/calendar/u/0/r";
    public const string AppName = "Calendar Desk";

    public static string? FirefoxPwa => Environment.GetEnvironmentVariable("CALDESK_FIREFOXPWA") is { Length: > 0 } p ? (p == "none" ? null : p) : Env.Which("firefoxpwa");
    public static string PwaBase => Path.Combine(Environment.GetEnvironmentVariable("XDG_DATA_HOME") is { Length: > 0 } c ? c : Path.Combine(Env.Home, ".local/share"), "firefoxpwa");
    public static string RuntimeDir => Path.Combine(PwaBase, "runtime");
    public static bool RuntimeInstalled => Directory.Exists(RuntimeDir) && Directory.EnumerateFileSystemEntries(RuntimeDir).Any();

    public static readonly (string Key, string Value)[] Prefs =
    {
        ("firefoxpwa.enableTabsMode", "true"), ("firefoxpwa.linksTarget", "3"), ("firefoxpwa.launchType", "1"),
        ("browser.warnOnQuitShortcut", "false"), ("browser.warnOnQuit", "false"), ("browser.tabs.warnOnClose", "false"),
        ("browser.sessionstore.resume_from_crash", "false"), ("toolkit.startup.max_resumed_crashes", "-1"), ("browser.startup.page", "3"),
        ("datareporting.policy.dataSubmissionPolicyBypassNotification", "true"), ("browser.shell.checkDefaultBrowser", "false"),
        ("browser.aboutwelcome.enabled", "false"), ("trailhead.firstrun.didSeeAboutWelcome", "true"),
        // the window title is "Calendar Desk", not "<page title> — Mozilla Firefox" (firefoxpwa's pref; measured with the real window)
        ("firefoxpwa.dynamicWindowTitle", "false"),
    };

    public sealed record Site(string Id, string ProfileId, string Name);

    /// <summary>The web app whose address contains calendar.google.com (read from firefoxpwa's config.json).</summary>
    public static Site? FindSite()
    {
        try
        {
            using var doc = JsonDocument.Parse(File.ReadAllText(Path.Combine(PwaBase, "config.json")));
            if (!doc.RootElement.TryGetProperty("sites", out var sites)) return null;
            foreach (var s in sites.EnumerateObject())
            {
                var cfg = s.Value.TryGetProperty("config", out var c) ? c : default;
                var url = cfg.ValueKind == JsonValueKind.Object && cfg.TryGetProperty("document_url", out var u) ? u.GetString() : null;
                var start = cfg.ValueKind == JsonValueKind.Object && cfg.TryGetProperty("start_url", out var su) ? su.GetString() : null;
                var name = cfg.ValueKind == JsonValueKind.Object && cfg.TryGetProperty("name", out var n) ? n.GetString() ?? "" : "";
                // only the app Calendar Desk made (its name); a Calendar web app the person made themselves is never touched
                if ((url ?? start ?? "").Contains("calendar.google.com") && name == AppName)
                    return new Site(s.Name, s.Value.GetProperty("profile").GetString() ?? "", name);
            }
        }
        catch { }
        return null;
    }

    public static string ManifestDataUrl(string name)
    {
        var manifest = $"{{\"name\":\"{name}\",\"short_name\":\"{name}\",\"start_url\":\"{StartUrl}\",\"scope\":\"https://calendar.google.com/\",\"display\":\"standalone\"}}";
        return "data:application/manifest+json;base64," + Convert.ToBase64String(Encoding.UTF8.GetBytes(manifest));
    }

    /// <summary>NEXTCAL_FAKE_SETUP_FAIL=profile|site|settings|first-start|engine: that step fails at its start, before it runs anything.</summary>
    public static string? FakeFailStep => Environment.GetEnvironmentVariable("NEXTCAL_FAKE_SETUP_FAIL") is { Length: > 0 } f ? f : null;

    public static void FailIfFake(string step)
    {
        if (FakeFailStep == step)
            throw new SetupFailure(step, "firefoxpwa fake-" + step, 1, "Error: fake failure for jane.doe@example.com in " + Env.Home + "/.local/share/firefoxpwa");
    }

    /// <summary>The test hook as the first thing any setup entry point does: whichever step is named fails before anything runs.</summary>
    public static void FailIfFakeAny() { foreach (var s in ProblemReport.Steps) FailIfFake(s.Id); }

    /// <summary>Writes the failure to the log file in the spec's format, filtered of private data (docs/spec-report-problem.md).</summary>
    public static void LogFailure(SetupFailure f)
    {
        var l = ProblemReport.LogLine(f.Step, f.Command, f.Exit, f.Output);
        Env.Log(l); SetupLogger?.Failed(l);
    }

    /// <summary>The detailed setup log of the current setup run (docs/spec-report-form.md section 3), or null outside a run.</summary>
    public static SetupLog? SetupLogger { get; set; }
    public static bool SetupLogFinished { get; private set; }
    public static void StartSetupLog() { SetupLogFinished = false; SetupLogger = new SetupLog(Env.SetupLogFile); SetupLogger.Start(SettingsWindow.Version); }
    public static void FinishSetupLog() { SetupLogger?.Finished(); SetupLogFinished = true; }
    public static string ShortCommand(string c) => c.Length > 400 ? c[..400] + "…" : c;

    static string Run(string step, string exe, string[] args, Action<string>? log = null, IDictionary<string, string>? env = null)
    {
        var psi = new ProcessStartInfo(exe) { RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false };
        foreach (var a in args) psi.ArgumentList.Add(a);
        if (env != null) foreach (var kv in env) psi.Environment[kv.Key] = kv.Value;
        var command = Path.GetFileName(exe) + " " + string.Join(" ", args);
        Process p;
        SetupLogger?.Run(step, ShortCommand(command));
        try { p = Process.Start(psi)!; } catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { SetupLogger?.Done(step, null, e.Message); throw new SetupFailure(step, command, null, e.Message); }
        using var _ = p;
        var sb = new StringBuilder();
        void Line(string? l) { if (l == null) return; lock (sb) sb.AppendLine(l); log?.Invoke(l); }
        p.OutputDataReceived += (_, e) => Line(e.Data); p.ErrorDataReceived += (_, e) => Line(e.Data);
        p.BeginOutputReadLine(); p.BeginErrorReadLine(); p.WaitForExit();
        SetupLogger?.Done(step, p.ExitCode, sb.ToString());
        if (p.ExitCode != 0) throw new SetupFailure(step, command, p.ExitCode, sb.ToString());
        return sb.ToString();
    }

    /// <summary>The settings of the Calendar window's profile, written again when they differ (an older install gets new ones). They apply at the window's next start.</summary>
    public static void EnsurePrefs(Site site)
    {
        try
        {
            var file = Path.Combine(PwaBase, "profiles", site.ProfileId, "user.js");
            var have = File.Exists(file) ? File.ReadAllText(file) : "";
            foreach (var (k, v) in Prefs)
                if (!have.Contains($"user_pref(\"{k}\", {v});")) SetPref(k, v, file);
        }
        catch { }
    }

    public static void SetPref(string key, string value, string file)
    {
        var lines = File.Exists(file) ? File.ReadAllLines(file).Where(l => !l.Contains($"\"{key}\"")).ToList() : new List<string>();
        lines.Add($"user_pref(\"{key}\", {value});");
        File.WriteAllText(file, string.Join("\n", lines) + "\n");
    }

    /// <summary>Install the runtime (Firefox engine) that firefoxpwa uses. Safe to run again.</summary>
    public static void InstallRuntime(Action<string>? log = null)
    {
        FailIfFakeAny();
        var pwa = FirefoxPwa ?? throw new InvalidOperationException("firefoxpwa is not installed yet.");
        Run("engine", pwa, new[] { "runtime", "install" }, log);
    }

    /// <summary>Create the Calendar app once and apply its settings. Returns the site.</summary>
    public static Site Setup(Action<string>? log = null)
    {
        FailIfFakeAny();
        var pwa = FirefoxPwa ?? throw new InvalidOperationException("firefoxpwa is not installed yet.");
        var site = FindSite();
        if (site == null)
        {
            var o = Run("profile", pwa, new[] { "profile", "create", "--name", AppName }, log);
            var profile = o.Split("Profile created: ").Last().Split('\n')[0].Trim();
            if (profile.Length == 0 || !o.Contains("Profile created: ")) throw new SetupFailure("profile", "firefoxpwa profile create --name \"" + AppName + "\"", 0, o);
            var o2 = Run("site", pwa, new[] { "site", "install", ManifestDataUrl(AppName), "--document-url", StartUrl, "--name", AppName, "--profile", profile }, log);
            var id = o2.Split("Web app installed: ").Last().Split('\n')[0].Trim();
            if (id.Length == 0 || !o2.Contains("Web app installed: ")) throw new SetupFailure("site", "firefoxpwa site install", 0, o2);
            site = new Site(id, profile, AppName);
        }
        var dir = Path.Combine(PwaBase, "profiles", site.ProfileId);
        try
        {
            Directory.CreateDirectory(dir);
            foreach (var (k, v) in Prefs) SetPref(k, v, Path.Combine(dir, "user.js"));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new SetupFailure("settings", "write " + Path.Combine(dir, "user.js"), null, e.Message); }
        InstallWindowIcon(site);
        PrepareOnce(pwa, site, dir, log);
        return site;
    }

    /// <summary>The Calendar window's own icon (the taskbar and the window list show it): the date icon in place of the PNGs firefoxpwa made from Google's page. The running app keeps it current (DateIcon).</summary>
    public static void InstallWindowIcon(Site site) => DateIcon.Invalidate();   // the running app writes the picture (right colours, its own clock) on its next tick

    /// <summary>A profile is only complete after its first start: run it once with no window until the cookie database exists, then stop it (as the Mac app does).</summary>
    static void PrepareOnce(string pwa, Site site, string profileDir, Action<string>? log)
    {
        var cookies = Path.Combine(profileDir, "cookies.sqlite");
        if (File.Exists(cookies) || RunningPids(profileDir).Count > 0) return;
        log?.Invoke("Preparing the Calendar window (about 10 seconds, no window)…");
        var psi = new ProcessStartInfo(pwa) { UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true };
        foreach (var a in new[] { "site", "launch", site.Id }) psi.ArgumentList.Add(a);
        psi.Environment["MOZ_HEADLESS"] = "1";
        Process p;
        SetupLogger?.Run("first-start", "firefoxpwa site launch " + site.Id);
        try { p = Process.Start(psi)!; } catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { throw new SetupFailure("first-start", "firefoxpwa site launch " + site.Id, null, e.Message); }
        using var _ = p;
        for (int i = 0; i < 200 && !File.Exists(cookies); i++) { if (p.HasExited && p.ExitCode != 0) break; Thread.Sleep(100); }
        if (!File.Exists(cookies) && p.HasExited && p.ExitCode != 0) throw new SetupFailure("first-start", "firefoxpwa site launch " + site.Id, p.ExitCode, "the browser engine stopped before it finished starting");
        SetupLogger?.Done("first-start", p.HasExited ? p.ExitCode : null, File.Exists(cookies) ? "profile created" : "no profile data yet");
        Thread.Sleep(3000);
        StopProfile(profileDir);
        try { if (!p.HasExited) p.Kill(); } catch { }
        foreach (var f in new[] { "sessionstore.jsonlz4", "sessionstore-backups" })
        { var path = Path.Combine(profileDir, f); try { if (Directory.Exists(path)) Directory.Delete(path, true); else File.Delete(path); } catch { } }
    }

    /// <summary>Processes that run with this profile folder (read from /proc, no pattern matching on our own command line).</summary>
    static List<int> RunningPids(string profileDir)
    {
        var o = new List<int>();
        if (profileDir.Length < 20 || !profileDir.Contains("profiles")) return o;   // never match everything
        foreach (var d in Directory.EnumerateDirectories("/proc"))
        {
            if (!int.TryParse(Path.GetFileName(d), out var pid) || pid == Environment.ProcessId) continue;
            try { if (File.ReadAllText(Path.Combine(d, "cmdline")).Contains(profileDir)) o.Add(pid); } catch { }
        }
        return o;
    }
    public static void StopProfile(string profileDir)
    {
        var pids = RunningPids(profileDir);
        foreach (var pid in pids) try { Process.GetProcessById(pid).Kill(false); } catch { }
        for (int i = 0; i < 50 && RunningPids(profileDir).Count > 0; i++) Thread.Sleep(100);
        foreach (var pid in RunningPids(profileDir)) try { Process.GetProcessById(pid).Kill(true); } catch { }
    }

    /// <summary>Open the Calendar window (or a page in it: a new tab of the running window).</summary>
    public static void Open(string? url = null)
    {
        var pwa = FirefoxPwa; var site = FindSite();
        if (pwa == null || site == null) return;
        EnsurePrefs(site);
        var psi = new ProcessStartInfo(pwa) { UseShellExecute = false };   // no pipes: the browser keeps writing for hours and would block on a full pipe
        foreach (var a in new[] { "site", "launch", site.Id }) psi.ArgumentList.Add(a);
        if (url != null) { psi.ArgumentList.Add("--url"); psi.ArgumentList.Add(url); }
        try { Process.Start(psi)?.Dispose(); } catch { }
    }
}

/// <summary>A step of the Calendar window's setup that failed: which step (<see cref="ProblemReport.Steps"/>), the command, its exit status (null when no command ran) and its output.</summary>
public sealed class SetupFailure : Exception
{
    public string Step { get; }
    public string Command { get; }
    public int? Exit { get; }
    public string Output { get; }
    readonly string? _line;
    public SetupFailure(string step, string command, int? exit, string output, string? line = null) : base(line ?? ProblemReport.Step(step).Line)
    { Step = step; Command = command; Exit = exit; Output = output; _line = line; }
    /// <summary>The plain line of the step, or for an error that is not a step the error's own short message (private details removed).</summary>
    public string Line => _line ?? ProblemReport.Step(Step).Line;

    /// <summary>Any exception of the set-up as a failure: a step failure as it is, anything else keeps its own short message on the row.</summary>
    public static SetupFailure From(Exception e, string? home, string? user)
    {
        if (e is SetupFailure f) return f;
        var first = (e.Message ?? "").Split('\n')[0].Trim();
        var line = first.Length > 0 && first.Length < 90 ? ProblemReport.Filter(first) : "That did not finish. Try again.";
        return new SetupFailure("unknown", "", null, e.Message ?? "", line);
    }
    public string Stage => ProblemReport.StageText(Step, Command, Exit);
}

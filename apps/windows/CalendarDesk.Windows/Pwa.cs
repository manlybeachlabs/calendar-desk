using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;
using CalendarDesk.Core;

namespace CalendarDesk.Windows;

/// <summary>The Calendar window: calendar.google.com as its own Windows app, run by firefoxpwa (Mozilla's Firefox engine, so Google sign-in
/// and passkeys through Windows Hello just work). firefoxpwa is the official .msi of github.com/filips123/PWAsForFirefox, pinned and
/// checked by SHA-256; the Firefox engine is Mozilla's own download made by `firefoxpwa runtime install`.</summary>
public sealed class Pwa
{
    public const string PinnedVersion = "2.20.1";
    public const string PinnedMsiUrl = "https://github.com/filips123/PWAsForFirefox/releases/download/v2.20.1/firefoxpwa-2.20.1-x86_64.msi";
    /// <summary>SHA-256 of that .msi as GitHub publishes it for the release asset.</summary>
    public const string PinnedMsiSha256 = "08d7bf5809ab897eb4946400cc509cdde417d7781396d00bf21307e16863753b";
    public const string StartUrl = "https://calendar.google.com/calendar/u/0/r";
    /// <summary>The Calendar window's name: its title bar and taskbar button read exactly this (never "Mozilla Firefox").</summary>
    public const string AppName = "Calendar Desk";
    /// <summary>An earlier name of the Calendar window: a web app with this name is still ours.</summary>
    public const string LegacyAppName = "Calendar Desk Calendar";
    public event Action? SetUpFinished;

    readonly CoreContext _ctx;
    public Pwa(CoreContext ctx) { _ctx = ctx; }

    /// <summary>NEXTCAL_FIREFOXPWA overrides the search (tests): a path, or "none" for "not installed".</summary>
    public string? BinaryPath()
    {
        if (Env.Get("NEXTCAL_FIREFOXPWA") is { } p) return p == "none" ? null : p;
        var pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        var pf86 = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86);
        var local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        foreach (var c in new[] { Path.Combine(pf, "firefoxpwa", "firefoxpwa.exe"), Path.Combine(pf86, "firefoxpwa", "firefoxpwa.exe"), Path.Combine(local, "Programs", "firefoxpwa", "firefoxpwa.exe") })
            if (File.Exists(c)) return c;
        foreach (var dir in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries))
        {
            try { var c = Path.Combine(dir.Trim('"'), "firefoxpwa.exe"); if (File.Exists(c)) return c; } catch (ArgumentException) { }
        }
        return null;
    }

    /// <summary>firefoxpwa's data folder (config.json, profiles, runtime). NEXTCAL_PWA_DIR overrides (tests).</summary>
    public string BaseDir()
    {
        if (Env.Get("NEXTCAL_PWA_DIR") is { } p) return p;
        var roaming = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        foreach (var c in new[] { Path.Combine(roaming, "firefoxpwa"), Path.Combine(roaming, "filips", "FirefoxPWA", "data"), Path.Combine(roaming, "filips", "FirefoxPWA") })
            if (File.Exists(Path.Combine(c, "config.json")) || Directory.Exists(Path.Combine(c, "profiles")) || Directory.Exists(Path.Combine(c, "runtime"))) return c;
        return Path.Combine(roaming, "firefoxpwa");
    }

    public bool RuntimeInstalled() => Directory.Exists(Path.Combine(BaseDir(), "runtime")) && Directory.EnumerateFiles(Path.Combine(BaseDir(), "runtime"), "firefox.exe", SearchOption.AllDirectories).Any();

    /// <summary>The Calendar window's web app in firefoxpwa's config: site id, profile folder, name.</summary>
    string OwnSiteFile => Path.Combine(_ctx.ConfigDir, "calendar-site-id");

    /// <summary>The web app this program made (its id is kept in the settings folder). Setup and uninstall touch only this one, never a web app the person made.</summary>
    public (string Id, string Profile, string Name)? OwnSite()
    {
        if (File.Exists(OwnSiteFile) && FindSite(File.ReadAllText(OwnSiteFile).Trim(), null) is { } known) return known;
        // an older install (before the id was kept): the one web app that carries our name, only when Welcome installed firefoxpwa
        if (Env.Get("NEXTCAL_PWA_DIR") == null && !InstalledByUs) return null;
        if ((FindSite(null, AppName) ?? FindSite(null, LegacyAppName)) is { } adopt)
        {
            try { Directory.CreateDirectory(_ctx.ConfigDir); File.WriteAllText(OwnSiteFile, adopt.Id + "\n"); } catch (IOException) { }
            return adopt;
        }
        return null;
    }

    /// <summary>The Calendar window of this program. Never a web app the person made themselves, even when it shows Google Calendar too.</summary>
    public (string Id, string Profile, string Name)? Site() => OwnSite();

    (string Id, string Profile, string Name)? FindSite(string? onlyId, string? onlyName)
    {
        try
        {
            var cfg = Path.Combine(BaseDir(), "config.json");
            if (!File.Exists(cfg) || JsonNode.Parse(File.ReadAllText(cfg)) is not JsonObject j || j["sites"] is not JsonObject sites) return null;
            foreach (var (id, v) in sites)
            {
                if (onlyId != null && id != onlyId) continue;
                if (v is not JsonObject s || s["profile"] is not JsonValue pv || !pv.TryGetValue<string>(out var prof)) continue;
                var name = (s["config"] as JsonObject)?["name"]?.ToString() ?? "";
                if (onlyName != null && name != onlyName) continue;
                var doc = (s["config"] as JsonObject)?["document_url"]?.ToString() ?? "";
                var start = (s["manifest"] as JsonObject)?["start_url"]?.ToString() ?? "";
                if ((doc + " " + start).Contains("calendar.google.com")) return (id, Path.Combine(BaseDir(), "profiles", prof), name.Length > 0 ? name : "Calendar");
            }
        }
        catch (Exception e) when (e is IOException or System.Text.Json.JsonException or InvalidOperationException) { }
        return null;
    }

    public string? ProfileDir()
    {
        if (Env.Get("NEXTCAL_PROFILE_DIR") is { } p) return p;
        return Site() is { } s && File.Exists(Path.Combine(s.Profile, "cookies.sqlite")) ? s.Profile : null;
    }

    // ---- opening pages ----

    static readonly object GateLock = new();
    static readonly Dictionary<string, DateTime> Recent = new();

    /// <summary>The same page twice within 2 seconds opens once.</summary>
    static bool GateAllows(string key)
    {
        lock (GateLock)
        {
            var now = DateTime.UtcNow;
            foreach (var k in Recent.Where(x => now - x.Value > TimeSpan.FromSeconds(2)).Select(x => x.Key).ToList()) Recent.Remove(k);
            return Recent.TryAdd(key, now);
        }
    }

    static void AppendLog(string path, string line) { try { File.AppendAllText(path, line + "\n"); } catch (IOException) { } }

    /// <summary>The arguments of firefoxpwa that talk to the running window (a new tab) or start the app.</summary>
    public static string[] LaunchArguments(string siteId, Url? url) =>
        new[] { "site", "launch", siteId }.Concat(url != null ? new[] { "--url", url.AbsoluteString } : Array.Empty<string>()).ToArray();

    /// <summary>url null: bring the Calendar window to the front (or start it). url set: open that page inside the running window (a new tab).
    /// Without the Calendar window set up, the page opens in the default browser.</summary>
    public void OpenInCalendarApp(Url? url)
    {
        if (Env.OpenLog is { } log) { AppendLog(log, "calendar-app " + (url?.AbsoluteString ?? "(bring to front)")); return; }
        var bin = BinaryPath(); var site = Site();
        if (bin == null || site == null || !RuntimeInstalled())
        {
            if (url != null && !GateAllows(url.AbsoluteString)) return;
            OpenExternalRaw(url?.AbsoluteString ?? "https://calendar.google.com");
            return;
        }
        if (!GateAllows(url?.AbsoluteString ?? "(front)")) return;
        Task.Run(() =>
        {
            try { Run(bin, LaunchArguments(site.Value.Id, url), hidden: true); }
            catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { Env.Log("open: could not start the Calendar window"); }
        });
    }

    public static void OpenExternalRaw(string url)
    {
        try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); }
        catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { Env.Log("open: no default browser"); }
    }

    /// <summary>Every page that opens in the default browser goes through here (NEXTCAL_OPEN_LOG records instead).</summary>
    public static void OpenExternal(Url url)
    {
        if (Env.OpenLog is { } log) { AppendLog(log, url.AbsoluteString); return; }
        if (!GateAllows(url.AbsoluteString)) return;
        OpenExternalRaw(url.AbsoluteString);
    }

    /// <summary>A link from an event: Google pages in the Calendar window, other sites in the default browser, unsafe ones nowhere.</summary>
    public void OpenLink(Url url)
    {
        switch (Links.Route(url))
        {
            case LinkRoute.CalendarApp: OpenInCalendarApp(url); break;
            case LinkRoute.Browser: OpenExternal(url); break;
            default: if (Env.OpenLog is { } log) AppendLog(log, "refused " + (url.AbsoluteString.Length > 80 ? url.AbsoluteString[..80] : url.AbsoluteString)); break;
        }
    }

    // ---- running firefoxpwa ----

    /// <summary>The detailed setup log of the current setup run (docs/spec-report-form.md section 3), or null outside a run.</summary>
    public static SetupLog? Setup { get; set; }
    public static void StartSetupLog() { Setup = new SetupLog(ReportInfo.SetupLogFile); Setup.Start(ReportInfo.Version); }

    public static (int Status, string Output) Run(string exe, string[] args, bool hidden = true, IDictionary<string, string>? env = null, Action<string>? line = null, int timeoutMs = 600_000, string? step = null)
    {
        var log = step != null ? Setup : null;
        if (log != null) { var cmd = Path.GetFileName(exe) + " " + string.Join(" ", args); log.Run(step!, cmd.Length > 400 ? cmd[..400] + "…" : cmd); }
        var r = RunCore(exe, args, hidden, env, line, timeoutMs);
        log?.Done(step!, r.Status, r.Output);
        return r;
    }

    static (int Status, string Output) RunCore(string exe, string[] args, bool hidden, IDictionary<string, string>? env, Action<string>? line, int timeoutMs)
    {
        var psi = new ProcessStartInfo(exe) { UseShellExecute = false, CreateNoWindow = hidden, RedirectStandardOutput = true, RedirectStandardError = true, StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8 };
        foreach (var a in args) psi.ArgumentList.Add(a);
        if (env != null) foreach (var (k, v) in env) psi.Environment[k] = v;
        using var p = new Process { StartInfo = psi };
        var sb = new StringBuilder();
        void On(string? s) { if (s == null) return; lock (sb) sb.AppendLine(s); line?.Invoke(s); }
        p.OutputDataReceived += (_, e) => On(e.Data); p.ErrorDataReceived += (_, e) => On(e.Data);
        p.Start(); p.BeginOutputReadLine(); p.BeginErrorReadLine();
        if (!p.WaitForExit(timeoutMs)) { try { p.Kill(true); } catch (InvalidOperationException) { } return (-1, sb.ToString()); }
        p.WaitForExit();
        return (p.ExitCode, sb.ToString());
    }

    // ---- setting the Calendar window up ----

    /// <summary>NEXTCAL_FAKE_SETUP_FAIL=profile|site|settings|first-start|engine: that step fails at its start, before it runs anything.</summary>
    public static string? FakeFailStep => Env.Get("NEXTCAL_FAKE_SETUP_FAIL");

    public static void FailIfFake(string step)
    {
        if (FakeFailStep == step)
            throw new SetupFailure(step, "firefoxpwa fake-" + step, 1, "Error: fake failure for jane.doe@example.com in " + Environment.GetFolderPath(Environment.SpecialFolder.UserProfile) + "\\AppData\\Roaming\\firefoxpwa");
    }

    /// <summary>The test hook as the first thing any setup entry point does: whichever step is named fails before anything runs.</summary>
    public static void FailIfFakeAny() { foreach (var s in ProblemReport.Steps) FailIfFake(s.Id); }

    /// <summary>Writes the failure to the log in the spec's format, filtered of private data (docs/spec-report-problem.md).</summary>
    public static void LogFailure(SetupFailure f)
    {
        var l = ProblemReport.LogLine(f.Step, f.Command, f.Exit, f.Output);
        Env.Log(l); Setup?.Failed(l);
    }

    public static readonly (string Key, string Value, string Why)[] Prefs =
    {
        ("firefoxpwa.enableTabsMode", "true", "tab bar"),
        ("firefoxpwa.dynamicWindowTitle", "false", "the window title is always the app name, never the page title followed by the browser name"),
        ("firefoxpwa.linksTarget", "3", "links open in a new tab"),
        ("firefoxpwa.launchType", "1", "pages opened from the tray use a new tab of the running window"),
        ("browser.warnOnQuitShortcut", "false", "Ctrl+Q quits without asking \"Quit Firefox?\""),
        ("browser.warnOnQuit", "false", "closing the window never asks a question that names Firefox"),
        ("browser.tabs.warnOnClose", "false", "closing a window with several tabs does not ask"),
        ("browser.sessionstore.resume_from_crash", "false", "after a crash the app opens normally, with no Restore Session page"),
        ("toolkit.startup.max_resumed_crashes", "-1", "after several crashes Firefox never offers Troubleshoot Mode"),
        ("browser.startup.page", "3", "the tabs of a normal quit come back at the next start"),
        ("datareporting.policy.dataSubmissionPolicyBypassNotification", "true", "no \"Firefox automatically sends some data to Mozilla\" bar"),
        ("browser.shell.checkDefaultBrowser", "false", "never asks to be the default browser"),
        ("browser.aboutwelcome.enabled", "false", "no Firefox welcome page"),
        ("trailhead.firstrun.didSeeAboutWelcome", "true", "no Firefox welcome page"),
        ("signon.rememberSignons", "false", "Google passkeys and Windows Hello are used instead of saved passwords"),
    };

    /// <summary>The Calendar Desk logo as the window's own icon (taskbar, title bar): a data: address for firefoxpwa's --icon-url.</summary>
    static string[] IconArgs()
    {
        try
        {
            var res = System.Windows.Application.GetResourceStream(new Uri("pack://application:,,,/Assets/calendar-desk-light-logo-256.png"));
            if (res == null) return Array.Empty<string>();
            using var ms = new MemoryStream(); res.Stream.CopyTo(ms);
            return new[] { "--icon-url", "data:image/png;base64," + Convert.ToBase64String(ms.ToArray()) };
        }
        catch (Exception e) when (e is IOException or InvalidOperationException) { return Array.Empty<string>(); }
    }

    public static string ManifestDataUrl(string name)
    {
        var m = $"{{\"name\":\"{name}\",\"short_name\":\"{name}\",\"start_url\":\"{StartUrl}\",\"scope\":\"https://calendar.google.com/\",\"display\":\"standalone\"}}";
        return "data:application/manifest+json;base64," + Convert.ToBase64String(Encoding.UTF8.GetBytes(m));
    }

    public static void SetPref(string key, string value, string userJs)
    {
        var old = File.Exists(userJs) ? File.ReadAllLines(userJs) : Array.Empty<string>();
        var lines = old.Where(l => l.Length > 0 && !l.Contains($"\"{key}\"")).ToList();
        lines.Add($"user_pref(\"{key}\", {value});");
        File.WriteAllText(userJs, string.Join("\n", lines) + "\n");
    }

    /// <summary>Creates the Calendar window (once) and applies its settings. Blocking: call it off the UI thread.</summary>
    public void SetUp(Action<string> log)
    {
        FailIfFakeAny();
        var bin = BinaryPath() ?? throw new InvalidOperationException("firefoxpwa is not installed yet.");
        log("Step 1: creating the Calendar window (once)");
        string siteId, profileId;
        if (OwnSite() is { } existing) { siteId = existing.Id; profileId = Path.GetFileName(existing.Profile); log("  it already exists; only its settings are re-applied"); }
        else
        {
            var (st, o) = Run(bin, new[] { "profile", "create", "--name", AppName }, line: s => log("  " + s), step: "profile");
            profileId = o.Split("Profile created: ").Last().Split('\n', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault()?.Trim() ?? "";
            if (st != 0 || !o.Contains("Profile created: ") || profileId.Length == 0) throw new SetupFailure("profile", "firefoxpwa profile create --name \"" + AppName + "\"", st, o);
            var (st2, o2) = Run(bin, new[] { "site", "install", ManifestDataUrl(AppName), "--document-url", StartUrl, "--name", AppName, "--profile", profileId }.Concat(IconArgs()).ToArray(), line: s => log("  " + s), step: "site");
            siteId = o2.Split("Web app installed: ").Last().Split('\n', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault()?.Trim() ?? "";
            if (st2 != 0 || !o2.Contains("Web app installed: ") || siteId.Length == 0) throw new SetupFailure("site", "firefoxpwa site install --document-url " + StartUrl + " --name \"" + AppName + "\" --profile " + profileId, st2, o2);
            try { Directory.CreateDirectory(_ctx.ConfigDir); File.WriteAllText(OwnSiteFile, siteId + "\n"); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new SetupFailure("settings", "write " + OwnSiteFile, null, e.Message); }
        }
        log("Step 2: applying the settings (tabs on, links in new tabs)");
        var profileDir = Path.Combine(BaseDir(), "profiles", profileId);
        try
        {
            Directory.CreateDirectory(profileDir);
            foreach (var p in Prefs) SetPref(p.Key, p.Value, Path.Combine(profileDir, "user.js"));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new SetupFailure("settings", "write " + Path.Combine(profileDir, "user.js"), null, e.Message); }
        log("Step 3: preparing the window once, with no window of its own (a profile is complete after its first start)");
        if (!File.Exists(Path.Combine(profileDir, "cookies.sqlite")))
        {
            var psi = new ProcessStartInfo(bin) { UseShellExecute = false, CreateNoWindow = true };
            foreach (var a in new[] { "site", "launch", siteId }) psi.ArgumentList.Add(a);
            psi.Environment["MOZ_HEADLESS"] = "1";
            Process proc;
            Setup?.Run("first-start", "firefoxpwa site launch " + siteId);
            try { proc = Process.Start(psi)!; }
            catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { throw new SetupFailure("first-start", "firefoxpwa site launch " + siteId, null, e.Message); }
            using var _ = proc;
            for (int i = 0; i < 300 && !File.Exists(Path.Combine(profileDir, "cookies.sqlite")); i++) { if (proc.HasExited && proc.ExitCode != 0) break; Thread.Sleep(100); }
            if (!File.Exists(Path.Combine(profileDir, "cookies.sqlite")) && proc.HasExited && proc.ExitCode != 0) throw new SetupFailure("first-start", "firefoxpwa site launch " + siteId, proc.ExitCode, "the browser engine stopped before it finished starting");
            Setup?.Done("first-start", proc.HasExited ? proc.ExitCode : null, File.Exists(Path.Combine(profileDir, "cookies.sqlite")) ? "profile created" : "no profile data yet");
            Thread.Sleep(3000);
            StopSite(siteId, proc);
            foreach (var n in new[] { "sessionstore.jsonlz4", "sessionstore-backups" })
            {
                try { var f = Path.Combine(profileDir, n); if (Directory.Exists(f)) Directory.Delete(f, true); else File.Delete(f); } catch (IOException) { }
            }
        }
        log("Done.");
        SetUpFinished?.Invoke();
    }

    /// <summary>Ends the headless first start: only Firefox processes of this site (their command line carries FFPWA-&lt;site id&gt;).</summary>
    static void StopSite(string siteId, Process launcher)
    {
        try { if (!launcher.HasExited) launcher.CloseMainWindow(); } catch (InvalidOperationException) { }
        foreach (var p in Process.GetProcessesByName("firefox"))
        {
            try { if (CommandLineOf(p).Contains("FFPWA-" + siteId)) { p.Kill(true); p.WaitForExit(5000); } } catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { }
        }
        try { if (!launcher.HasExited) launcher.Kill(true); } catch (InvalidOperationException) { }
    }

    string MarkerFile => Path.Combine(_ctx.ConfigDir, "installed-firefoxpwa");

    /// <summary>Remembers that Calendar Desk's Welcome step installed firefoxpwa, so only then does a full uninstall remove it again.</summary>
    public void MarkInstalledByUs() { Directory.CreateDirectory(_ctx.ConfigDir); File.WriteAllText(MarkerFile, "installed by the Calendar Desk Welcome step\n"); }
    public bool InstalledByUs => File.Exists(MarkerFile);

    string EngineMarkerFile => Path.Combine(_ctx.ConfigDir, "installed-firefox-engine");
    /// <summary>Remembers that Welcome downloaded the Firefox engine, so a full uninstall removes it again (also when firefoxpwa was there before).</summary>
    public void MarkEngineInstalledByUs() { Directory.CreateDirectory(_ctx.ConfigDir); File.WriteAllText(EngineMarkerFile, "downloaded by the Calendar Desk Welcome step\n"); }
    public bool EngineInstalledByUs => File.Exists(EngineMarkerFile);

    /// <summary>True when firefoxpwa's config still lists a web app that is not ours.</summary>
    public bool OtherSitesLeft()
    {
        try
        {
            var cfg = Path.Combine(BaseDir(), "config.json");
            if (!File.Exists(cfg) || JsonNode.Parse(File.ReadAllText(cfg)) is not JsonObject j || j["sites"] is not JsonObject sites) return false;
            var own = OwnSite()?.Id;
            return sites.Any(x => x.Key != own);
        }
        catch (Exception e) when (e is IOException or System.Text.Json.JsonException or InvalidOperationException) { return true; }
    }

    /// <summary>The clean uninstall: ends the Calendar window and removes its web app; when Welcome had installed firefoxpwa, removes it and its
    /// data too (the Firefox engine and the Google sign-in of the Calendar window live there); then the settings folder. Best effort, never hangs.</summary>
    public static void UninstallCleanup(Pwa pwa, CoreContext ctx)
    {
        foreach (var p in Process.GetProcessesByName("CalendarDesk"))
            if (p.Id != Environment.ProcessId) { try { p.Kill(); } catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { } }
        bool ours = pwa.InstalledByUs, engine = pwa.EngineInstalledByUs;
        try { pwa.QuitWindow(); } catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { }
        var own = pwa.OwnSite();
        if (pwa.BinaryPath() is { } bin && own is { } site) Run(bin, new[] { "site", "uninstall", "--quiet", site.Id }, timeoutMs: 60_000);
        if (own is { } o2)
        {
            if (pwa.BinaryPath() is { } bin2) Run(bin2, new[] { "profile", "remove", Path.GetFileName(o2.Profile) }, timeoutMs: 60_000);
            try { if (Directory.Exists(o2.Profile)) Directory.Delete(o2.Profile, true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
        // firefoxpwa goes only when Welcome installed it, its data (the Firefox engine, profiles) when Welcome installed either one; both only when
        // no other web app of the person's is left in it
        if ((ours || engine) && !pwa.OtherSitesLeft())
        {
            if (ours) foreach (var hive in new[] { Microsoft.Win32.Registry.CurrentUser, Microsoft.Win32.Registry.LocalMachine })
            {
                using var k = hive.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall");
                foreach (var name in k?.GetSubKeyNames() ?? Array.Empty<string>())
                {
                    using var sub = k!.OpenSubKey(name);
                    if (sub?.GetValue("DisplayName") as string == "PWAsForFirefox" && name.StartsWith('{'))
                    {
                        // Windows Installer runs one package at a time, and this is running inside the uninstall of Calendar Desk: a helper waits for it to
                        // finish (about 10 seconds), then removes firefoxpwa
                        var helper = new ProcessStartInfo("cmd.exe") { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = Path.GetTempPath() };
                        helper.ArgumentList.Add("/c"); helper.ArgumentList.Add($"ping -n 12 127.0.0.1 >nul & msiexec.exe /x {name} /qn /norestart");
                        try { Process.Start(helper); } catch (System.ComponentModel.Win32Exception) { }
                    }
                }
            }
            // only when Welcome installed firefoxpwa itself is its whole data folder ours; if it was there before, only the engine we downloaded goes
            try { Directory.Delete(ours ? pwa.BaseDir() : Path.Combine(pwa.BaseDir(), "runtime"), true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
        try { Directory.Delete(ctx.ConfigDir, true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }

    /// <summary>Asks the Calendar window to quit (only the processes of its own site), then ends what is left after 3 seconds.</summary>
    public void QuitWindow()
    {
        if (Site() is not { } site) return;
        var mine = new List<Process>();
        foreach (var p in Process.GetProcessesByName("firefox"))
        {
            try { if (CommandLineOf(p).Contains("FFPWA-" + site.Id)) mine.Add(p); } catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { }
        }
        foreach (var p in mine) { try { p.CloseMainWindow(); } catch (InvalidOperationException) { } }
        var deadline = DateTime.UtcNow.AddSeconds(3);   // one shared wait, not three seconds for each process
        foreach (var p in mine) { try { if (!p.WaitForExit(Math.Max(0, (int)(deadline - DateTime.UtcNow).TotalMilliseconds))) p.Kill(true); } catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { } }
    }

    /// <summary>True when the Calendar window's Firefox is running.</summary>
    public bool IsRunning()
    {
        if (Site() is not { } site) return false;
        foreach (var p in Process.GetProcessesByName("firefox"))
        {
            try { if (CommandLineOf(p).Contains("FFPWA-" + site.Id)) return true; } catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { }
        }
        return false;
    }

    internal static string CommandLineOf(Process p)
    {
        // read through the Windows management interface: the plain Process class does not expose the command line
        using var searcher = new System.Management.ManagementObjectSearcher($"SELECT CommandLine FROM Win32_Process WHERE ProcessId = {p.Id}");
        foreach (var o in searcher.Get()) return o["CommandLine"]?.ToString() ?? "";
        return "";
    }
}

/// <summary>What the Welcome window needs: firefoxpwa and the Firefox engine. Installs what is missing.</summary>
public sealed class Requirements
{
    public enum Item { FirefoxPwa, Firefox }
    readonly Pwa _pwa;
    public Requirements(Pwa pwa) { _pwa = pwa; }

    /// <summary>NEXTCAL_FAKE_DEPS=ready | missing:firefoxpwa,runtime (tests).</summary>
    public List<Item> Missing()
    {
        if (Env.Get("NEXTCAL_FAKE_DEPS") is { } f)
            return f == "ready" ? new() : f.Replace("missing:", "").Split(',', StringSplitOptions.RemoveEmptyEntries).Select(x => x.Trim() == "firefoxpwa" ? Item.FirefoxPwa : Item.Firefox).Distinct().ToList();
        var m = new List<Item>();
        if (_pwa.BinaryPath() == null) m.Add(Item.FirefoxPwa);
        if (m.Count > 0 || !_pwa.RuntimeInstalled()) m.Add(Item.Firefox);
        return m;
    }

    public static string Name(Item i) => i == Item.FirefoxPwa ? "Firefox PWA" : "Firefox";
    public static string Caption(Item i) => i == Item.FirefoxPwa ? "Runs Google Calendar in its own window." : "From Mozilla. Lets you sign in to Google with Windows Hello or your phone.";

    /// <summary>Downloads the pinned firefoxpwa .msi, checks its SHA-256, installs it for this user when the package allows and with
    /// Windows' own administrator prompt when it does not. Blocking.</summary>
    public void InstallFirefoxPwa(Action<string> log, Action<double>? progress = null)
    {
        Pwa.FailIfFakeAny();
        var dir = Path.Combine(Path.GetTempPath(), "calendar-desk-setup-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(dir);
        try
        {
            var msi = Path.Combine(dir, "firefoxpwa.msi");
            log("Downloading firefoxpwa " + Pwa.PinnedVersion + "…");
            using (var http = new HttpClient { Timeout = TimeSpan.FromMinutes(10) })
            using (var resp = http.GetAsync(Pwa.PinnedMsiUrl, HttpCompletionOption.ResponseHeadersRead).GetAwaiter().GetResult())
            {
                resp.EnsureSuccessStatusCode();
                long total = resp.Content.Headers.ContentLength ?? 0, done = 0;
                using var src = resp.Content.ReadAsStreamAsync().GetAwaiter().GetResult();
                using var dst = File.Create(msi);
                var buf = new byte[81920]; int n;
                while ((n = src.Read(buf, 0, buf.Length)) > 0) { dst.Write(buf, 0, n); done += n; if (total > 0) progress?.Invoke(done / (double)total); }
            }
            using var lockFile = new FileStream(msi, FileMode.Open, FileAccess.Read, FileShare.Read);   // held (nobody can write to it) until the install is done
            var hash = Convert.ToHexString(SHA256.HashData(lockFile)).ToLowerInvariant();
            if (hash != Pwa.PinnedMsiSha256) throw new InvalidOperationException("The firefoxpwa download did not match its checksum, so it was not installed.");
            log("Checked: the download matches its published checksum.");
            log("Installing firefoxpwa…");
            var (st, _) = Pwa.Run("msiexec.exe", new[] { "/i", msi, "/qn", "/norestart", "ALLUSERS=2", "MSIINSTALLPERUSER=1" }, step: "tool");
            if (st != 0 && st != 3010)
            {
                log("Windows needs your permission to install it for everyone on this PC.");
                var psi = new ProcessStartInfo("msiexec.exe") { UseShellExecute = true, Verb = "runas", Arguments = $"/i \"{msi}\" /qn /norestart" };
                using var p = Process.Start(psi) ?? throw new InvalidOperationException("The installer could not start.");
                if (!p.WaitForExit(180_000)) throw new InvalidOperationException("Windows was waiting for permission to install it. Press Install to try again.");
                if (p.ExitCode != 0 && p.ExitCode != 3010) throw new InvalidOperationException("firefoxpwa did not install.");
            }
            _pwa.MarkInstalledByUs();
        }
        finally { try { Directory.Delete(dir, true); } catch (IOException) { } }
    }

    /// <summary>`firefoxpwa runtime install`: Mozilla's Firefox, downloaded from Mozilla by firefoxpwa itself, then its signature is checked.</summary>
    public void InstallFirefox(Action<string> log)
    {
        Pwa.FailIfFakeAny();
        var bin = _pwa.BinaryPath() ?? throw new InvalidOperationException("firefoxpwa is not installed yet.");
        bool hadEngine = _pwa.RuntimeInstalled();
        log("Downloading Firefox from Mozilla…");
        var (st, o) = Pwa.Run(bin, new[] { "runtime", "install" }, line: log, step: "engine");
        if (st != 0) throw new SetupFailure("engine", "firefoxpwa runtime install", st, o);
        var exe = Directory.EnumerateFiles(Path.Combine(_pwa.BaseDir(), "runtime"), "firefox.exe", SearchOption.AllDirectories).FirstOrDefault();
        if (exe != null && !hadEngine) _pwa.MarkEngineInstalledByUs();
        if (exe == null) throw new SetupFailure("engine", "firefoxpwa runtime install", st, o);
        if (!SignedByMozilla(exe)) { log("The downloaded Firefox is not signed by Mozilla; it was not kept."); throw new InvalidOperationException("The Firefox download was not signed by Mozilla."); }
        log("Checked: Firefox is signed by Mozilla.");
    }

    static bool SignedByMozilla(string exe)
    {
        try
        {
            using var cert = new System.Security.Cryptography.X509Certificates.X509Certificate2(System.Security.Cryptography.X509Certificates.X509Certificate.CreateFromSignedFile(exe));
            return cert.Subject.Contains("Mozilla Corporation", StringComparison.OrdinalIgnoreCase);
        }
        catch (System.Security.Cryptography.CryptographicException) { return false; }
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

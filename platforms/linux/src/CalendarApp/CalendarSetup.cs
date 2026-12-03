using System.Diagnostics;
using System.Text;
using System.Text.Json;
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
                if ((url ?? start ?? "").Contains("calendar.google.com"))
                    return new Site(s.Name, s.Value.GetProperty("profile").GetString() ?? "", cfg.TryGetProperty("name", out var n) ? n.GetString() ?? AppName : AppName);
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

    static string Run(string exe, string[] args, Action<string>? log = null, IDictionary<string, string>? env = null)
    {
        var psi = new ProcessStartInfo(exe) { RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false };
        foreach (var a in args) psi.ArgumentList.Add(a);
        if (env != null) foreach (var kv in env) psi.Environment[kv.Key] = kv.Value;
        using var p = Process.Start(psi)!;
        var sb = new StringBuilder();
        void Line(string? l) { if (l == null) return; lock (sb) sb.AppendLine(l); log?.Invoke(l); }
        p.OutputDataReceived += (_, e) => Line(e.Data); p.ErrorDataReceived += (_, e) => Line(e.Data);
        p.BeginOutputReadLine(); p.BeginErrorReadLine(); p.WaitForExit();
        if (p.ExitCode != 0) throw new InvalidOperationException($"{Path.GetFileName(exe)} stopped with an error:\n{sb.ToString().Trim()}");
        return sb.ToString();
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
        var pwa = FirefoxPwa ?? throw new InvalidOperationException("firefoxpwa is not installed yet.");
        Run(pwa, new[] { "runtime", "install" }, log);
    }

    /// <summary>Create the Calendar app once and apply its settings. Returns the site.</summary>
    public static Site Setup(Action<string>? log = null)
    {
        var pwa = FirefoxPwa ?? throw new InvalidOperationException("firefoxpwa is not installed yet.");
        var site = FindSite();
        if (site == null)
        {
            var o = Run(pwa, new[] { "profile", "create", "--name", AppName }, log);
            var profile = o.Split("Profile created: ").Last().Split('\n')[0].Trim();
            if (profile.Length == 0 || !o.Contains("Profile created: ")) throw new InvalidOperationException("Could not create the profile:\n" + o);
            var o2 = Run(pwa, new[] { "site", "install", ManifestDataUrl(AppName), "--document-url", StartUrl, "--name", AppName, "--profile", profile }, log);
            var id = o2.Split("Web app installed: ").Last().Split('\n')[0].Trim();
            if (id.Length == 0 || !o2.Contains("Web app installed: ")) throw new InvalidOperationException("Could not install the app:\n" + o2);
            site = new Site(id, profile, AppName);
        }
        var dir = Path.Combine(PwaBase, "profiles", site.ProfileId);
        Directory.CreateDirectory(dir);
        foreach (var (k, v) in Prefs) SetPref(k, v, Path.Combine(dir, "user.js"));
        return site;
    }

    /// <summary>Open the Calendar window (or a page in it: a new tab of the running window).</summary>
    public static void Open(string? url = null)
    {
        var pwa = FirefoxPwa; var site = FindSite();
        if (pwa == null || site == null) return;
        var psi = new ProcessStartInfo(pwa) { UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true };
        foreach (var a in new[] { "site", "launch", "--direct-launch", site.Id }) psi.ArgumentList.Add(a);
        if (url != null) { psi.ArgumentList.Add("--url"); psi.ArgumentList.Add(url); }
        Process.Start(psi);
    }
}

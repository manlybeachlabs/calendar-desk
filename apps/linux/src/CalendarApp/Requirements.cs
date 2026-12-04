using System.Diagnostics;
using System.Net.Http;
using System.Text.Json;
namespace CalendarDesk.Linux;

public enum Requirement { FirefoxPwa, FirefoxEngine }

/// <summary>What the Welcome window checks and installs: firefoxpwa (official .deb from its GitHub release) and Mozilla's Firefox engine (firefoxpwa's own runtime, not the snap).</summary>
public static class Requirements
{
    public static List<Requirement> Missing()
    {
        var m = new List<Requirement>();
        if (CalendarSetup.FirefoxPwa == null) m.Add(Requirement.FirefoxPwa);
        if (!CalendarSetup.RuntimeInstalled) m.Add(Requirement.FirefoxEngine);
        return m;
    }
    public static string Name(Requirement r) => r == Requirement.FirefoxPwa ? "Firefox PWA" : "Firefox";
    public static string Caption(Requirement r) => r == Requirement.FirefoxPwa ? "Runs Calendar as an app." : "Mozilla's browser engine.";

    static string Arch => System.Runtime.InteropServices.RuntimeInformation.OSArchitecture switch
    { System.Runtime.InteropServices.Architecture.Arm64 => "arm64", System.Runtime.InteropServices.Architecture.X86 => "i386", _ => "amd64" };

    /// <summary>The package file of Firefox PWA's release for this computer: a .deb where apt is, an .rpm where dnf is (Fedora and relatives).</summary>
    public static (string Name, bool Rpm)? PackageFor(IEnumerable<string> assetNames, bool hasApt, bool hasDnf)
    {
        var rpmArch = Arch switch { "arm64" => "aarch64", "i386" => "i686", _ => "x86_64" };
        if (hasApt) { var n = assetNames.FirstOrDefault(a => a.EndsWith($"_{Arch}.deb")); return n == null ? null : (n, false); }
        if (hasDnf) { var n = assetNames.FirstOrDefault(a => a.EndsWith($".{rpmArch}.rpm") && a.StartsWith("firefoxpwa-")); return n == null ? null : (n, true); }
        return null;
    }

    /// <summary>Install what is missing. Needs the person's password once for the package (pkexec); the Firefox engine installs for the user alone.</summary>
    public static void Install(Action<string> log)
    {
        CalendarSetup.FailIfFakeAny();
        if (CalendarSetup.FirefoxPwa == null)
        {
            log("Downloading Firefox PWA…");
            var dir = Directory.CreateTempSubdirectory("calendar-desk-").FullName;
            string file; bool rpm;
            using (var http = new HttpClient())
            {
                http.DefaultRequestHeaders.UserAgent.ParseAdd("calendar-desk");
                var rel = http.GetStringAsync("https://api.github.com/repos/filips123/PWAsForFirefox/releases/latest").GetAwaiter().GetResult();
                using var doc = JsonDocument.Parse(rel);
                var assets = doc.RootElement.GetProperty("assets").EnumerateArray().ToDictionary(a => a.GetProperty("name").GetString()!, a => a.GetProperty("browser_download_url").GetString()!);
                var pick = PackageFor(assets.Keys, Env.Which("apt-get") != null, Env.Which("dnf") != null) ?? throw new InvalidOperationException("No Firefox PWA package for this computer.");
                rpm = pick.Rpm; file = Path.Combine(dir, pick.Name);
                File.WriteAllBytes(file, http.GetByteArrayAsync(assets[pick.Name]).GetAwaiter().GetResult());
            }
            log("Installing Firefox PWA (your password may be asked)…");
            var tool = rpm ? new[] { "dnf", "install", "-y", file } : new[] { "apt-get", "install", "-y", file };
            var sudoOk = Run("sudo", new[] { "-n", "true" }, null, null) == 0;
            var code = sudoOk ? Run("sudo", new[] { "-n" }.Concat(tool).ToArray(), null, "tool") : Run("pkexec", tool, null, "tool");
            try { Directory.Delete(dir, true); } catch { }
            if (code != 0) throw new InvalidOperationException("Couldn't install Firefox PWA.");
        }
        if (!CalendarSetup.RuntimeInstalled)
        {
            log("Getting Firefox from Mozilla…");
            CalendarSetup.InstallRuntime(null);   // firefoxpwa's own progress lines stay out of the window
        }
    }

    static int Run(string exe, string[] args, Action<string>? log, string? step)
    {
        if (step != null) CalendarSetup.SetupLogger?.Run(step, CalendarSetup.ShortCommand(Path.GetFileName(exe) + " " + string.Join(" ", args)));
        var sb = new System.Text.StringBuilder();
        var code = RunCore(exe, args, l => { lock (sb) sb.AppendLine(l); log?.Invoke(l); });
        if (step != null) CalendarSetup.SetupLogger?.Done(step, code, sb.ToString());
        return code;
    }

    static int RunCore(string exe, string[] args, Action<string>? log)
    {
        var psi = new ProcessStartInfo(exe) { RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false };
        foreach (var a in args) psi.ArgumentList.Add(a);
        try
        {
            using var p = Process.Start(psi)!;
            p.OutputDataReceived += (_, e) => { if (e.Data != null) log?.Invoke(e.Data); };
            p.ErrorDataReceived += (_, e) => { if (e.Data != null) log?.Invoke(e.Data); };
            p.BeginOutputReadLine(); p.BeginErrorReadLine(); p.WaitForExit();
            return p.ExitCode;
        }
        catch { return 127; }
    }
}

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

    /// <summary>Install what is missing. Needs the person's password once for the package (pkexec); the Firefox engine installs for the user alone.</summary>
    public static void Install(Action<string> log)
    {
        if (CalendarSetup.FirefoxPwa == null)
        {
            log("Downloading Firefox PWA…");
            var dir = Directory.CreateTempSubdirectory("calendar-desk-").FullName;
            var deb = Path.Combine(dir, $"firefoxpwa_{Arch}.deb");
            using (var http = new HttpClient())
            {
                http.DefaultRequestHeaders.UserAgent.ParseAdd("calendar-desk");
                var rel = http.GetStringAsync("https://api.github.com/repos/filips123/PWAsForFirefox/releases/latest").GetAwaiter().GetResult();
                using var doc = JsonDocument.Parse(rel);
                var url = doc.RootElement.GetProperty("assets").EnumerateArray().Select(a => a.GetProperty("browser_download_url").GetString()!)
                              .FirstOrDefault(u => u.EndsWith($"_{Arch}.deb")) ?? throw new InvalidOperationException("No Firefox PWA package for this computer.");
                File.WriteAllBytes(deb, http.GetByteArrayAsync(url).GetAwaiter().GetResult());
            }
            log("Installing Firefox PWA (your password may be asked)…");
            var sudoOk = Run("sudo", new[] { "-n", "true" }, null) == 0;
            var code = sudoOk ? Run("sudo", new[] { "-n", "apt-get", "install", "-y", deb }, null) : Run("pkexec", new[] { "apt-get", "install", "-y", deb }, null);
            try { Directory.Delete(dir, true); } catch { }
            if (code != 0) throw new InvalidOperationException("Couldn't install Firefox PWA.");
        }
        if (!CalendarSetup.RuntimeInstalled)
        {
            log("Getting Firefox from Mozilla…");
            CalendarSetup.InstallRuntime(null);   // firefoxpwa's own progress lines stay out of the window
        }
    }

    static int Run(string exe, string[] args, Action<string>? log)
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

using System.Diagnostics;
namespace CalendarDesk.Linux;

/// <summary>Clean uninstall of what Calendar Desk keeps for one person: its settings, the open-at-login entry and the Calendar window (the Firefox PWA site).
/// Firefox PWA itself and its Firefox engine stay (other apps may use them).</summary>
public static class Cleanup
{
    public static int Run()
    {
        var site = CalendarSetup.FindSite(); var pwa = CalendarSetup.FirefoxPwa;
        if (site != null && pwa != null)
        {
            try
            {
                var psi = new ProcessStartInfo(pwa) { UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true };
                foreach (var a in new[] { "site", "uninstall", "--quiet", site.Id }) psi.ArgumentList.Add(a);
                using var p = Process.Start(psi)!; p.WaitForExit(30000);
                // the profile Calendar Desk made holds the Google sign-in: it goes too (never the shared Default profile)
                if (site.ProfileId.Length > 0 && site.ProfileId != "00000000000000000000000000")
                {
                    var p2 = new ProcessStartInfo(pwa) { UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true };
                    foreach (var a in new[] { "profile", "remove", "--quiet", site.ProfileId }) p2.ArgumentList.Add(a);
                    using var q = Process.Start(p2)!; q.WaitForExit(30000);
                }
                var data = Environment.GetEnvironmentVariable("XDG_DATA_HOME") is { Length: > 0 } d ? d : Path.Combine(Env.Home, ".local/share");
                try { var apps = Path.Combine(data, "icons/hicolor/scalable/apps"); if (Directory.Exists(apps)) foreach (var f in Directory.EnumerateFiles(apps, $"FFPWA-{site.Id}*.svg")) File.Delete(f); } catch { }
            }
            catch { }
        }
        Autostart.Set(false);
        try { if (Directory.Exists(Env.ConfigDir)) Directory.Delete(Env.ConfigDir, true); } catch { }
        Console.WriteLine("Calendar Desk data removed.");
        return 0;
    }
}

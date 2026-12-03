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
            }
            catch { }
        }
        Autostart.Set(false);
        try { if (Directory.Exists(Env.ConfigDir)) Directory.Delete(Env.ConfigDir, true); } catch { }
        Console.WriteLine("Calendar Desk data removed.");
        return 0;
    }
}

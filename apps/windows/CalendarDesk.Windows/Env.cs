using System;
using System.Globalization;
using System.IO;
using CalendarDesk.Core;

namespace CalendarDesk.Windows;

/// <summary>Where Calendar Desk keeps its files and how the tests steer it. The same NEXTCAL_* variables as the Mac app:
/// NEXTCAL_HOME (settings folder), NEXTCAL_NOW (start of a fake clock that keeps running; NEXTCAL_CLOCK=fixed freezes it),
/// NEXTCAL_TZ, NEXTCAL_LOCALE (en_US = 12 h), NEXTCAL_ICS_FILE / NEXTCAL_ICS_FILES (made-up calendars), NEXTCAL_OPEN_LOG
/// (record what would open instead of opening it), NEXTCAL_PWA_DIR, NEXTCAL_FIREFOXPWA.</summary>
public static class Env
{
    public static string? Get(string key) { var v = Environment.GetEnvironmentVariable(key); return string.IsNullOrEmpty(v) ? null : v; }

    public static string SettingsDir => Get("NEXTCAL_HOME") ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "CalendarDesk");

    public static CoreContext MakeContext()
    {
        var ctx = new CoreContext { ConfigDir = SettingsDir };
        if (Get("NEXTCAL_TZ") is { } tz && CoreContext.FindZone(tz) is { } z) ctx.Zone = z;
        ctx.Use24Hour = Get("NEXTCAL_LOCALE") is { } loc ? !loc.StartsWith("en_US", StringComparison.OrdinalIgnoreCase)
            : !CultureInfo.CurrentCulture.DateTimeFormat.ShortTimePattern.Contains('t');
        if (Get("NEXTCAL_NOW") is { } now && DateTimeOffset.TryParse(now, CultureInfo.InvariantCulture, DateTimeStyles.None, out var start))
        {
            if (Get("NEXTCAL_CLOCK") == "fixed") ctx.Clock = () => start;
            else { var offset = start - DateTimeOffset.Now; ctx.Clock = () => DateTimeOffset.Now + offset; }
        }
        return ctx;
    }

    public static string? OpenLog => Get("NEXTCAL_OPEN_LOG");

    /// <summary>Every line goes through the problem report's filter before it reaches the disk (an error text can carry an email address, the home folder or a link).</summary>
    public static void Log(string line)
    {
        try { Directory.CreateDirectory(SettingsDir); File.AppendAllText(Path.Combine(SettingsDir, "manly-calendar.log"), $"{DateTimeOffset.Now:u} {CalendarDesk.Core.ProblemReport.Filter(line, Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), Environment.UserName, Array.Empty<string>())}\n"); } catch (IOException) { }
    }
}

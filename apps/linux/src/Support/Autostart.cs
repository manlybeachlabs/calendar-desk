namespace CalendarDesk.Linux;

/// <summary>Open at login: a .desktop file in ~/.config/autostart (the XDG way; works on GNOME, KDE, XFCE).</summary>
public static class Autostart
{
    static string FilePath => Path.Combine(Environment.GetEnvironmentVariable("XDG_CONFIG_HOME") is { Length: > 0 } c ? c : Path.Combine(Env.Home, ".config"), "autostart", "calendar-desk.desktop");
    public static bool Enabled => File.Exists(FilePath);
    public static void Set(bool on)
    {
        if (!on) { try { File.Delete(FilePath); } catch { } return; }
        Directory.CreateDirectory(Path.GetDirectoryName(FilePath)!);
        var exe = Environment.GetEnvironmentVariable("CALDESK_EXEC") ?? Environment.ProcessPath ?? "calendar-desk";
        File.WriteAllText(FilePath,
            "[Desktop Entry]\nType=Application\nName=Calendar Desk\nComment=Your next meeting in the tray\n" +
            $"Exec={exe} --background\nIcon=calendar-desk\nTerminal=false\nX-GNOME-Autostart-enabled=true\nX-GNOME-Autostart-Delay=3\n");
    }
}

namespace CalendarDesk.Linux;

public enum SessionKind { GnomeWayland, KdeWayland, OtherWayland, X11 }

public static class Env
{
    public const string AppId = "com.manlybeachlabs.CalendarDesk";
    public static string ConfigDir => Path.Combine(Environment.GetEnvironmentVariable("XDG_CONFIG_HOME") is { Length: > 0 } c ? c : Path.Combine(Home, ".config"), "calendar-desk");
    public static string DataDir => Path.Combine(Environment.GetEnvironmentVariable("XDG_DATA_HOME") is { Length: > 0 } c ? c : Path.Combine(Home, ".local/share"), "calendar-desk");
    public static string Home => Environment.GetEnvironmentVariable("HOME") ?? "/";

    public static SessionKind Session
    {
        get
        {
            var type = (Environment.GetEnvironmentVariable("XDG_SESSION_TYPE") ?? "").ToLowerInvariant();
            var desktop = (Environment.GetEnvironmentVariable("XDG_CURRENT_DESKTOP") ?? "").ToUpperInvariant();
            var wayland = type == "wayland" || (type == "" && Environment.GetEnvironmentVariable("WAYLAND_DISPLAY") != null);
            if (!wayland) return SessionKind.X11;
            if (desktop.Contains("GNOME")) return SessionKind.GnomeWayland;
            if (desktop.Contains("KDE")) return SessionKind.KdeWayland;
            return SessionKind.OtherWayland;
        }
    }

    /// <summary>Find a program on PATH (or in ~/.local/bin).</summary>
    public static string? Which(string name)
    {
        foreach (var d in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(':').Append(Path.Combine(Home, ".local/bin")))
            if (d.Length > 0 && File.Exists(Path.Combine(d, name))) return Path.Combine(d, name);
        return null;
    }
}

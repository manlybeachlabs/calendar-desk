namespace CalendarDesk.Linux;

public enum SessionKind { GnomeWayland, KdeWayland, OtherWayland, X11 }

public static class Env
{
    public const string AppId = "com.manlybeachlabs.CalendarDesk";
    public static string ConfigDir => Path.Combine(Environment.GetEnvironmentVariable("XDG_CONFIG_HOME") is { Length: > 0 } c ? c : Path.Combine(Home, ".config"), "calendar-desk");
    public static string DataDir => Path.Combine(Environment.GetEnvironmentVariable("XDG_DATA_HOME") is { Length: > 0 } c ? c : Path.Combine(Home, ".local/share"), "calendar-desk");
    /// <summary>NEXTCAL_OPEN_LOG (same as Mac, Windows and the core's tests): a file that gets the links a click would open, instead of opening them.</summary>
    public static string? OpenLog => Environment.GetEnvironmentVariable("NEXTCAL_OPEN_LOG") is { Length: > 0 } l ? l : null;

    /// <summary>Opens a page in the default browser; with NEXTCAL_OPEN_LOG set it only records the link (one line).</summary>
    public static void OpenUri(string u)
    {
        if (OpenLog is { } log) { RecordOpen(log, u); return; }
        try { Gtk.Functions.ShowUri(null, u, 0); } catch { System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("xdg-open", u) { UseShellExecute = false }); }
    }

    public static void RecordOpen(string log, string line)
    {
        try { File.AppendAllText(log, line + "\n"); } catch (IOException) { }
    }

    /// <summary>The app's log file (one line per event, private details already removed by the writer).</summary>
    public static string LogFile => Path.Combine(DataDir, "calendar-desk.log");
    /// <summary>Every line goes through the problem report's filter before it reaches the disk (an error text can carry an email address, the home folder or a link).</summary>
    public static void Log(string line)
    {
        try { Directory.CreateDirectory(DataDir); File.AppendAllText(LogFile, $"{DateTimeOffset.Now:u} {CalendarDesk.Core.ProblemReport.Filter(line, Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), Environment.UserName, Array.Empty<string>())}\n"); } catch (IOException) { } catch (UnauthorizedAccessException) { }
    }
    public static string Home => Environment.GetEnvironmentVariable("HOME") ?? "/";

    /// <summary>KDE (and other Wayland desktops that allow it) without libgtk4-layer-shell: the app runs on XWayland so that its notice window can be placed at the top right (GTK 4 cannot place Wayland windows). GNOME keeps Wayland and a desktop notification.</summary>
    public static bool ForcedX11 { get; private set; }
    public static void PickBackend(bool layerShell)
    {
        var kind = Session;
        if (kind is SessionKind.KdeWayland or SessionKind.OtherWayland && !layerShell && Environment.GetEnvironmentVariable("GDK_BACKEND") == null && Environment.GetEnvironmentVariable("DISPLAY") is { Length: > 0 })
        { Native.SetNativeEnv("GDK_BACKEND", "x11"); ForcedX11 = true; }
    }

    public static SessionKind Session
    {
        get
        {
            if (ForcedX11) return SessionKind.X11;
            var type = (Environment.GetEnvironmentVariable("XDG_SESSION_TYPE") ?? "").ToLowerInvariant();
            var desktop = (Environment.GetEnvironmentVariable("XDG_CURRENT_DESKTOP") ?? "").ToUpperInvariant();
            var wayland = type == "wayland" || (type == "" && Environment.GetEnvironmentVariable("WAYLAND_DISPLAY") != null);
            if (!wayland) return SessionKind.X11;
            if (desktop.Contains("GNOME")) return SessionKind.GnomeWayland;
            if (desktop.Contains("KDE")) return SessionKind.KdeWayland;
            return SessionKind.OtherWayland;
        }
    }

    /// <summary>How the notice appears: a small window at the top right where apps may place windows (X11, KDE and wlroots through layer-shell), a desktop notification on GNOME Wayland.</summary>
    public static bool UsesCornerWindow(SessionKind kind, bool layerShell) => kind == SessionKind.X11 || (kind is SessionKind.KdeWayland or SessionKind.OtherWayland && layerShell);

    /// <summary>Find a program on PATH (or in ~/.local/bin).</summary>
    public static string? Which(string name)
    {
        foreach (var d in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(':').Append(Path.Combine(Home, ".local/bin")))
            if (d.Length > 0 && File.Exists(Path.Combine(d, name))) return Path.Combine(d, name);
        return null;
    }
}

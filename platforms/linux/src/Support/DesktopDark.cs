namespace CalendarDesk.Linux;

/// <summary>Is the desktop dark? libadwaita answers for GNOME (colour scheme) and for desktops with a portal; on Cinnamon and KDE the dark look is a theme name, which libadwaita ignores, so the settings are read here (read only).</summary>
public static class DesktopDark
{
    public static bool ThemeNameIsDark(string? name) => (name ?? "").Contains("dark", StringComparison.OrdinalIgnoreCase);

    public static bool KdeglobalsIsDark(string? text)
    {
        if (text == null) return false;
        foreach (var l in text.Split('\n'))
            if (l.StartsWith("ColorScheme=", StringComparison.Ordinal)) return ThemeNameIsDark(l[12..]);
        return false;
    }

    static string? Get(string schema, string key)
    {
        try
        {
            var src = Gio.SettingsSchemaSource.GetDefault();
            var sch = src?.Lookup(schema, true);
            if (sch == null || !sch.HasKey(key)) return null;
            return Gio.Settings.New(schema).GetString(key);
        }
        catch { return null; }
    }

    static DateTime _at = DateTime.MinValue; static bool _last;
    /// <summary>The answer, read again at most every 5 seconds (it is asked once a second).</summary>
    public static bool Detect()
    {
        if ((DateTime.UtcNow - _at).TotalSeconds < 5) return _last;
        _at = DateTime.UtcNow; _last = Read(Environment.GetEnvironmentVariable("XDG_CURRENT_DESKTOP"));
        return _last;
    }

    static bool Read(string? desktop)
    {
        try
        {
            var d = (desktop ?? "").ToUpperInvariant();
            var scheme = Get("org.gnome.desktop.interface", "color-scheme");
            if (scheme == "prefer-dark") return true;
            if (scheme == "prefer-light") return false;
            // a theme name says "dark" only on desktops that choose their look by theme: not GNOME (its colour scheme answers) and not KDE (kdeglobals)
            var first = d.Split(':')[0];
            if (first is not ("GNOME" or "UBUNTU" or "POP" or "GNOME-CLASSIC" or "GNOME-FLASHBACK" or "KDE"))
            {
                if (ThemeNameIsDark(Get("org.cinnamon.desktop.interface", "gtk-theme"))) return true;
                if (ThemeNameIsDark(Get("org.gnome.desktop.interface", "gtk-theme"))) return true;
            }
            if (!d.Contains("KDE")) return false;
            var cfg = Environment.GetEnvironmentVariable("XDG_CONFIG_HOME") is { Length: > 0 } c ? c : Path.Combine(Env.Home, ".config");
            var kde = Path.Combine(cfg, "kdeglobals");
            return File.Exists(kde) && KdeglobalsIsDark(File.ReadAllText(kde));
        }
        catch { return false; }
    }
}

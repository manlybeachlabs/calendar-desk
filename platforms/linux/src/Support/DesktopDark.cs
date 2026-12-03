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

    public static bool Detect()
    {
        try
        {
            if (Get("org.gnome.desktop.interface", "color-scheme") == "prefer-dark") return true;
            if (ThemeNameIsDark(Get("org.gnome.desktop.interface", "gtk-theme"))) return true;
            if (ThemeNameIsDark(Get("org.cinnamon.desktop.interface", "gtk-theme"))) return true;
            var cfg = Environment.GetEnvironmentVariable("XDG_CONFIG_HOME") is { Length: > 0 } c ? c : Path.Combine(Env.Home, ".config");
            var kde = Path.Combine(cfg, "kdeglobals");
            return File.Exists(kde) && KdeglobalsIsDark(File.ReadAllText(kde));
        }
        catch { return false; }
    }
}

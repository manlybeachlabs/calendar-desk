namespace CalendarDesk.Linux;

public static class Fmt
{
    /// <summary>The desktop's 12 or 24 hour setting (read only).</summary>
    public static readonly bool Use12h = Detect();
    static bool Detect()
    {
        try
        {
            var src = Gio.SettingsSchemaSource.GetDefault();
            if (src?.Lookup("org.gnome.desktop.interface", true) == null) return false;
            return Gio.Settings.New("org.gnome.desktop.interface").GetString("clock-format") == "12h";
        }
        catch { return false; }
    }
}

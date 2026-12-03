using System.Globalization;
using System.Text;
namespace CalendarDesk.Linux;

/// <summary>
/// The date icon of the Calendar window (the Mac's DateIcon, for the taskbar): a purple band with the weekday in capitals, and the day below it,
/// in Calendar Desk's colours, light and dark. The desktop shows the icon of the .desktop file firefoxpwa made for the window, so the icon is
/// replaced under its own name and the desktop is told to look again. Measured on GNOME 46 (see docs/linux-date-icon.md): the picture is
/// written to a temporary file and renamed over the old one, the icon theme folder and the .desktop file are touched; the taskbar changes in
/// about ten seconds without restarting the window.
/// </summary>
public static class DateIcon
{
    public static (string Weekday, string Day) Parts(DateTime date) =>
        (date.ToString("ddd", CultureInfo.InvariantCulture).ToUpperInvariant(), date.Day.ToString(CultureInfo.InvariantCulture));

    sealed record Palette(string Body1, string Body2, string Border, string Band1, string Band2, string Ink);
    static readonly Palette Light = new("#FFFFFF", "#F4F4FA", "#E4E3F0", "#6450D5", "#34218F", "#18243A");
    static readonly Palette Dark = new("#302E42", "#222131", "#393847", "#7961E3", "#4D36B6", "#F7F7FC");

    /// <summary>The artwork as SVG (1024 x 1024 units, the same tile, band and sizes as the Mac icon). Text lengths are fixed so that the layout does not depend on the font.</summary>
    public static string Svg(DateTime date, bool dark)
    {
        var (wd, day) = Parts(date); var p = dark ? Dark : Light;
        var dayLen = day.Length > 1 ? 470 : 255;
        var sb = new StringBuilder();
        sb.Append("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1024\" height=\"1024\" viewBox=\"0 0 1024 1024\">");
        sb.Append($"<defs><linearGradient id=\"b\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop offset=\"0\" stop-color=\"{p.Body1}\"/><stop offset=\"1\" stop-color=\"{p.Body2}\"/></linearGradient>");
        sb.Append($"<linearGradient id=\"h\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop offset=\"0\" stop-color=\"{p.Band1}\"/><stop offset=\"1\" stop-color=\"{p.Band2}\"/></linearGradient>");
        sb.Append("<clipPath id=\"t\"><rect x=\"100\" y=\"100\" width=\"824\" height=\"824\" rx=\"185\"/></clipPath></defs>");
        sb.Append("<rect x=\"100\" y=\"100\" width=\"824\" height=\"824\" rx=\"185\" fill=\"url(#b)\"/>");
        sb.Append("<rect x=\"100\" y=\"100\" width=\"824\" height=\"296\" fill=\"url(#h)\" clip-path=\"url(#t)\"/>");
        sb.Append($"<rect x=\"100\" y=\"100\" width=\"824\" height=\"824\" rx=\"185\" fill=\"none\" stroke=\"{p.Border}\" stroke-width=\"2\"/>");
        const string font = "font-family=\"Inter, Cantarell, 'Noto Sans', 'DejaVu Sans', sans-serif\"";
        sb.Append($"<text x=\"512\" y=\"326\" {font} font-weight=\"800\" font-size=\"196\" text-anchor=\"middle\" fill=\"#FFFFFF\" textLength=\"{(wd.Length == 3 ? 560 : 520)}\" lengthAdjust=\"spacingAndGlyphs\">{wd}</text>");
        sb.Append($"<text x=\"512\" y=\"824\" {font} font-weight=\"700\" font-size=\"440\" text-anchor=\"middle\" fill=\"{p.Ink}\" textLength=\"{dayLen}\" lengthAdjust=\"spacingAndGlyphs\">{day}</text>");
        sb.Append("</svg>");
        return sb.ToString();
    }

    static int _invalidated;
    /// <summary>Tell the running app to look at the Calendar window and write the icon again (after a set-up).</summary>
    public static void Invalidate() => Interlocked.Exchange(ref _invalidated, 1);
    public static bool TakeInvalidated() => Interlocked.Exchange(ref _invalidated, 0) == 1;

    static string DataHome => Environment.GetEnvironmentVariable("XDG_DATA_HOME") is { Length: > 0 } c ? c : Path.Combine(Env.Home, ".local/share");

    /// <summary>How a desktop is told about the new picture. Measured on GNOME 46, KDE Plasma 5.27 and Cinnamon 6.0 (docs/linux-date-icon.md).</summary>
    public enum Way
    {
        /// <summary>GNOME and others: the same icon name, a renamed-in file, the theme folder and the .desktop file touched.</summary>
        SameName,
        /// <summary>KDE Plasma: a new icon name each day in the .desktop file (the same name was not reloaded reliably).</summary>
        DatedName,
        /// <summary>Cinnamon: as SameName, then the shell's icon theme is asked to look again (org.Cinnamon.Eval).</summary>
        SameNameThenRescan,
    }
    public static Way WayFor(string? desktop)
    {
        var d = (desktop ?? "").ToUpperInvariant();
        if (d.Contains("KDE") || d.Contains("PLASMA")) return Way.DatedName;
        if (d.Contains("CINNAMON")) return Way.SameNameThenRescan;
        return Way.SameName;
    }

    /// <summary>Replace the Calendar window's icon with the one for this date. Returns true when something was written. Safe to call often: it does nothing when the icon is already current.</summary>
    public static bool Apply(CalendarSetup.Site site, DateTime date, bool dark, string? dataHome = null, string? desktop = null)
    {
        try
        {
            var data = dataHome ?? DataHome;
            var way = WayFor(desktop ?? Environment.GetEnvironmentVariable("XDG_CURRENT_DESKTOP"));
            var hicolor = Path.Combine(data, "icons/hicolor");
            var apps = Path.Combine(hicolor, "scalable/apps");
            var name = $"FFPWA-{site.Id}";
            var target = Path.Combine(apps, name + ".svg");
            var svg = Svg(date, dark);
            var datedName = $"{name}-{date:yyyyMMdd}{(dark ? "d" : "l")}";
            var datedFile = Path.Combine(apps, datedName + ".svg");
            var desktopFile = Path.Combine(data, "applications", name + ".desktop");
            // firefoxpwa draws its own PNGs again after an update: remove them so that the one picture is the only one
            var keep = new HashSet<string> { target, datedFile };
            var stale = Directory.Exists(hicolor) ? Directory.EnumerateFiles(hicolor, name + "*", SearchOption.AllDirectories).Where(f => !keep.Contains(f) && !Path.GetFileName(f).StartsWith('.')).ToList() : new List<string>();
            if (way != Way.DatedName) stale.AddRange(keep.Where(f => f == datedFile && File.Exists(f)));
            var current = File.Exists(target) && File.ReadAllText(target) == svg;
            var iconLine = File.Exists(desktopFile) ? File.ReadAllLines(desktopFile).FirstOrDefault(l => l.StartsWith("Icon=")) : null;
            var wantLine = "Icon=" + (way == Way.DatedName ? datedName : name);
            if (stale.Count == 0 && current && (iconLine == null || iconLine == wantLine) && (way != Way.DatedName || File.Exists(datedFile))) return false;
            Directory.CreateDirectory(apps);
            void Put(string file) { var tmp = Path.Combine(apps, $".{name}.{Environment.ProcessId}.tmp"); File.WriteAllText(tmp, svg); File.Move(tmp, file, true); }   // the rename changes the folder: the theme sees a new file
            Put(target);                                         // always: the plain name stays valid if firefoxpwa writes the .desktop file again
            if (way == Way.DatedName) Put(datedFile);
            var now = DateTime.UtcNow;
            if (File.Exists(desktopFile))
            {
                if (iconLine != null && iconLine != wantLine)
                {
                    var tmp = desktopFile + ".tmp";
                    File.WriteAllLines(tmp, File.ReadAllLines(desktopFile).Select(l => l.StartsWith("Icon=") ? wantLine : l));
                    File.Move(tmp, desktopFile, true);
                }
            }
            foreach (var f in stale) try { File.Delete(f); } catch { }   // after the .desktop file names the new picture
            Directory.SetLastWriteTimeUtc(hicolor, now);         // the icon theme folder: the theme looks again
            if (File.Exists(desktopFile)) File.SetLastWriteTimeUtc(desktopFile, DateTime.UtcNow);   // last: the taskbar re-reads the app entry (the order was measured)
            Nudge(way);
            return true;
        }
        catch { return false; }
    }

    /// <summary>The last step for desktops that do not look by themselves. Failures are ignored: the icon then changes with the next theme refresh.</summary>
    static void Nudge(Way way)
    {
        try
        {
            if (way == Way.SameNameThenRescan)
                Run("gdbus", "call", "--session", "--dest", "org.Cinnamon", "--object-path", "/org/Cinnamon", "--method", "org.Cinnamon.Eval", "imports.gi.Gtk.IconTheme.get_default().rescan_if_needed()");
        }
        catch { }
    }
    static void Run(params string[] a)
    {
        // never on the window thread, never longer than 5 seconds
        _ = Task.Run(() =>
        {
            try
            {
                var psi = new System.Diagnostics.ProcessStartInfo(a[0]) { UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true };
                foreach (var x in a.Skip(1)) psi.ArgumentList.Add(x);
                using var p = System.Diagnostics.Process.Start(psi)!;
                if (!p.WaitForExit(5000)) { try { p.Kill(); } catch { } }
            }
            catch { }
        });
    }
}

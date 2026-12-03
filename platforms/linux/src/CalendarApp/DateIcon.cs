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
        sb.Append($"<text x=\"512\" y=\"824\" {font} font-weight=\"600\" font-size=\"440\" text-anchor=\"middle\" fill=\"{p.Ink}\" textLength=\"{dayLen}\" lengthAdjust=\"spacingAndGlyphs\">{day}</text>");
        sb.Append("</svg>");
        return sb.ToString();
    }

    static string DataHome => Environment.GetEnvironmentVariable("XDG_DATA_HOME") is { Length: > 0 } c ? c : Path.Combine(Env.Home, ".local/share");

    /// <summary>Replace the Calendar window's icon with the one for this date. Returns true when something was written. Safe to call often: it does nothing when the icon is already current.</summary>
    public static bool Apply(CalendarSetup.Site site, DateTime date, bool dark, string? dataHome = null)
    {
        try
        {
            var data = dataHome ?? DataHome;
            var hicolor = Path.Combine(data, "icons/hicolor");
            var apps = Path.Combine(hicolor, "scalable/apps");
            var name = $"FFPWA-{site.Id}";
            var target = Path.Combine(apps, name + ".svg");
            var svg = Svg(date, dark);
            // firefoxpwa draws its own PNGs again after an update: remove them so that the one picture is the only one
            var stale = Directory.Exists(hicolor) ? Directory.EnumerateFiles(hicolor, name + ".*", SearchOption.AllDirectories).Where(f => !f.EndsWith("/scalable/apps/" + name + ".svg")).ToList() : new List<string>();
            if (stale.Count == 0 && File.Exists(target) && File.ReadAllText(target) == svg) return false;
            Directory.CreateDirectory(apps);
            var tmp = Path.Combine(apps, $".{name}.{Environment.ProcessId}.tmp");
            File.WriteAllText(tmp, svg);
            File.Move(tmp, target, true);                      // the rename changes the folder, the theme sees a new file
            foreach (var f in stale) try { File.Delete(f); } catch { }
            var now = DateTime.UtcNow;
            Directory.SetLastWriteTimeUtc(hicolor, now);        // the icon theme folder: GNOME and KDE look again
            var desktop = Path.Combine(data, "applications", name + ".desktop");
            if (File.Exists(desktop)) File.SetLastWriteTimeUtc(desktop, now);   // the taskbar re-reads the app entry
            return true;
        }
        catch { return false; }
    }
}

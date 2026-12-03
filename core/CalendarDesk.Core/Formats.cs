using System.Globalization;
using System.Text;

namespace CalendarDesk.Core;

/// <summary>Times and dates as the menu shows them. Times follow the 12 or 24 hour setting (<see cref="CoreContext.Use24Hour"/>);
/// the day names stay English.</summary>
public static class Formats
{
    public const char Thin = ' ', NarrowNbsp = ' ';
    static readonly CultureInfo En = CultureInfo.GetCultureInfo("en-US");

    public static string Time(CoreContext ctx, DateTimeOffset t)
    {
        var d = ctx.ToLocal(t);
        if (ctx.Use24Hour) return d.ToString("HH:mm", CultureInfo.InvariantCulture);
        return d.ToString("h:mm", CultureInfo.InvariantCulture) + NarrowNbsp + (d.Hour < 12 ? "AM" : "PM");
    }

    /// <summary>"09:45 – 10:15" (thin spaces around the dash); 12 h: "9:45 – 10:15 AM" or "11:30 AM – 1:00 PM"; across midnight both dates are shown.</summary>
    public static string Range(CoreContext ctx, DateTimeOffset a, DateTimeOffset b)
    {
        var da = ctx.ToLocal(a); var db = ctx.ToLocal(b);
        if (da.Date != db.Date)
        {
            string Full(DateTime d, DateTimeOffset t) => (ctx.Use24Hour ? d.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture) : d.ToString("M/d/yyyy", CultureInfo.InvariantCulture)) + ", " + Time(ctx, t);
            return $"{Full(da, a)}{Thin}–{Thin}{Full(db, b)}";
        }
        if (ctx.Use24Hour) return $"{da:HH:mm}{Thin}–{Thin}{db:HH:mm}";
        bool samePeriod = (da.Hour < 12) == (db.Hour < 12);
        string H(DateTime d) => d.ToString("h:mm", CultureInfo.InvariantCulture);
        string P(DateTime d) => NarrowNbsp + (d.Hour < 12 ? "AM" : "PM");
        return samePeriod ? $"{H(da)}{Thin}–{Thin}{H(db)}{P(db)}" : $"{H(da)}{P(da)}{Thin}–{Thin}{H(db)}{P(db)}";
    }

    /// <summary>"Tue, Dec 1".</summary>
    public static string Day(CoreContext ctx, DateTimeOffset t) => ctx.ToLocal(t).ToString("ddd, MMM d", En);

    /// <summary>The first <paramref name="n"/> characters (as people count them: an emoji is one), with "…" when cut.</summary>
    public static string Short(string s, int n = 24)
    {
        var els = Elements(s);
        return els.Count > n ? string.Concat(els.Take(n - 1)) + "…" : s;
    }

    public static List<string> Elements(string s)
    {
        var l = new List<string>(); var e = StringInfo.GetTextElementEnumerator(s);
        while (e.MoveNext()) l.Add((string)e.Current);
        return l;
    }

    public static string Duration(int minutes) => minutes < 60 ? $"{minutes}m" : $"{minutes / 60}h" + (minutes % 60 == 0 ? "" : $" {minutes % 60}m");
    public static string MinutesWord(int m) => m == 1 ? "1 minute" : $"{m} minutes";
}

/// <summary>Tray text cut by width, the title gives way with "…". The Mac app measures in the menu bar font at 140 pt; here the
/// measure is a function the caller can replace (the Windows app plugs in real text measuring). The default is a proportional
/// estimate tuned to the Mac goldens.</summary>
public static class BarText
{
    public const string IsolateStart = "⁨", IsolateEnd = "⁩";
    public static double MaxWidth { get; set; } = 140;
    public static Func<string, double> Measure { get; set; } = Estimate;

    /// <summary>Estimated width in points of 13 pt system text.</summary>
    public static double Estimate(string text)
    {
        double w = 0;
        foreach (var r in text.EnumerateRunes())
        {
            int c = r.Value;
            if (c is 0x2068 or 0x2069) continue;
            if (c >= 0x2E80 && c <= 0xFFEF && !(c >= 0xFF61 && c <= 0xFF9F)) { w += 13.0; continue; }   // CJK and full width
            if (c >= 0x1F000) { w += 13.0; continue; }
            char ch = (char)Math.Min(c, 0xFFFF);
            w += ch switch
            {
                ' ' => 2.926, 'i' or 'l' or 'j' or '.' or ',' or ':' or ';' or '\'' or '!' or '|' => 2.324,
                'I' or 't' or 'f' or 'r' or '(' or ')' or '[' or ']' or '-' => 7.514,
                'm' or 'M' => 9.728, 'w' or 'W' => 10.364,
                '…' => 12.606, '·' => 3.055, '▸' => 2.804, '+' => 3.403,
                >= 'A' and <= 'Z' => 8.141, >= '0' and <= '9' => 7.742,
                >= '֐' and <= '׿' => 7.266,
                _ => 7.414,
            };
        }
        return w;
    }

    public static string Fit(string prefix, string title, string suffix)
    {
        var chars = Formats.Elements(title);
        for (int n = chars.Count; n >= 0; n--)
        {
            var text = prefix + IsolateStart + string.Concat(chars.Take(n)) + (n < chars.Count ? "…" : "") + IsolateEnd + suffix;
            if (Measure(text) <= MaxWidth || n == 0) return text;
        }
        return prefix + suffix;
    }
}

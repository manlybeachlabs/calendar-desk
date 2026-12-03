using System.Globalization;

namespace CalendarDesk.Core;

public sealed record Prop(string Name, Dictionary<string, string> Params, string Value);

/// <summary>One VEVENT: property name (upper case) to its occurrences.</summary>
public sealed class RawEvent : Dictionary<string, List<Prop>>
{
    public Prop? First(string name) => TryGetValue(name, out var l) && l.Count > 0 ? l[0] : null;
}

public readonly record struct PDate(DateTimeOffset Date, bool AllDay, TimeZoneInfo Zone);

public static class Ics
{
    public static List<string> Unfold(string text)
    {
        var lines = new List<string>();
        foreach (var raw in text.Replace("\r\n", "\n").Split('\n'))
        {
            if (raw.Length > 0 && (raw[0] == ' ' || raw[0] == '\t') && lines.Count > 0) lines[^1] += raw[1..];
            else lines.Add(raw);
        }
        return lines;
    }

    public static Prop? ParseProp(string line)
    {
        bool inQuote = false; int colon = -1;
        for (int i = 0; i < line.Length; i++)
        {
            char c = line[i];
            if (c == '"') inQuote = !inQuote;
            else if (c == ':' && !inQuote) { colon = i; break; }
        }
        if (colon < 0) return null;
        var head = line[..colon];
        var value = line[(colon + 1)..];
        var parts = head.Split(';');
        var ps = new Dictionary<string, string>();
        foreach (var p in parts.Skip(1))
        {
            var eq = p.IndexOf('=');
            if (eq > 0 && eq < p.Length - 1) ps[p[..eq].ToUpperInvariant()] = p[(eq + 1)..].Replace("\"", "");
        }
        return new Prop(parts[0].ToUpperInvariant(), ps, value);
    }

    public static string Unescape(string s) =>
        s.Replace("\\n", "\n").Replace("\\N", "\n").Replace("\\,", ",").Replace("\\;", ";").Replace("\\\\", "\\");

    public static List<RawEvent> Parse(string text)
    {
        var events = new List<RawEvent>();
        RawEvent? cur = null; int alarm = 0;
        foreach (var line in Unfold(text))
        {
            switch (line)
            {
                case "BEGIN:VEVENT": cur = new RawEvent(); alarm = 0; break;
                case "END:VEVENT": if (cur != null) events.Add(cur); cur = null; break;
                case "BEGIN:VALARM": alarm++; break;
                case "END:VALARM": alarm--; break;
                default:
                    if (cur != null && alarm == 0 && ParseProp(line) is { } p)
                    {
                        if (!cur.TryGetValue(p.Name, out var l)) cur[p.Name] = l = new List<Prop>();
                        l.Add(p);
                    }
                    break;
            }
        }
        return events;
    }

    /// <summary>DTSTART-style value: 20261201T094500, ...Z (UTC), or a date (VALUE=DATE / 8 digits). No TZID: the context's zone.</summary>
    public static PDate? ParseDate(Prop p, CoreContext ctx)
    {
        var v = p.Value.Trim();
        bool isDate = (p.Params.TryGetValue("VALUE", out var vv) && vv == "DATE") || v.Length == 8;
        bool utc = v.EndsWith('Z');
        TimeZoneInfo tz;
        if (utc) tz = TimeZoneInfo.Utc;
        else if (p.Params.TryGetValue("TZID", out var t) && CoreContext.FindZone(t) is { } z) tz = z;
        else tz = ctx.Zone;
        var s = utc ? v[..^1] : v;
        if (!DateTime.TryParseExact(s, isDate ? "yyyyMMdd" : "yyyyMMdd'T'HHmmss", CultureInfo.InvariantCulture, DateTimeStyles.None, out var local)) return null;
        return new PDate(Resolve(local, tz), isDate, tz);
    }

    public static DateTimeOffset Resolve(DateTime local, TimeZoneInfo tz)
    {
        var u = DateTime.SpecifyKind(local, DateTimeKind.Unspecified);
        TimeSpan off;
        if (tz.IsInvalidTime(u)) off = tz.BaseUtcOffset;
        else if (tz.IsAmbiguousTime(u)) off = tz.GetAmbiguousTimeOffsets(u).Max();
        else off = tz.GetUtcOffset(u);
        return new DateTimeOffset(u, off);
    }
}

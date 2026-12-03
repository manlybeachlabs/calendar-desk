namespace CalendarDesk.Core;

public sealed class RRule
{
    public string Freq = "DAILY";
    public int Interval = 1;
    public int? Count;
    public DateTimeOffset? Until;
    /// <summary>Ord: 1, -1, ... or null; Wd: Sunday = 1 ... Saturday = 7 (the Mac Calendar numbering).</summary>
    public List<(int? Ord, int Wd)> ByDay = new();
    public List<int> ByMonthDay = new();
}

public static class Recurrence
{
    static readonly Dictionary<string, int> WeekdayMap = new() { ["SU"] = 1, ["MO"] = 2, ["TU"] = 3, ["WE"] = 4, ["TH"] = 5, ["FR"] = 6, ["SA"] = 7 };

    public static RRule ParseRRule(string value, Dictionary<string, string> dtstartParams, CoreContext ctx)
    {
        var r = new RRule();
        foreach (var part in value.Split(';', StringSplitOptions.RemoveEmptyEntries))
        {
            var i = part.IndexOf('=');
            if (i < 0) continue;
            var k = part[..i].ToUpperInvariant(); var v = part[(i + 1)..];
            switch (k)
            {
                case "FREQ": r.Freq = v.ToUpperInvariant(); break;
                case "INTERVAL": r.Interval = Math.Max(1, int.TryParse(v, out var n) ? n : 1); break;
                case "COUNT": if (int.TryParse(v, out var c)) r.Count = c; break;
                case "UNTIL":
                    {
                        var ps = new Dictionary<string, string>();
                        if (dtstartParams.TryGetValue("TZID", out var tz)) ps["TZID"] = tz;
                        r.Until = Ics.ParseDate(new Prop("UNTIL", ps, v), ctx)?.Date; break;
                    }
                case "BYDAY":
                    foreach (var d in v.Split(','))
                    {
                        if (d.Length < 2 || !WeekdayMap.TryGetValue(d[^2..].ToUpperInvariant(), out var wd)) continue;
                        var ord = d[..^2];
                        r.ByDay.Add((ord.Length == 0 ? null : (int.TryParse(ord, out var o) ? o : null), wd));
                    }
                    break;
                case "BYMONTHDAY": r.ByMonthDay = v.Split(',').Select(x => int.TryParse(x, out var m) ? (int?)m : null).Where(x => x.HasValue).Select(x => x!.Value).ToList(); break;
            }
        }
        return r;
    }

    static int Weekday(DateTime d) => (int)d.DayOfWeek + 1;          // Sunday = 1
    static int MonOffset(int weekday) => (weekday + 5) % 7;          // Mon = 0 ... Sun = 6

    /// <summary>Occurrence starts of a rule from <paramref name="start"/> (in its own zone) up to <paramref name="windowEnd"/>.</summary>
    public static List<DateTimeOffset> Expand(DateTimeOffset start, TimeZoneInfo tz, RRule rule, DateTimeOffset windowEnd)
    {
        var startLocal = TimeZoneInfo.ConvertTime(start, tz).DateTime;
        var tod = startLocal.TimeOfDay;
        var startDay = startLocal.Date;
        var outList = new List<DateTimeOffset>();
        int n = 0;

        bool Emit(DateTime day)
        {
            var d = Ics.Resolve(day.Date + tod, tz);
            if (d < start) return true;
            if (rule.Until is { } u && d > u) return false;
            if (rule.Count is { } c && n >= c) return false;
            n++;
            if (d > windowEnd) return false;
            outList.Add(d);
            return true;
        }

        for (int k = 0; k < 10000; k++)
        {
            long step64 = (long)k * rule.Interval;
            if (step64 > 200_000) return outList;   // beyond year 9999 whatever the unit: nothing more to find
            int step = (int)step64;
            switch (rule.Freq)
            {
                case "DAILY":
                    if (!Emit(startDay.AddDays(step))) return outList;
                    break;
                case "WEEKLY":
                    {
                        int wdStart = Weekday(startDay);
                        var monday = startDay.AddDays(-MonOffset(wdStart));
                        var periodMonday = monday.AddDays(step * 7);
                        var wds = (rule.ByDay.Count == 0 ? new List<int> { wdStart } : rule.ByDay.Select(b => b.Wd).ToList()).OrderBy(MonOffset).ToList();
                        foreach (var wd in wds) if (!Emit(periodMonday.AddDays(MonOffset(wd)))) return outList;
                        break;
                    }
                case "MONTHLY":
                    {
                        var anchor = new DateTime(startDay.Year, startDay.Month, 1).AddMonths(step);
                        if (Ics.Resolve(anchor, tz) > windowEnd) return outList;
                        int dayCount = DateTime.DaysInMonth(anchor.Year, anchor.Month);
                        DateTime? Day(int dom) => dom >= 1 && dom <= dayCount ? anchor.AddDays(dom - 1) : null;
                        var days = new List<DateTime>();
                        if (rule.ByDay.Count > 0)
                        {
                            foreach (var (ord, wd) in rule.ByDay)
                            {
                                var matches = Enumerable.Range(1, dayCount).Select(d => Day(d)!.Value).Where(d => Weekday(d) == wd).ToList();
                                if (ord is { } o)
                                {
                                    int idx = o > 0 ? o - 1 : matches.Count + o;
                                    if (idx >= 0 && idx < matches.Count) days.Add(matches[idx]);
                                }
                                else days.AddRange(matches);
                            }
                        }
                        else if (rule.ByMonthDay.Count > 0)
                        {
                            foreach (var m in rule.ByMonthDay) if (Day(m > 0 ? m : dayCount + m + 1) is { } d) days.Add(d);
                        }
                        else if (Day(startDay.Day) is { } d0) days.Add(d0);
                        foreach (var d in days.OrderBy(x => x)) if (!Emit(d)) return outList;
                        break;
                    }
                case "YEARLY":
                    {
                        DateTime d;
                        try { d = startDay.AddYears(step); } catch (ArgumentOutOfRangeException) { return outList; }
                        // Feb 29 +1 year clamps to Feb 28 in .NET; the rule skips years without that day
                        if (d.Day != startDay.Day) continue;
                        if (!Emit(d)) return outList;
                        break;
                    }
                default:
                    return outList;
            }
        }
        return outList;
    }
}

using CalendarDesk.Linux.Tray;
namespace CalendarDesk.Linux;

/// <summary>The tray menu: same texts as the Mac app's menu (Today / Tomorrow, rows, Join, documents, Refresh Now, Open Calendar Desk, Settings & More…, Quit).</summary>
public static class MenuBuilder
{
    public static string Short(string s, int n = 24) => s.Length > n ? s[..(n - 1)] + "…" : s;
    public static string Duration(int minutes) => minutes < 60 ? $"{minutes}m" : $"{minutes / 60}h" + (minutes % 60 == 0 ? "" : $" {minutes % 60}m");
    public static bool Use12h = ClockIs12h();
    static bool ClockIs12h()
    {
        try
        {   // the desktop's 12 or 24 hour setting (read only)
            var src = Gio.SettingsSchemaSource.GetDefault();
            if (src?.Lookup("org.gnome.desktop.interface", true) == null) return false;
            return Gio.Settings.New("org.gnome.desktop.interface").GetString("clock-format") == "12h";
        }
        catch { return false; }
    }
    public static string T(DateTime d) => Use12h ? d.ToString("h:mm tt", System.Globalization.CultureInfo.InvariantCulture) : d.ToString("HH:mm", System.Globalization.CultureInfo.InvariantCulture);

    public sealed record Actions(Action<string> OpenJoin, Action<string> OpenLink, Action<Meeting> OpenEvent, Action Refresh, Action OpenCalendar, Action Settings, Action Quit);

    public static (string title, string tooltip, string icon) BarLook(bool loaded, string? error, Meeting? current, Meeting? next, DateTime now)
    {
        if (!loaded) return (error != null ? "Not connected" : "Loading…", "", "calendar-desk-symbolic");
        if (current != null) { var m = Math.Max(1, (int)Math.Ceiling((current.End - now).TotalMinutes)); return ("▸ " + Short(current.Title, 20) + $" · {Duration(m)} left", "", "calendar-desk-symbolic"); }
        if (next != null)
        {
            var m = (int)Math.Ceiling((next.Start - now).TotalMinutes);
            return (Short(next.Title, 20) + (m <= 60 ? $" in {m}m" : " at " + T(next.Start)), "", "calendar-desk-symbolic");
        }
        return ("", "No more meetings today", now.Hour is >= 5 and < 19 ? "calendar-desk-day-symbolic" : "calendar-desk-night-symbolic");
    }

    public static List<MenuNode> Build(IReadOnlyList<Meeting> events, string? error, DateTime? updated, DateTime now, Actions a)
    {
        var m = new List<MenuNode>();
        if (updated == null)
        {
            m.Add(new MenuNode { Label = error != null ? "⚠︎ " + Short(error, 60) : "Loading…", Enabled = false });
            m.Add(MenuNode.Sep());
            Foot(m, a);
            return m;
        }
        var days = new[] { now.Date, now.Date.AddDays(1) };
        for (int i = 0; i < 2; i++)
        {
            var day = days[i];
            m.Add(new MenuNode { Label = (i == 0 ? "Today" : "Tomorrow") + " · " + day.ToString("ddd d MMM", System.Globalization.CultureInfo.InvariantCulture), Enabled = false });
            var list = events.Where(e => e.Start.Date == day || (e.AllDay && e.Start <= day && e.End > day) || (i == 0 && !e.AllDay && e.Start <= now && e.End > now))
                             .Where(e => e.AllDay || e.End > now)
                             .OrderBy(e => e.AllDay ? 0 : 1).ThenBy(e => e.Start)
                             .GroupBy(e => e.Uid + "|" + e.Start).Select(g => g.First()).ToList();
            foreach (var e in list)
            {
                var live = !e.AllDay && e.Start <= now && e.End > now;
                var when = e.AllDay ? "All day" : $"{T(e.Start)} – {T(e.End)}";
                var ev = e;
                m.Add(new MenuNode { Label = (live ? "▸ " : "") + $"{when}  {Short(e.Title, 44)}", OnClick = () => a.OpenEvent(ev) });
                if (e.JoinUrl != null) { var u = e.JoinUrl; m.Add(new MenuNode { Label = $"      Join “{Short(e.Title, 36)}”", IconName = "camera-video-symbolic", OnClick = () => a.OpenJoin(u) }); }
                foreach (var l in e.Links.Take(3)) { var url = l.Url; m.Add(new MenuNode { Label = "      " + Short(l.Title, 40), IconName = "text-x-generic-symbolic", OnClick = () => a.OpenLink(url) }); }
                if (e.Links.Count > 3) m.Add(new MenuNode { Label = $"      +{e.Links.Count - 3} more", OnClick = () => a.OpenEvent(ev) });
            }
            if (!list.Any(e => !e.AllDay))
                m.Add(new MenuNode { Label = i == 0 ? (events.Any(e => e.Start.Date == day && !e.AllDay) ? "  No more meetings today" : "  No meetings today") : "  No meetings", Enabled = false });
            m.Add(MenuNode.Sep());
        }
        var cur = events.Where(e => !e.AllDay && e.Start <= now && e.End > now).OrderBy(e => e.Start).FirstOrDefault()
                  ?? events.Where(e => !e.AllDay && e.Start > now && e.Start.Date == now.Date).OrderBy(e => e.Start).FirstOrDefault();
        if (cur?.JoinUrl is { } ju) m.Add(new MenuNode { Label = $"Join “{Short(cur.Title, 28)}”", IconName = "camera-video-symbolic", OnClick = () => a.OpenJoin(ju) });
        m.Add(new MenuNode { Label = "Refresh Now", IconName = "view-refresh-symbolic", OnClick = a.Refresh });
        m.Add(new MenuNode { Label = "Open Calendar Desk", IconName = "x-office-calendar-symbolic", OnClick = a.OpenCalendar });
        m.Add(new MenuNode { Label = error != null ? "⚠︎ " + Short(error, 64) : "Updated " + T(updated.Value), Enabled = false });
        m.Add(MenuNode.Sep());
        Foot(m, a);
        return m;
    }

    static void Foot(List<MenuNode> m, Actions a)
    {
        if (!m.Any(n => n.Label == "Refresh Now")) { m.Add(new MenuNode { Label = "Refresh Now", IconName = "view-refresh-symbolic", OnClick = a.Refresh }); m.Add(new MenuNode { Label = "Open Calendar Desk", IconName = "x-office-calendar-symbolic", OnClick = a.OpenCalendar }); m.Add(MenuNode.Sep()); }
        m.Add(new MenuNode { Label = "Settings & More…", IconName = "emblem-system-symbolic", OnClick = a.Settings });
        m.Add(new MenuNode { Label = "Quit Calendar Desk", OnClick = a.Quit });
    }
}

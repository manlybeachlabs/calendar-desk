using System.Text;

namespace CalendarDesk.Core;

/// <summary>What the tray item shows: tooltip text next to the calendar mark, or, with no meeting left today, no text and the idle symbol.</summary>
public sealed record BarLook(string Text, string Symbol, string? Tooltip, string Spoken = "Calendar Desk");

public enum MenuAction { None, OpenEvent, Join, OpenLink, OpenCalendar, Refresh, SignIn, TurnOnLive, CheckForUpdates, Settings, ReportProblem, Quit }

/// <summary>One row of the tray menu. The same model drives the native Windows context menu and the text the golden files check.</summary>
public sealed class MenuEntry
{
    public string Title { get; init; } = "";
    public bool Separator { get; init; }
    public bool Header { get; init; }
    public bool Enabled { get; init; } = true;
    /// <summary>The row of an event (has the Join pill when <see cref="JoinUrl"/> is set).</summary>
    public bool IsEventRow { get; init; }
    /// <summary>Alternate row: shown instead of the row above while Alt is held.</summary>
    public bool IsAlternate { get; init; }
    public int Indent { get; init; }
    public string Key { get; init; } = "";
    public MenuAction Action { get; init; }
    public Url? JoinUrl { get; init; }
    public Url? Target { get; init; }       // the page or link this row opens
    public string? Tooltip { get; init; }
    public string? Icon { get; init; }
    public bool Live { get; init; }
    public string? Who { get; init; }
    public string? ColorHex { get; init; }
    public string Spoken { get; init; } = "";
}

public sealed record MenuInput
{
    public List<Event> Events { get; init; } = new();
    public DateTimeOffset? LastUpdated { get; init; }
    public string? LastError { get; init; }
    /// <summary>The last read failed for network reasons: with a list shown, the status row says Offline instead of the warning.</summary>
    public bool Offline { get; init; }
    public string? Source { get; init; }
    public bool SetUpPending { get; init; }
    public bool RefusedRefresh { get; init; }
    /// <summary>Height the menu may take, for a short screen; null = uncut.</summary>
    public double? HeightBudget { get; init; }
}

public static class MenuBuilder
{
    public const string DefaultSymbol = "calendar-desk", IdleTooltip = "No more meetings today";

    /// <summary>Umbrella from 05:00 until 19:00, a moon with stars otherwise.</summary>
    public static string IdleSymbol(CoreContext ctx, DateTimeOffset t) => ctx.ToLocal(t).Hour is >= 5 and < 19 ? "beach.umbrella.fill" : "moon.stars.fill";

    public static Event? Current(CoreContext ctx, IEnumerable<Event> events) =>
        events.Where(e => !e.AllDay).FirstOrDefault(e => e.Start <= ctx.Now && e.End > ctx.Now);

    public static Event? Next(CoreContext ctx, IEnumerable<Event> events) =>
        events.Where(e => !e.AllDay).FirstOrDefault(e => e.Start > ctx.Now && ctx.SameDay(e.Start, ctx.Now));

    public static BarLook Look(CoreContext ctx, bool loaded, bool failed, Event? current, Event? next, DateTimeOffset t, bool setUp = false)
    {
        if (!loaded && setUp) return new BarLook("Set up", DefaultSymbol, null, "Calendar Desk. Set up needed");
        if (!loaded) return new BarLook(failed ? "Not connected" : "Loading…", DefaultSymbol, null, "Calendar Desk. " + (failed ? "Not connected" : "Loading"));
        if (current != null)
        {
            int m = Math.Max(1, (int)Math.Ceiling((current.End - t).TotalSeconds / 60));
            return new BarLook(BarText.Fit("▸ ", current.Title, $" · {Formats.Duration(m)} left"), DefaultSymbol, null, $"Calendar Desk. Now: {current.Title}, {Formats.MinutesWord(m)} left");
        }
        if (next != null)
        {
            int m = (int)Math.Ceiling((next.Start - t).TotalSeconds / 60);
            bool soon = m <= 60;
            var when = Formats.Time(ctx, next.Start);
            return new BarLook(BarText.Fit("", next.Title, soon ? $" in {m}m" : $" at {when}"), DefaultSymbol, null,
                $"Calendar Desk. Next: {next.Title}, " + (soon ? $"in {Formats.MinutesWord(m)}" : $"at {when}"));
        }
        return new BarLook("", IdleSymbol(ctx, t), IdleTooltip, "Calendar Desk. No more meetings today");
    }

    public static BarLook Look(CoreContext ctx, MenuInput input) =>
        Look(ctx, input.LastUpdated != null, input.LastError != null, Current(ctx, input.Events), Next(ctx, input.Events), ctx.Now, input.SetUpPending);

    static MenuEntry Sep() => new() { Separator = true };

    static IEnumerable<MenuEntry> RefreshAndOpen() => new[]
    {
        new MenuEntry { Title = "Refresh Now", Key = "r", Action = MenuAction.Refresh, Icon = "arrow.clockwise" },
        new MenuEntry { Title = "Open Calendar Desk", Key = "o", Action = MenuAction.OpenCalendar, Icon = "calendar" },
    };

    static IEnumerable<MenuEntry> StatusAction(string line) => Plain.ActionFor(line) switch
    {
        Plain.Action.SignIn => new[] { new MenuEntry { Title = Plain.SignInItem, Action = MenuAction.SignIn } },
        Plain.Action.TurnOnLive => new[] { new MenuEntry { Title = Plain.TurnOnLiveItem, Action = MenuAction.TurnOnLive } },
        Plain.Action.SetUp => new[] { new MenuEntry { Title = Plain.SetUpItem, Action = MenuAction.SignIn } },
        _ => Array.Empty<MenuEntry>(),
    };

    /// <summary>The end of every menu: Check for Updates…, Settings &amp; More… and Quit, with the three Manly Beach Labs links between them.</summary>
    static IEnumerable<MenuEntry> Footer()
    {
        yield return new MenuEntry { Title = UpdateInfo.MenuItem, Action = MenuAction.CheckForUpdates, Icon = "arrow.triangle.2.circlepath" };
        yield return new MenuEntry { Title = "Settings & More…", Key = ",", Action = MenuAction.Settings, Icon = "gearshape" };
        yield return Sep();
        foreach (var (title, icon, url) in new[]
        {
            ("Visit Manly Beach Labs", "globe", BrandLinks.MenuWebsite),
            ("Follow Manly Beach Labs on X", "person.badge.plus", BrandLinks.MenuX),
            ("View Calendar Desk on GitHub", "chevron.left.forwardslash.chevron.right", BrandLinks.MenuGitHub),
        })
            yield return new MenuEntry { Title = title, Action = MenuAction.OpenLink, Target = url, Tooltip = Utm.LinkTooltip(url), Icon = icon };
        yield return Sep();
        yield return new MenuEntry { Title = "Quit Calendar Desk", Key = "q", Action = MenuAction.Quit, Icon = "power" };
    }

    /// <summary>Windows and Linux: the menu with "Report a Problem…" right after Settings &amp; More… (the Mac menu has its own copy; the shared menu goldens stay as they are).</summary>
    public static List<MenuEntry> WithReportItem(List<MenuEntry> menu)
    {
        int i = menu.FindIndex(e => e.Action == MenuAction.Settings);
        if (i >= 0) menu.Insert(i + 1, new MenuEntry { Title = "Report a Problem…", Action = MenuAction.ReportProblem, Icon = "exclamationmark.bubble" });
        return menu;
    }

    public static List<MenuEntry> Build(CoreContext ctx, CalendarRegistry registry, MenuInput input)
    {
        var m = new List<MenuEntry>();
        if (input.LastUpdated == null)   // nothing loaded yet: explain why and offer a way out
        {
            if (input.SetUpPending)
            {
                m.Add(new MenuEntry { Title = "Set Up Calendar Desk…", Action = MenuAction.SignIn });
                m.Add(Sep()); m.AddRange(RefreshAndOpen()); m.Add(Sep()); m.AddRange(Footer());
                return m;
            }
            var line = input.LastError ?? "Loading…";
            m.Add(new MenuEntry { Title = input.LastError != null ? $"⚠︎ {Formats.Short(input.LastError, 60)}" : line, Enabled = false });
            if (input.LastError != null) m.AddRange(StatusAction(input.LastError));
            m.Add(Sep()); m.AddRange(RefreshAndOpen()); m.Add(Sep()); m.AddRange(Footer());
            return m;
        }

        var now = ctx.Now;
        var days = new[] { now, ctx.FromLocal(ctx.ToLocal(now).AddDays(1)) };
        var lists = new List<List<Event>>();
        for (int i = 0; i < days.Length; i++)
        {
            var day = days[i];
            var dayStart = ctx.StartOfDay(day);
            var dayEvents = input.Events.Where(e => ctx.SameDay(e.Start, day) || (e.AllDay && e.Start <= day && e.End > dayStart) || (i == 0 && !e.AllDay && e.Start <= now && e.End > now));
            var seen = new HashSet<string>();
            lists.Add(dayEvents.Where(e => e.AllDay || e.End > now)   // upcoming (or running) only: finished meetings are hidden
                .OrderBy(e => e.AllDay ? 0 : 1).ThenBy(e => e.Start)
                .Where(e => seen.Add($"{e.Uid}|{e.Start.ToUnixTimeSeconds()}")).ToList());
        }
        var current = Current(ctx, input.Events); var next = Next(ctx, input.Events);
        var shown = MenuFit.Plan(lists, (input.HeightBudget ?? double.MaxValue) - (input.HeightBudget == null ? 0 : FootHeight(input, current ?? next)));

        var ticked = registry.TickedAccounts.Select(a => a.Address).ToList();
        var labels = ticked.Count >= 2 ? AccountLabels.Make(ticked) : new Dictionary<string, string>();

        for (int i = 0; i < days.Length; i++)
        {
            var title = (i == 0 ? "Today" : "Tomorrow") + " · " + Formats.Day(ctx, days[i]);
            m.Add(new MenuEntry { Title = title, Header = true, Enabled = false });
            foreach (var entry in shown.Days[i].Entries)
            {
                var e = entry.Event;
                bool live = !e.AllDay && e.Start <= now && e.End > now;
                var when = e.AllDay ? "All day" : Formats.Range(ctx, e.Start, e.End);
                var spokenWhen = e.AllDay ? "All day" : $"{Formats.Time(ctx, e.Start)} to {Formats.Time(ctx, e.End)}";
                labels.TryGetValue(e.Account, out var who);
                var text = (live ? "▸ " : "") + (who == null ? "" : "● ") + $"{when}  {Formats.Short(e.Title, who == null ? 44 : 34)}" + (who != null ? $"  · {who}" : "");
                var page = registry.AccountPageUrl(e) ?? Links.WeekViewUrl(ctx, null, e.Start);
                var join = registry.AccountJoinUrl(e);
                m.Add(new MenuEntry
                {
                    Title = text, IsEventRow = true, Action = MenuAction.OpenEvent, Target = page, JoinUrl = join, Live = live, Who = who == null ? null : $"  · {who}",
                    Tooltip = e.Location.Length > 0 && e.JoinUrl == null ? e.Location : null,
                    ColorHex = who == null ? null : (e.Origin.CalendarColor ?? "gray"),
                    Spoken = (live ? "Now: " : "") + $"{spokenWhen}, {e.Title}" + (who != null ? $", {e.CalendarName}, {who}" : "") + (e.JoinUrl != null ? ", has a call" : ""),
                });
                if (join != null)   // holding Alt turns the row into its Join action
                    m.Add(new MenuEntry { Title = $"Join “{Formats.Short(e.Title, 36)}”", IsAlternate = true, Action = MenuAction.Join, JoinUrl = join });
                foreach (var l in e.Links.Take(entry.Links))
                    m.Add(new MenuEntry { Title = Formats.Short(l.Title, 46), Action = MenuAction.OpenLink, Target = l.Url, Indent = 2, Tooltip = l.Url.AbsoluteString, Icon = l.Symbol });
                if (e.Links.Count > entry.Links)
                    m.Add(new MenuEntry { Title = $"+{e.Links.Count - entry.Links} more", Action = MenuAction.OpenEvent, Target = page, Indent = 2 });
            }
            if (shown.Days[i].Cut > 0)   // a short screen: the rest of the day is one row that opens that day in the Calendar window
            {
                int n = shown.Days[i].Cut;
                m.Add(new MenuEntry { Title = $"{n} more meetings {(i == 0 ? "today" : "tomorrow")}", Action = MenuAction.OpenEvent, Target = Links.WeekViewUrl(ctx, null, days[i]) });
            }
            else if (!lists[i].Any(e => !e.AllDay))
            {
                bool had = input.Events.Any(e => ctx.SameDay(e.Start, days[i]) && !e.AllDay);   // "No more" only when the day had meetings and they are over
                m.Add(new MenuEntry { Title = i == 0 ? (had ? "  No more meetings today" : "  No meetings today") : "  No meetings", Enabled = false });
            }
            m.Add(Sep());
        }
        if ((current ?? next) is { } ce && registry.AccountJoinUrl(ce) is { } jurl)
            m.Add(new MenuEntry { Title = $"Join “{Formats.Short(ce.Title, 28)}”", Key = "j", Action = MenuAction.Join, JoinUrl = jurl, Icon = "video" });
        m.AddRange(RefreshAndOpen());
        if (input.Offline)
        {
            m.Add(new MenuEntry { Title = Plain.OfflineSince(OfflineStamp(ctx, input.LastUpdated ?? now)), Enabled = false });
        }
        else if (input.LastError is { } err)
        {
            m.Add(new MenuEntry { Title = $"⚠︎ {Formats.Short(err, 64)}", Enabled = false });
            m.AddRange(StatusAction(err));
        }
        else
        {
            var src = input.Source == "ics" ? " · private address" : "";   // live is the normal source: no words for it
            var t = Formats.Time(ctx, input.LastUpdated ?? now);
            m.Add(new MenuEntry { Title = input.RefusedRefresh ? Plain.UpToDate(t) : $"Updated {t}{src}", Enabled = true });
        }
        m.Add(Sep());
        m.AddRange(Footer());
        return m;
    }

    /// <summary>"14:05" today; "Tue 14:05" on another day.</summary>
    public static string OfflineStamp(CoreContext ctx, DateTimeOffset updated) =>
        ctx.SameDay(updated, ctx.Now) ? Formats.Time(ctx, updated)
            : ctx.ToLocal(updated).ToString("ddd", System.Globalization.CultureInfo.InvariantCulture) + " " + Formats.Time(ctx, updated);

    static double FootHeight(MenuInput input, Event? e)
    {
        int items = 1 + 1 + 1 + 1 + 3 + 1 + 1;   // Refresh, Open, Updated (or the error line), Check for Updates, Settings, the three links, Quit
        if (e?.JoinUrl != null) items++;
        if (!input.Offline && input.LastError != null && Plain.ActionFor(input.LastError) != null) items++;
        return items * MenuFit.Item + 3 * MenuFit.Separator + MenuFit.Margin;
    }
}

/// <summary>What the event part of the menu lists when the screen is short. The foot is never cut. Order of giving way: the documents of
/// every meeting after the first, then the last meetings of tomorrow, then the last of today.</summary>
public static class MenuFit
{
    public const double Item = 22, EventRow = 28, Header = 22, Separator = 10, Margin = 12;
    public sealed class Entry { public Event Event = null!; public int Links; }
    public sealed class Day { public List<Entry> Entries = new(); public int Cut; }
    public sealed class PlanResult { public List<Day> Days = new(); }

    static double Height(PlanResult plan, List<bool> noMeetings)
    {
        double h = 0;
        for (int i = 0; i < plan.Days.Count; i++)
        {
            var d = plan.Days[i];
            h += Header + Separator;
            foreach (var e in d.Entries) h += EventRow + e.Links * Item + (e.Event.Links.Count > e.Links ? Item : 0);
            if (d.Cut > 0 || (d.Entries.Count == 0 && noMeetings[i])) h += Item;
        }
        return h;
    }

    public static PlanResult Plan(List<List<Event>> lists, double budget)
    {
        var plan = new PlanResult { Days = lists.Select(l => new Day { Entries = l.Select(e => new Entry { Event = e, Links = Math.Min(3, e.Links.Count) }).ToList() }).ToList() };
        var empty = lists.Select(l => !l.Any(e => !e.AllDay)).ToList();
        bool Fits() => Height(plan, empty) <= budget;
        if (Fits()) return plan;
        bool first = true; var order = new List<(int, int)>();
        for (int d = 0; d < plan.Days.Count; d++)
            for (int k = 0; k < plan.Days[d].Entries.Count; k++) { if (first) first = false; else order.Add((d, k)); }
        order.Reverse();
        foreach (var (d, k) in order) if (!Fits()) plan.Days[d].Entries[k].Links = 0;
        foreach (var d in new[] { 1, 0 })
            while (!Fits() && plan.Days[d].Entries.Count > 0) { plan.Days[d].Entries.RemoveAt(plan.Days[d].Entries.Count - 1); plan.Days[d].Cut++; }
        return plan;
    }
}

/// <summary>The text form of a menu: what the golden files hold (TITLE, ICON, one line per row, SPOKEN).</summary>
public static class MenuText
{
    public static List<string> Render(BarLook look, List<MenuEntry> entries)
    {
        var o = new List<string> { "TITLE:" + (look.Text.Length == 0 ? "" : " " + look.Text), "ICON:" + look.Symbol };
        if (look.Tooltip != null) o.Add("TOOLTIP:" + look.Tooltip);
        foreach (var m in entries)
        {
            if (m.Separator) { o.Add("  ------"); continue; }
            if (m.IsAlternate) { o.Add($"  ALT: {m.Title}   [⌥]"); continue; }
            var key = m.Key.Length == 0 ? "" : $"   [⌘{m.Key}]";
            var join = m.IsEventRow && m.JoinUrl != null ? "   [Join button]" : "";
            o.Add("  " + new string(' ', m.Indent) + m.Title + key + join);
        }
        o.Add("SPOKEN:" + look.Spoken);
        return o;
    }
}

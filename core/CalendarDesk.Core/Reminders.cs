using System.Globalization;
using System.Text;
using System.Text.Json.Nodes;

namespace CalendarDesk.Core;

// The reminder planner: pure (no windows, no timers, no clock of its own). ReminderEngine.Evaluate is given the time, the events, the
// settings and the situation (display asleep, microphone) and answers what is on screen at that moment: the notice rows, the tray
// signal, the full-screen card, a sound, and the next moment something changes. The engine keeps only what the rules need to remember
// (what was already shown, snoozes); what the person acted on is persisted by ReminderStateStore for 24 hours.

/// <summary>What the person acted on, kept 24 h in reminders-state.json.</summary>
public sealed class ReminderState
{
    public Dictionary<string, double> Acted { get; set; } = new();        // meeting key -> when Join, Dismiss or Open Event was used
    public Dictionary<string, double> BarStopped { get; set; } = new();   // meeting key -> when a click on the tray icon stopped its signal

    public void Prune(DateTimeOffset t)
    {
        var cut = t.ToUnixTimeMilliseconds() / 1000.0 - 24 * 3600;
        Acted = Acted.Where(x => x.Value > cut).ToDictionary(x => x.Key, x => x.Value);
        BarStopped = BarStopped.Where(x => x.Value > cut).ToDictionary(x => x.Key, x => x.Value);
    }
}

public static class ReminderStateStore
{
    public static string File(CoreContext ctx) => Path.Combine(ctx.ConfigDir, "reminders-state.json");

    public static ReminderState Load(CoreContext ctx)
    {
        try
        {
            if (JsonNode.Parse(System.IO.File.ReadAllText(File(ctx))) is not JsonObject o) return new ReminderState();
            Dictionary<string, double> Map(string k) => o[k] is JsonObject m
                ? m.Where(x => x.Value is JsonValue v && v.TryGetValue<double>(out _)).ToDictionary(x => x.Key, x => x.Value!.GetValue<double>())
                : new();
            return new ReminderState { Acted = Map("acted"), BarStopped = Map("barStopped") };
        }
        catch (Exception e) when (e is IOException or System.Text.Json.JsonException or InvalidOperationException) { return new ReminderState(); }
    }

    public static void Save(CoreContext ctx, ReminderState s)
    {
        JsonObject Map(Dictionary<string, double> d) { var o = new JsonObject(); foreach (var (k, v) in d.OrderBy(x => x.Key, StringComparer.Ordinal)) o[k] = v; return o; }
        var root = new JsonObject { ["acted"] = Map(s.Acted), ["barStopped"] = Map(s.BarStopped) };
        PrivateFile.Write(ctx, File(ctx), root.ToJsonString());
    }
}

/// <summary>Reminder settings (reminders.json in the settings folder). A missing or damaged file, or a value that makes no sense, means the default.</summary>
public sealed record ReminderSettings
{
    /// <summary>Minutes before the start; null = Off. 0 = "When it starts".</summary>
    public int? LeadMinutes { get; init; } = 2;
    public bool AnimateBar { get; init; } = true;
    /// <summary>On by default. Only a choice the person made counts (<c>CoverChosen</c>).</summary>
    public bool CoverScreen { get; init; } = true;
    public bool CoverChosen { get; init; }
    public bool NotWhileMicInUse { get; init; } = true;
    public string Sound { get; init; } = "No sound";
    /// <summary>The join shortcut in its stored form (<c>ctrl+alt+j</c>) or "off" (docs/spec-join-shortcut.md).</summary>
    public string JoinShortcut { get; init; } = CalendarDesk.Core.JoinShortcut.Default;
    /// <summary>Only a choice the person made is written to the file (so the file stays the same until then, and the default can differ per system).</summary>
    public bool JoinShortcutChosen { get; init; }
    public ReminderSettings WithShortcut(string stored) => this with { JoinShortcut = CalendarDesk.Core.JoinShortcut.Normalize(stored), JoinShortcutChosen = true };

    public static readonly (string Title, int? Minutes)[] LeadChoices =
        { ("Off", null), ("When it starts", 0), ("1 minute before", 1), ("2 minutes before", 2), ("5 minutes before", 5), ("10 minutes before", 10) };
    public static readonly string[] Sounds = { "No sound", "Glass", "Ping", "Tink" };
    public string? SoundName => Sound == "No sound" ? null : Sound;

    public string Summary =>
        $"lead={(LeadMinutes?.ToString(CultureInfo.InvariantCulture) ?? "off")} animate={(AnimateBar ? "on" : "off")} cover={(CoverScreen ? "on" : "off")} mic={(NotWhileMicInUse ? "on" : "off")} sound={Sound}";
}

public static class ReminderSettingsStore
{
    public static string File(CoreContext ctx) => Path.Combine(ctx.ConfigDir, "reminders.json");

    public static ReminderSettings Load(CoreContext ctx)
    {
        var s = new ReminderSettings();
        try
        {
            if (JsonNode.Parse(System.IO.File.ReadAllText(File(ctx))) is not JsonObject o) return s;
            if (o["remindMinutes"] is JsonValue m && m.TryGetValue<int>(out var mi) && (mi == -1 || mi is 0 or 1 or 2 or 5 or 10)) s = s with { LeadMinutes = mi == -1 ? null : mi };
            if (o["animateMenuBar"] is JsonValue a && a.TryGetValue<bool>(out var ab)) s = s with { AnimateBar = ab };
            if (o["coverScreenChosen"] is JsonValue cc && cc.TryGetValue<bool>(out var chosen) && chosen && o["coverScreen"] is JsonValue c && c.TryGetValue<bool>(out var cb))
                s = s with { CoverScreen = cb, CoverChosen = true };
            if (o["notWhileMicInUse"] is JsonValue n && n.TryGetValue<bool>(out var nb)) s = s with { NotWhileMicInUse = nb };
            if (o["sound"] is JsonValue sv && sv.TryGetValue<string>(out var sn) && ReminderSettings.Sounds.Contains(sn)) s = s with { Sound = sn };
            if (o["joinShortcut"] is JsonValue js && js.TryGetValue<string>(out var jsv)) s = s.WithShortcut(jsv);
        }
        catch (Exception e) when (e is IOException or System.Text.Json.JsonException or InvalidOperationException) { }
        return s;
    }

    /// <summary>Written in the Mac app's layout (sorted keys, "key" : value) so a settings folder is readable by every platform.</summary>
    public static void Save(CoreContext ctx, ReminderSettings s)
    {
        static string B(bool b) => b ? "true" : "false";
        var sb = new StringBuilder();
        sb.Append("{\n");
        sb.Append($"  \"animateMenuBar\" : {B(s.AnimateBar)},\n");
        sb.Append($"  \"coverScreen\" : {B(s.CoverScreen)},\n");
        sb.Append($"  \"coverScreenChosen\" : {B(s.CoverChosen)},\n");
        if (s.JoinShortcutChosen) sb.Append("  \"joinShortcut\" : \"").Append(JoinShortcut.Normalize(s.JoinShortcut)).Append("\",\n");
        sb.Append($"  \"notWhileMicInUse\" : {B(s.NotWhileMicInUse)},\n");
        sb.Append($"  \"remindMinutes\" : {(s.LeadMinutes ?? -1).ToString(CultureInfo.InvariantCulture)},\n");
        sb.Append("  \"sound\" : \"").Append(s.Sound.Replace("\\", "\\\\").Replace("\"", "\\\"")).Append("\"\n");
        sb.Append('}');
        PrivateFile.Write(ctx, File(ctx), sb.ToString());
    }
}

/// <summary>One meeting row of the notice or the card.</summary>
public sealed record ReminderRow(string Key, string Title, string TimeText, string Calendar, string Account, string? ColorHex, string? Service, string Pill, bool Urgent)
{
    public string Detail => string.Join(" · ", new[] { TimeText, Calendar, Account }.Where(x => x.Length > 0));
}

public enum BarSignal { None, Glow, NowBreathing, NowSteady }

public static class BarSignalNames
{
    public static string Name(this BarSignal s) => s switch { BarSignal.Glow => "glow", BarSignal.NowBreathing => "nowBreathing", BarSignal.NowSteady => "nowSteady", _ => "none" };
}

public sealed record FullCard(List<ReminderRow> Rows, int More, bool CanSnooze);

/// <summary>Something that became visible at this evaluation, with the mark that scheduled it.</summary>
public sealed record ReminderShown(string Kind, string Key, string Title, DateTimeOffset Scheduled, string Why);

public sealed record ReminderEnv { public bool DisplayAsleep { get; init; } public bool MicInUse { get; init; } }

public sealed class ReminderOutput
{
    public List<ReminderRow> Notice = new();          // at most 3
    public int NoticeMore;
    public List<string> NoticeKeys = new();           // every key in the notice, also the ones behind "+N more" (Dismiss All)
    public BarSignal Signal = BarSignal.None;
    public List<string> SignalKeys = new();
    public string? BarTitle;                          // null: the usual title
    public string? BarSpoken;
    public DateTimeOffset? BreatheUntil;              // the tray signal breathes until then, then stays steady
    public FullCard? Full;
    public string? Sound;
    public List<ReminderShown> Shown = new();
    public List<string> Why = new();
    public (DateTimeOffset Date, string What)? Next;
}

public enum FullScreenActionKind { Join, Dismiss, Snooze, Settings, Ignored }
public readonly record struct FullScreenAction(FullScreenActionKind Kind, int Index = 0)
{
    public static readonly FullScreenAction Ignored = new(FullScreenActionKind.Ignored);
}

public static class ReminderKeys
{
    public const double KeyGuard = 0.6;

    /// <summary>The key table of the full-screen card. <paramref name="key"/>: "return", "esc", "s", ",", "2", "3". Keys are ignored for the first 0.6 s.</summary>
    public static FullScreenAction Action(string key, int rows, bool canSnooze, double sinceShown)
    {
        if (sinceShown < KeyGuard) return FullScreenAction.Ignored;
        return key switch
        {
            "return" => rows >= 1 ? new(FullScreenActionKind.Join, 0) : FullScreenAction.Ignored,
            "2" => rows >= 2 ? new(FullScreenActionKind.Join, 1) : FullScreenAction.Ignored,
            "3" => rows >= 3 ? new(FullScreenActionKind.Join, 2) : FullScreenAction.Ignored,
            "esc" => new(FullScreenActionKind.Dismiss),
            "s" => canSnooze ? new(FullScreenActionKind.Snooze) : FullScreenAction.Ignored,
            "," => new(FullScreenActionKind.Settings),
            _ => FullScreenAction.Ignored,
        };
    }
}

public static class ReminderLog
{
    /// <summary>A short hash of the meeting key (the log never has the title).</summary>
    public static string Hash(string key)
    {
        ulong h = 0xcbf29ce484222325;
        foreach (var b in Encoding.UTF8.GetBytes(key)) h = (h ^ b) * 0x100000001b3;
        return ((uint)((h >> 16) ^ h)).ToString("x8");
    }

    public static string Line(string kind, string key, DateTimeOffset mark, DateTimeOffset shown)
    {
        static string F(DateTimeOffset t) => t.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture);
        return $"reminder {kind} {Hash(key)} mark={F(mark)} shown={F(shown)} late={(shown - mark).TotalSeconds.ToString("F1", CultureInfo.InvariantCulture)}s";
    }
}

public sealed class ReminderEngine
{
    public static readonly TimeSpan NoticeLinger = TimeSpan.FromSeconds(600);      // the notice and the card close 10 min after the start
    public static readonly TimeSpan BarLinger = TimeSpan.FromSeconds(300);         // the signal stops 5 min after the start
    public static readonly TimeSpan BarBreathing = TimeSpan.FromSeconds(60);       // the red signal breathes for 60 s, then steady
    public static readonly TimeSpan FullScreenLate = TimeSpan.FromSeconds(120);    // after a wake or a launch the card shows only within 2 min of the start
    public static readonly TimeSpan SnoozeLength = TimeSpan.FromSeconds(60);

    enum Decision { Full, Notice }

    readonly CoreContext _ctx;
    readonly CalendarRegistry _registry;
    public ReminderState State { get; private set; }
    bool _stateChanged;
    Dictionary<string, Event> _meetings = new();
    HashSet<string> _noticeSeen = new();
    Dictionary<string, string> _forcedNotice = new();
    Dictionary<string, Decision> _decided = new();
    HashSet<string> _soundDone = new();
    Dictionary<string, DateTimeOffset> _snoozeUntil = new();
    HashSet<string> _snoozeUsed = new();
    HashSet<string> _shownGlow = new(), _shownRed = new(), _shownFull = new();
    Dictionary<string, string> _prevNotice = new(), _prevFull = new();
    List<string> _lastSignalKeys = new();
    bool _wasHeld;
    public DateTimeOffset? FullShownAt { get; private set; }
    public ReminderOutput LastOutput { get; private set; } = new();

    public ReminderEngine(CoreContext ctx, CalendarRegistry registry, ReminderState? state = null)
    { _ctx = ctx; _registry = registry; State = state ?? new ReminderState(); }

    public Event? Event(string key) => _meetings.GetValueOrDefault(key);
    public bool TakeStateChanged() { var c = _stateChanged; _stateChanged = false; return c; }

    static DateTimeOffset SnoozeOf(Dictionary<string, DateTimeOffset> d, string k) => d.TryGetValue(k, out var v) ? v : DateTimeOffset.MinValue;

    public ReminderOutput Evaluate(DateTimeOffset t, IEnumerable<Event> events, ReminderSettings settings, ReminderEnv env)
    {
        var o = new ReminderOutput();
        State.Prune(t);
        var byKey = new Dictionary<string, Event>();
        foreach (var e in events) if (e.Remindable && e.Start < t.AddSeconds(86400)) byKey[e.MeetingKey] = e;
        _meetings = byKey;
        var keys = byKey.Keys.ToHashSet();
        _noticeSeen.IntersectWith(keys);
        _forcedNotice = _forcedNotice.Where(x => keys.Contains(x.Key)).ToDictionary(x => x.Key, x => x.Value);
        _decided = _decided.Where(x => keys.Contains(x.Key)).ToDictionary(x => x.Key, x => x.Value);
        _snoozeUntil = _snoozeUntil.Where(x => keys.Contains(x.Key)).ToDictionary(x => x.Key, x => x.Value);
        _snoozeUsed.IntersectWith(keys); _shownGlow.IntersectWith(keys); _shownRed.IntersectWith(keys); _shownFull.IntersectWith(keys); _soundDone.IntersectWith(keys);

        var sorted = byKey.Values.OrderBy(e => e.Start).ThenBy(e => e.Title, StringComparer.Ordinal).ToList();
        DateTimeOffset EndOf(Event e) => e.End > e.Start ? e.End : e.Start + NoticeLinger;
        bool Over(Event e) => t >= (e.Start + NoticeLinger < EndOf(e) ? e.Start + NoticeLinger : EndOf(e));
        var live = sorted.Where(e => !State.Acted.ContainsKey(e.MeetingKey) && !Over(e)).ToList();

        // after a wake or an unlock the 2-minute rule applies again to a card that was up or due
        if (_wasHeld && !env.DisplayAsleep)
            foreach (var e in live.Where(e => _decided.GetValueOrDefault(e.MeetingKey) == Decision.Full && _decided.ContainsKey(e.MeetingKey) && t - e.Start >= FullScreenLate))
            {
                _decided[e.MeetingKey] = Decision.Notice; _forcedNotice[e.MeetingKey] = "after wake or unlock, started over 2 min ago";
                o.Why.Add($"no full screen for {e.Title} after wake or unlock: started {(int)((t - e.Start).TotalSeconds / 60)} min ago (over 2)");
            }
        _wasHeld = env.DisplayAsleep;

        // full-screen decision, once per meeting, at the first look at or after the start
        foreach (var e in live.Where(e => e.Start <= t && !_decided.ContainsKey(e.MeetingKey)))
        {
            var k = e.MeetingKey;
            if (!settings.CoverScreen) { _decided[k] = Decision.Notice; continue; }
            if (env.DisplayAsleep) continue;   // held until wake or unlock
            if (t - e.Start >= FullScreenLate) { _decided[k] = Decision.Notice; o.Why.Add($"no full screen for {e.Title}: started {(int)((t - e.Start).TotalSeconds / 60)} min ago (over 2)"); continue; }
            if (settings.NotWhileMicInUse && env.MicInUse) { _decided[k] = Decision.Notice; _forcedNotice[k] = "microphone in use"; o.Why.Add($"microphone in use: notice instead of full screen for {e.Title}"); continue; }
            _decided[k] = Decision.Full;
        }

        // full-screen card: up to 3, the rest go to the notice
        var fullLive = live.Where(e => _decided.TryGetValue(e.MeetingKey, out var d) && d == Decision.Full && SnoozeOf(_snoozeUntil, e.MeetingKey) <= t).ToList();
        if (env.DisplayAsleep) fullLive.Clear();
        if (!settings.CoverScreen) fullLive.Clear();
        if (fullLive.Count > 3)
            foreach (var e in fullLive.Skip(3)) { _decided[e.MeetingKey] = Decision.Notice; _forcedNotice[e.MeetingKey] = "beyond the card's three"; }
        var cardEvents = fullLive.Take(3).ToList();
        // the ones beyond the three wait in the notice while the card is up: the card keeps counting them at every look, but only those
        // of its own minutes (the same alert, REQ-REM-33)
        static long Minute(DateTimeOffset d) => (long)Math.Floor(d.ToUnixTimeMilliseconds() / 60000.0);
        var cardMinutes = cardEvents.Select(e => Minute(e.Start)).ToHashSet();
        int beyond = live.Count(e => cardMinutes.Contains(Minute(e.Start)) && _forcedNotice.TryGetValue(e.MeetingKey, out var why) && why == "beyond the card's three" && SnoozeOf(_snoozeUntil, e.MeetingKey) <= t);
        if (cardEvents.Count > 0)
        {
            var rows = cardEvents.Select(e => Row(e, t)).ToList();
            o.Full = new FullCard(rows, beyond, cardEvents.All(e => !_snoozeUsed.Contains(e.MeetingKey)));
            if (FullShownAt == null || !cardEvents.Any(e => _prevFull.ContainsKey(e.MeetingKey))) FullShownAt = t;   // a new card (another minute): the key guard starts again
        }
        else FullShownAt = null;
        var cardKeys = cardEvents.Select(e => e.MeetingKey).ToHashSet();
        foreach (var e in cardEvents.Where(e => _shownFull.Add(e.MeetingKey)))
            o.Shown.Add(new ReminderShown("full", e.MeetingKey, e.Title,
                Max(e.Start, _snoozeUntil.TryGetValue(e.MeetingKey, out var su) ? su : e.Start),
                _snoozeUsed.Contains(e.MeetingKey) ? "snooze ended" : ((t - e.Start).TotalSeconds < 1.5 ? "minute 0" : $"after wake or launch, started {(int)(t - e.Start).TotalSeconds} s ago")));

        // notice
        var rowsAll = new List<Event>();
        foreach (var e in live)
        {
            var k = e.MeetingKey;
            bool inLead = settings.LeadMinutes is { } lm && t >= e.Start.AddSeconds(-lm * 60.0);
            bool stays = settings.LeadMinutes != null && _noticeSeen.Contains(k);
            if (!(inLead || stays || _forcedNotice.ContainsKey(k))) continue;
            if (cardKeys.Contains(k)) continue;
            if (SnoozeOf(_snoozeUntil, k) > t) continue;
            rowsAll.Add(e);
        }
        if (env.DisplayAsleep || o.Full != null) rowsAll.Clear();   // held, or the card is up (one reminder at a time)
        o.NoticeKeys = rowsAll.Select(e => e.MeetingKey).ToList();
        o.Notice = rowsAll.Take(3).Select(e => Row(e, t)).ToList();
        o.NoticeMore = Math.Max(0, rowsAll.Count - 3);
        var newlyShown = new List<Event>();
        foreach (var e in rowsAll.Where(e => !_noticeSeen.Contains(e.MeetingKey))) { _noticeSeen.Add(e.MeetingKey); newlyShown.Add(e); }
        foreach (var e in newlyShown)
        {
            var sched = settings.LeadMinutes is { } l ? e.Start.AddSeconds(-l * 60.0) : e.Start;
            var late = (t - sched).TotalSeconds;
            var why = _forcedNotice.TryGetValue(e.MeetingKey, out var fw) ? fw
                : (late < 1.5 ? "lead mark" : (e.Start <= t ? $"after wake or launch, started {(int)((t - e.Start).TotalSeconds / 60)} min ago" : "after wake or launch, lead mark passed"));
            o.Shown.Add(new ReminderShown("notice", e.MeetingKey, e.Title, _forcedNotice.ContainsKey(e.MeetingKey) ? e.Start : sched, why));
        }
        if (settings.SoundName is { } sn)
            if (newlyShown.Where(e => _soundDone.Add(e.MeetingKey)).Any()) o.Sound = sn;

        // tray signal: glow at minute 1, red at minute 0
        if (settings.AnimateBar)
        {
            var glow = new List<Event>(); var red = new List<Event>();
            foreach (var e in live.Where(e => !State.BarStopped.ContainsKey(e.MeetingKey) && SnoozeOf(_snoozeUntil, e.MeetingKey) <= t))   // a snoozed meeting is quiet everywhere until its card comes back
            {
                if (t >= e.Start.AddSeconds(-60) && t < e.Start) glow.Add(e);
                else if (t >= e.Start && t < e.Start + BarLinger) red.Add(e);
            }
            var group = red.Count == 0 ? glow : red;
            if (group.Count > 0)
            {
                var first = group[0];
                o.SignalKeys = group.Select(e => e.MeetingKey).ToList();
                bool breathing = red.Any(e => t < e.Start + BarBreathing);
                o.Signal = red.Count == 0 ? BarSignal.Glow : (breathing ? BarSignal.NowBreathing : BarSignal.NowSteady);
                o.BreatheUntil = breathing ? red.Select(e => e.Start + BarBreathing).Max() : null;
                var plus = group.Count > 1 ? $" +{group.Count - 1}" : "";
                o.BarTitle = BarText.Fit("", first.Title, plus + (red.Count == 0 ? " in 1m" : " · now"));
                o.BarSpoken = "Calendar Desk. " + first.Title + (group.Count > 1 ? $" and {group.Count - 1} more, " : ", ") + (red.Count == 0 ? "starting in 1 minute" : "starting now");
                if (red.Count == 0)
                    foreach (var e in glow.Where(e => _shownGlow.Add(e.MeetingKey)))
                        o.Shown.Add(new ReminderShown("glow", e.MeetingKey, e.Title, e.Start.AddSeconds(-60), "minute 1"));
                foreach (var e in red.Where(e => _shownRed.Add(e.MeetingKey)))
                    o.Shown.Add(new ReminderShown("red", e.MeetingKey, e.Title, e.Start, "minute 0"));
            }
        }
        _lastSignalKeys = o.SignalKeys;

        // reasons: what appeared and what went away since the last look
        foreach (var s in o.Shown) o.Why.Add($"{s.Kind} shown: {s.Title} ({s.Why})");
        var nowNotice = new Dictionary<string, string>();
        foreach (var k in o.NoticeKeys) if (byKey.TryGetValue(k, out var ev) && !nowNotice.ContainsKey(k)) nowNotice[k] = ev.Title;
        foreach (var (k, title) in _prevNotice.OrderBy(x => x.Value, StringComparer.Ordinal).ThenBy(x => x.Key, StringComparer.Ordinal).ToList())
            if (!nowNotice.ContainsKey(k)) o.Why.Add($"notice row closed: {title} ({CloseReason(k, byKey, t, settings, cardKeys, env)})");
        var nowFull = new Dictionary<string, string>();
        foreach (var e in cardEvents) nowFull.TryAdd(e.MeetingKey, e.Title);
        foreach (var (k, title) in _prevFull.OrderBy(x => x.Value, StringComparer.Ordinal).ThenBy(x => x.Key, StringComparer.Ordinal).ToList())
            if (!nowFull.ContainsKey(k)) o.Why.Add($"full screen closed: {title} ({CloseReason(k, byKey, t, settings, cardKeys, env)})");
        _prevNotice = nowNotice; _prevFull = nowFull;

        o.Next = NextMark(t, live, settings);
        LastOutput = o;
        return o;
    }

    static DateTimeOffset Max(DateTimeOffset a, DateTimeOffset b) => a > b ? a : b;

    string CloseReason(string k, Dictionary<string, Event> byKey, DateTimeOffset t, ReminderSettings settings, HashSet<string> full, ReminderEnv env)
    {
        if (!byKey.TryGetValue(k, out var e)) return "gone from the calendar: cancelled, moved, declined or unticked";
        if (State.Acted.ContainsKey(k)) return "acted on";
        if (t >= e.Start + NoticeLinger || (t >= e.End && e.End > e.Start)) return "10 minutes after the start";
        if (full.Count > 0) return "full screen shows";
        if (SnoozeOf(_snoozeUntil, k) > t) return "snoozed";
        if (env.DisplayAsleep) return "display asleep: held";
        if (settings.LeadMinutes == null && !_forcedNotice.ContainsKey(k)) return "Remind me is Off";
        if (_forcedNotice.TryGetValue(k, out var f)) return $"moved to the notice: {f}";
        return "other";
    }

    ReminderRow Row(Event e, DateTimeOffset t)
    {
        var delta = (e.Start - t).TotalSeconds;
        string pill; bool urgent = false;
        if (delta > 0) pill = $"in {(int)Math.Ceiling(delta / 60)} min";
        else if (-delta < 60) { pill = "now"; urgent = true; }
        else pill = $"started {(int)(-delta / 60)} min ago";
        var time = $"{Formats.Time(_ctx, e.Start)} – {Formats.Time(_ctx, e.End)}";
        var join = _registry.AccountJoinUrl(e);
        return new ReminderRow(e.MeetingKey, e.Title, time, e.CalendarName, e.Account, e.Origin.CalendarColor, join == null ? null : Links.CallServiceName(join), pill, urgent);
    }

    /// <summary>The moments something can change: lead time, minute 1, the start, every minute while a notice may be open, +5 and +10 minutes,
    /// the end of a snooze, and the two extra reads (60 s before the lead mark; 45 s before the start when the signal or full screen is on).</summary>
    public List<(DateTimeOffset At, string What)> Marks(IEnumerable<Event> live, ReminderSettings settings)
    {
        var m = new List<(DateTimeOffset, string)>();
        foreach (var e in live)
        {
            var s = e.Start; var k = e.MeetingKey;
            if (settings.LeadMinutes is { } lead)
            {
                var l = s.AddSeconds(-lead * 60.0);
                m.Add((l, "lead")); m.Add((l.AddSeconds(-60), "read"));
                for (var c = l.AddSeconds(60); c < s; c = c.AddSeconds(60)) m.Add((c, "countdown"));
            }
            if (settings.AnimateBar) m.Add((s.AddSeconds(-60), "minute 1"));
            m.Add((s, "start"));
            if (settings.AnimateBar || settings.CoverScreen) m.Add((s.AddSeconds(-45), "read"));
            for (int j = 1; j <= 10; j++) m.Add((s.AddSeconds(j * 60.0), j == 1 ? "started 1 min" : "countdown"));
            if (settings.AnimateBar) m.Add((s + BarLinger, "bar stops"));
            m.Add((s + NoticeLinger, "close"));
            if (e.End > e.Start && e.End < s + NoticeLinger) m.Add((e.End, "close"));
            if (_snoozeUntil.TryGetValue(k, out var u)) m.Add((u, "snooze ends"));
        }
        return m;
    }

    (DateTimeOffset, string)? NextMark(DateTimeOffset t, IEnumerable<Event> live, ReminderSettings settings)
    {
        var after = Marks(live, settings).Where(x => x.At > t).ToList();
        if (after.Count == 0) return null;
        var best = after[0];
        foreach (var x in after) if (x.At < best.At) best = x;   // the first of equal times wins
        return (best.At, best.What);
    }

    /// <summary>Times of the extra reads of the meetings not yet acted on, for the caller to ask its refresh gate.</summary>
    public List<DateTimeOffset> ReadTimes(ReminderSettings settings)
    {
        var live = _meetings.Values.Where(e => !State.Acted.ContainsKey(e.MeetingKey));
        return Marks(live, settings).Where(x => x.What == "read").Select(x => x.At).OrderBy(x => x).ToList();
    }

    // ---- Actions (the person clicked or pressed a key) ----

    void MarkActed(IEnumerable<string> keys, DateTimeOffset t)
    {
        bool any = false;
        foreach (var k in keys) { State.Acted[k] = t.ToUnixTimeMilliseconds() / 1000.0; any = true; }
        if (any) _stateChanged = true;
    }

    /// <summary>Join or Open Event in the notice, Dismiss on a row, Dismiss All, Dismiss on the card: every reminder for the meeting ends.</summary>
    public void Acted(IEnumerable<string> keys, DateTimeOffset t) => MarkActed(keys, t);

    /// <summary>Meetings that start in the same minute are one alert: the card's meetings and every other meeting of the same minute (also the
    /// ones beyond the card's three, which wait in the notice). The card's Dismiss, Join and Snooze apply to all of them, on every surface.</summary>
    public List<string> AlertKeys(IEnumerable<string> cardKeys)
    {
        static long Minute(DateTimeOffset d) => (long)Math.Floor(d.ToUnixTimeMilliseconds() / 60000.0);
        var card = cardKeys.ToList();
        var minutes = card.Where(_meetings.ContainsKey).Select(k => Minute(_meetings[k].Start)).ToHashSet();
        var same = _meetings.Values.Where(e => minutes.Contains(Minute(e.Start)) && !State.Acted.ContainsKey(e.MeetingKey))
            .OrderBy(e => e.Start).ThenBy(e => e.Title, StringComparer.Ordinal).Select(e => e.MeetingKey);
        return card.Concat(same.Where(k => !card.Contains(k))).ToList();
    }

    /// <summary>Dismiss (All) on the card: every meeting of the alert ends everywhere (card, notice, tray), also after a relaunch.</summary>
    public void DismissCard(IEnumerable<string> cardKeys, DateTimeOffset t) => MarkActed(AlertKeys(cardKeys), t);

    /// <summary>Join on the card: the clicked meeting opens and the whole alert ends everywhere (the other meetings of that minute too).</summary>
    public void JoinedFromCard(string key, IEnumerable<string> cardKeys, DateTimeOffset t) => MarkActed(AlertKeys(cardKeys), t);

    /// <summary>The join shortcut (REQ-KEY-03): the whole alert ends. With a card showing, the card's alert; else the alert of the meeting
    /// (the meeting and every other meeting that starts in the same minute).</summary>
    public void JoinedByShortcut(string key, IEnumerable<string> cardKeys, DateTimeOffset t)
    {
        var card = cardKeys.ToList();
        MarkActed(AlertKeys(card.Count > 0 ? card : new List<string> { key }), t);
    }

    /// <summary>Settings or a link on the card: the card closes and its meetings are in the corner notice (not acted on: Join is still there).</summary>
    public void FullToNotice(IEnumerable<string> keys)
    {
        foreach (var k in keys) { _decided[k] = Decision.Notice; _forcedNotice[k] = "Settings or a link on the full screen"; _noticeSeen.Add(k); _soundDone.Add(k); }
    }

    /// <summary>Snooze: the card closes and comes back once, 60 s later, without Snooze.</summary>
    public void Snooze(IEnumerable<string> keys, DateTimeOffset t)
    {
        foreach (var k in AlertKeys(keys)) { _snoozeUntil[k] = t + SnoozeLength; _snoozeUsed.Add(k); _shownFull.Remove(k); }
    }

    /// <summary>A click on the tray icon: the signal stops for the signalled meetings, for good (also the red of minute 0).</summary>
    public void ClickedBar(DateTimeOffset t)
    {
        foreach (var k in _lastSignalKeys) State.BarStopped[k] = t.ToUnixTimeMilliseconds() / 1000.0;
        if (_lastSignalKeys.Count > 0) _stateChanged = true;
        _lastSignalKeys = new();
    }
}

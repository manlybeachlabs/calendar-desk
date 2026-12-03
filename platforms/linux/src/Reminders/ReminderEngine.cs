namespace CalendarDesk.Linux;

/// <summary>
/// Placeholder reminder planner so the Linux UI can be built and tried with fake data. The real planner (lead times, snooze once,
/// dismiss, after sleep) lives in the shared CalendarDesk.Core; this class is replaced by an adapter over it.
/// </summary>
public sealed class ReminderEngine
{
    readonly Func<DateTime> _now; readonly Func<AppSettings> _settings;
    IReadOnlyList<Meeting> _events = new List<Meeting>();
    readonly HashSet<string> _noticed = new(), _dismissed = new(), _covered = new(), _snoozedOnce = new();
    readonly Dictionary<string, DateTime> _snoozeUntil = new();
    bool _signalClicked; string? _signalKey;

    public event Action<Meeting, bool>? ShowNotice;          // meeting, canSnooze
    public event Action<IReadOnlyList<Meeting>, bool>? ShowCover;   // meetings starting now, canSnooze
    public event Action<int?>? Signal;                       // minute (1 or 0) while the tray signal runs, null when it stops
    public event Action<string>? Withdraw;                   // close the notice of this meeting

    public ReminderEngine(Func<DateTime> now, Func<AppSettings> settings) { _now = now; _settings = settings; }
    public static string Key(Meeting m) => m.Uid + "|" + m.Start.Ticks;
    public void Update(IReadOnlyList<Meeting> events) { _events = events; }

    public void Dismiss(string key) { _dismissed.Add(key); Withdraw?.Invoke(key); }
    public void Snooze(string key)
    {
        if (!_snoozedOnce.Add(key)) { Dismiss(key); return; }   // once per meeting
        _snoozeUntil[key] = _now().AddSeconds(60);
        _dismissed.Add(key); Withdraw?.Invoke(key);
    }
    public bool CanSnooze(string key) => !_snoozedOnce.Contains(key);
    public void TrayClicked() { _signalClicked = true; Signal?.Invoke(null); }

    public void Tick()
    {
        var s = _settings(); var now = _now();
        // snoozed ones come back once
        foreach (var kv in _snoozeUntil.ToList())
            if (now >= kv.Value) { _snoozeUntil.Remove(kv.Key); _dismissed.Remove(kv.Key); var m = _events.FirstOrDefault(e => Key(e) == kv.Key); if (m != null) ShowCover?.Invoke(new[] { m }, false); }
        var upcoming = _events.Where(e => !e.AllDay && e.End > now && !_dismissed.Contains(Key(e))).OrderBy(e => e.Start).ToList();
        // tray signal: minute 1 and minute 0 until clicked
        var sig = s.AnimateTray ? upcoming.FirstOrDefault(e => (e.Start - now).TotalSeconds is <= 60 and > -60) : null;
        if (sig == null) { _signalKey = null; Signal?.Invoke(null); }
        else
        {
            var k = Key(sig); if (k != _signalKey) { _signalKey = k; _signalClicked = false; }
            if (!_signalClicked) Signal?.Invoke((sig.Start - now).TotalSeconds > 0 ? 1 : 0);
        }
        // corner notice / notification at the lead time
        if (s.LeadMinutes is int lead)
            foreach (var e in upcoming.Where(e => e.Start - now <= TimeSpan.FromMinutes(lead) && e.Start - now > TimeSpan.FromMinutes(-1)))
                if (_noticed.Add(Key(e))) ShowNotice?.Invoke(e, CanSnooze(Key(e)));
        // full screen when it starts
        if (s.CoverScreen)
        {
            var starting = upcoming.Where(e => e.Start <= now && now - e.Start < TimeSpan.FromMinutes(2) && !_covered.Contains(Key(e))).ToList();
            if (starting.Count > 0) { foreach (var e in starting) _covered.Add(Key(e)); ShowCover?.Invoke(starting, starting.All(e => CanSnooze(Key(e)))); }
        }
    }
}

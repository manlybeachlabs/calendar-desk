using System;
using System.Collections.Generic;
using System.Linq;
using System.Media;
using System.Windows.Threading;
using CalendarDesk.Core;

namespace CalendarDesk.Windows;

/// <summary>Meeting reminders: the planner (Core) decides, this class shows. Timers wake it at the planner's next mark; windows are the corner
/// notice and the full-screen card on every monitor; the tray gets the signal (minute 1: glow, minute 0: red) until it is clicked.</summary>
public sealed class ReminderCenter : IReminderActions
{
    readonly AppModel _m;
    readonly DispatcherTimer _timer = new();
    ReminderEngine _engine;
    ReminderSettings _settings;
    NoticeWindow? _notice;
    readonly List<FullScreenWindow> _full = new();
    List<Event> _events = new();
    readonly HashSet<long> _readsAsked = new();
    public ReminderOutput Output => _engine.LastOutput;
    public ReminderEnv Situation { get; set; } = new();

    /// <summary>The tray asks to refresh its icon and tooltip after every evaluation.</summary>
    public event Action? SignalChanged;
    public Action? OpenTrayMenu { get; set; }
    public Action? ShowSettings { get; set; }
    readonly ShortcutLease _lease = new();
    JoinShortcutHotKey? _hotKey;

    bool _recording;
    /// <summary>While Settings records a new combination the shortcut is let go, so pressing the current one is recorded, not used.</summary>
    public void SetRecording(bool on) { if (_recording == on) return; _recording = on; Evaluate(); }

    public string? ShortcutHeld => _lease.Held is { } h ? Label(h) : null;
    public string? ShortcutTaken => _lease.Taken is { } t ? Label(t) : null;
    static string Label(string stored) => Shortcut.Parse(stored)?.Label("windows") ?? stored;

    public ReminderCenter(AppModel m)
    {
        _m = m;
        _settings = ReminderSettingsStore.Load(m.Ctx);
        _engine = new ReminderEngine(m.Ctx, m.Registry, ReminderStateStore.Load(m.Ctx));
        _timer.Tick += (_, _) => Evaluate();
    }

    public void Start() { Evaluate(); }

    public void Update(IEnumerable<Event> events) { _events = events.ToList(); Evaluate(); }

    public void SettingsChanged() { _settings = ReminderSettingsStore.Load(_m.Ctx); Evaluate(); }

    /// <summary>A click on the tray icon (or the menu opening): the signal stops for the signalled meetings, for good.</summary>
    public void BarClicked()
    {
        if (Output.Signal == BarSignal.None) return;
        Env_Log("tray clicked: the signal stops for " + Output.SignalKeys.Count + " meeting(s)");
        _engine.ClickedBar(_m.Ctx.Now);
        Save(); Evaluate();
    }

    void Save() { if (_engine.TakeStateChanged()) ReminderStateStore.Save(_m.Ctx, _engine.State); }

    public void Evaluate()
    {
        var now = _m.Ctx.Now;
        Situation = Situation with { MicInUse = _settings.CoverScreen && _settings.NotWhileMicInUse && Microphone.InUse() };
        var o = _engine.Evaluate(now, _events, _settings, Situation);
        Save();
        if (o.Sound is { } s) PlaySound(s);
        foreach (var e in o.Shown) CalendarDesk.Windows.Env.Log(ReminderLog.Line(e.Kind, e.Key, e.Scheduled, now));   // a hash of the meeting, never its title
        SyncShortcut(o);   // before the windows, so they show the shortcut when it is held and the quiet line when it is taken
        ShowNotice(o);
        ShowFull(o);
        // the extra reads (60 s before a lead mark, 45 s before a start): through the refresh gate
        foreach (var t in _engine.ReadTimes(_settings))
            if (t <= now && now - t < TimeSpan.FromMinutes(2) && _readsAsked.Add(t.ToUnixTimeSeconds())) _m.Poll(RefreshGate.Trigger.Reminder);
        SignalChanged?.Invoke();
        Schedule(o, now);
    }

    /// <summary>REQ-KEY-01/04: hold the shortcut only while a reminder shows; never take it from another app.</summary>
    void SyncShortcut(ReminderOutput o)
    {
        var act = _lease.Step(!_recording && JoinShortcut.ShouldHold(_settings, o), _settings.JoinShortcut);
        if (act.Release) { _hotKey?.Release(); CalendarDesk.Windows.Env.Log("join shortcut: released"); }
        if (act.Register is { } reg)
        {
            if (_hotKey == null) { _hotKey = new JoinShortcutHotKey(); _hotKey.Pressed += ShortcutPressed; }
            var ok = _hotKey.Register(reg);
            _lease.Result(ok);
            CalendarDesk.Windows.Env.Log(ok ? "join shortcut: held " + Label(reg) : "join shortcut: taken by another app (not stolen)");
        }
    }

    void ShortcutPressed()
    {
        if (_lease.Held == null || JoinShortcut.Target(Output) is not { } t) return;
        if (_engine.Event(t.Key) is not { } e) return;
        Open(e, true);   // Open falls back to the event page when there is no call link
        CalendarDesk.Windows.Env.Log("join shortcut: pressed: joined " + ReminderLog.Hash(t.Key));
        var cardKeys = Output.Full?.Rows.Select(r => r.Key).ToList() ?? new();
        _engine.JoinedByShortcut(t.Key, cardKeys, _m.Ctx.Now);
        Save(); Evaluate();
    }

    /// <summary>"Change…" on the quiet line: the same way out as the card's Settings button.</summary>
    public void ShortcutChange() { if (Output.Full != null) FullSettings(); else ShowSettings?.Invoke(); }

    static void Env_Log(string s) => CalendarDesk.Windows.Env.Log("reminder: " + s);
    static class Core { public static void Log(string s) => CalendarDesk.Windows.Env.Log("reminder: " + s); }

    void Schedule(ReminderOutput o, DateTimeOffset now)
    {
        _timer.Stop();
        var wait = TimeSpan.FromSeconds(20);
        if (o.Next is { } n) { var d = n.Date - now; if (d < wait) wait = d; }
        if (wait < TimeSpan.FromMilliseconds(40)) wait = TimeSpan.FromMilliseconds(40);
        _timer.Interval = wait + TimeSpan.FromMilliseconds(15);
        _timer.Start();
    }

    // ---- windows ----

    void ShowNotice(ReminderOutput o)
    {
        if (o.Notice.Count == 0) { _notice?.Close(true); return; }
        _notice ??= new NoticeWindow(this);
        _notice.Show(o.Notice, o.NoticeMore, o.NoticeKeys.Count, Theme.AppsDark);
    }

    void ShowFull(ReminderOutput o)
    {
        if (o.Full is not { } card)
        {
            foreach (var w in _full) w.Close();
            _full.Clear();
            return;
        }
        var screens = System.Windows.Forms.Screen.AllScreens;
        if (_full.Count != screens.Length)
        {
            foreach (var w in _full) w.Close();
            _full.Clear();
            foreach (var s in screens) _full.Add(new FullScreenWindow(this, s));
            foreach (var w in _full) { w.Render(card, Theme.AppsDark); w.Cover(); }
            var primary = _full.FirstOrDefault(w => w.IsVisible);
            if (_full.Count > 0) NativeMethods.ForceForeground(_full.FirstOrDefault(w => w.IsVisible) ?? _full[0]);
        }
        else foreach (var w in _full) w.Render(card, Theme.AppsDark);
    }

    static void PlaySound(string name)
    {
        // the Mac's sound names, on Windows' own system sounds
        switch (name) { case "Glass": SystemSounds.Asterisk.Play(); break; case "Ping": SystemSounds.Beep.Play(); break; default: SystemSounds.Exclamation.Play(); break; }
    }

    // ---- what the person does ----

    ReminderRow? Row(string key) => (Output.Full?.Rows.Concat(Output.Notice) ?? Output.Notice).FirstOrDefault(r => r.Key == key);

    void Open(Event e, bool join)
    {
        var url = join ? _m.Registry.AccountJoinUrl(e) : null;
        if (url != null) _m.Pwa.OpenLink(url);
        else _m.Pwa.OpenInCalendarApp(_m.Registry.AccountPageUrl(e) ?? Links.WeekViewUrl(_m.Ctx, null, e.Start));
    }

    public void Join(string key, bool fromCard)
    {
        if (_engine.Event(key) is not { } e) return;
        Open(e, true);
        var cardKeys = Output.Full?.Rows.Select(r => r.Key).ToList() ?? new();
        if (fromCard) _engine.JoinedFromCard(key, cardKeys, _m.Ctx.Now); else _engine.Acted(new[] { key }, _m.Ctx.Now);
        Save(); Evaluate();
    }

    public void OpenEvent(string key, bool fromCard)
    {
        if (_engine.Event(key) is not { } e) return;
        Open(e, false);
        var cardKeys = Output.Full?.Rows.Select(r => r.Key).ToList() ?? new();
        if (fromCard) _engine.JoinedFromCard(key, cardKeys, _m.Ctx.Now); else _engine.Acted(new[] { key }, _m.Ctx.Now);
        Save(); Evaluate();
    }

    public void Dismiss(IReadOnlyList<string> keys)
    {
        var k = keys.Count > 0 ? keys.ToList() : (Output.Full != null ? Output.Full.Rows.Select(r => r.Key).ToList() : Output.NoticeKeys.ToList());
        // from the card (the notice is never up with it): the whole alert of that minute ends on every surface
        if (Output.Full is { } c && k.All(x => c.Rows.Any(r => r.Key == x))) _engine.DismissCard(k, _m.Ctx.Now); else _engine.Acted(k, _m.Ctx.Now);
        Save(); Evaluate();
    }

    /// <summary>A click on the row itself (not a button): opens the event, the notice stays.</summary>
    public void Details(string key) { if (_engine.Event(key) is { } e) Open(e, false); }
    public void OpenMenu() => OpenTrayMenu?.Invoke();

    public void Snooze()
    {
        if (Output.Full is not { CanSnooze: true } c) return;
        _engine.Snooze(c.Rows.Select(r => r.Key), _m.Ctx.Now); Save(); Evaluate();
    }

    public void FullSettings()
    {
        if (Output.Full is { } c) _engine.FullToNotice(c.Rows.Select(r => r.Key));
        Evaluate();
        ShowSettings?.Invoke();
    }

    public void CardKey(string key)
    {
        if (Output.Full is not { } card) return;
        var since = _full.Count > 0 ? _full.Max(w => w.SinceShown) : 99;
        var a = ReminderKeys.Action(key, card.Rows.Count, card.CanSnooze, since);
        var keys = card.Rows.Select(r => r.Key).ToList();
        switch (a.Kind)
        {
            case FullScreenActionKind.Dismiss: Dismiss(keys); break;
            case FullScreenActionKind.Snooze: Snooze(); break;
            case FullScreenActionKind.Settings: FullSettings(); break;
            case FullScreenActionKind.Join:
                if (card.Rows[a.Index].Service != null) Join(keys[a.Index], true); else OpenEvent(keys[a.Index], true);
                break;
        }
    }
}

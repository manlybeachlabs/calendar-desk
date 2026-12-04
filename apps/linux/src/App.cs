using System.Diagnostics;
using CalendarDesk.Core;
using CalendarDesk.Linux.Tray;
using CoreMenu = CalendarDesk.Core.MenuBuilder;

namespace CalendarDesk.Linux;

/// <summary>The one-minute gate of a Linux read: a click or menu open that is not forced waits a minute after the last one. An offline retry or a
/// network-back read neither waits nor starts the minute, so a click on Refresh Now while offline goes out.</summary>
public sealed class RefreshClock
{
    DateTime _last = DateTime.MinValue;
    public bool Allow(bool force, bool retry, DateTime now)
    {
        if (!force && (now - _last).TotalSeconds < 60) return false;
        if (!retry) _last = now;
        return true;
    }
}

public sealed class CalendarDeskApp
{
    readonly Adw.Application _app = Adw.Application.New(Env.AppId, Gio.ApplicationFlags.DefaultFlags);
    readonly CoreContext _ctx;
    readonly CalendarRegistry _registry;
    readonly AppSettings _settings = AppSettings.Load();
    readonly ReminderEngine _engine;
    ReminderSettings _rem;
    StatusNotifier? _tray;
    ReminderUi _ui = null!;
    readonly MeetingState _state;
    List<Event> _events = new();
    Adw.PreferencesWindow? _settingsWin; WelcomeWindow? _welcome;
    readonly RefreshClock _refreshClock = new(); bool _refusedRefresh, _refreshAgain, _loading;
    ReminderOutput _out = new();
    string[] _args = Array.Empty<string>();
    bool _started;

    public CalendarDeskApp()
    {
        _ctx = new CoreContext { ConfigDir = Env.ConfigDir, Use24Hour = !Fmt.Use12h };
        if (double.TryParse(Environment.GetEnvironmentVariable("CALDESK_NOW_OFFSET_MIN"), out var off)) _ctx.Clock = () => DateTimeOffset.Now.AddMinutes(off);
        Directory.CreateDirectory(Env.ConfigDir);
        _registry = new CalendarRegistry(_ctx);
        if (Environment.GetEnvironmentVariable("NEXTCAL_ICS_FILES") is { Length: > 0 } fake) _registry.Fake = FakeAccounts.Parse(fake);
        _state = new MeetingState(_ctx);
        _state.Restore(SavedMeetings.Load(_ctx), _registry);   // the list of the last good read shows at once, also with no network
        _events = _registry.ApplyCalendarChoices(_state.Raw);
        _rem = ReminderSettingsStore.Load(_ctx);
        _engine = new ReminderEngine(_ctx, _registry, ReminderStateStore.Load(_ctx));
    }

    public int Run(string[] args)
    {
        _args = args;
        _app.OnStartup += (_, _) => { _app.Hold(); GLib.Functions.IdleAdd(0, () => { Init(); return false; }); };
        _app.OnActivate += (_, _) => { if (_started) Launch(); };
        // SIGTERM (logout, package removal, pkill) and Ctrl+C end the app the normal way
        System.Runtime.InteropServices.PosixSignalRegistration.Create(System.Runtime.InteropServices.PosixSignal.SIGTERM, c => { c.Cancel = true; GLib.Functions.IdleAdd(0, () => { _app.Quit(); return false; }); });
        System.Runtime.InteropServices.PosixSignalRegistration.Create(System.Runtime.InteropServices.PosixSignal.SIGINT, c => { c.Cancel = true; GLib.Functions.IdleAdd(0, () => { _app.Quit(); return false; }); });
        _app.Register(null);
        if (_app.GetIsRemote())
        {   // another copy runs: hand over and leave (single instance)
            var a = Pick(args);
            if (a != null) _app.ActivateAction(a, null); else if (!args.Contains("--background")) _app.Activate();
            Thread.Sleep(300);
            return 0;
        }
        if (JoinShortcutKeys.IsJoinMeetingCommand(args)) return 0;   // nothing runs to ask: nothing to join (and no second copy starts)
        var code = _app.RunWithSynchronizationContext(null);
        _marker.CleanQuit();   // a clean quit: the marker of this run goes away
        return code;
    }
    static string? Pick(string[] args) => JoinShortcutKeys.IsJoinMeetingCommand(args) ? JoinShortcutKeys.ActionName : args.Contains("--settings") ? "show-settings" : args.Contains("--welcome") ? "show-welcome" : null;

    static string IconDir()
    {
        var env = Environment.GetEnvironmentVariable("CALDESK_ICON_DIR"); if (env != null) return env;
        foreach (var d in new[] { Path.Combine(AppContext.BaseDirectory, "icons"), "/usr/share/calendar-desk/icons", Path.Combine(AppContext.BaseDirectory, "../../../../data/icons") })
            if (Directory.Exists(d)) return Path.GetFullPath(d);
        return "";
    }

    readonly CalendarDesk.Core.CrashMarker _marker = new(Env.DataDir);

    void Init()
    {
        ProblemReport.FullNameProvider = ReportInfo.FullName;
        ProblemReport.TitleProvider = () => _events.Select(e => e.Title);
        bool crashed = _marker.StartRun();   // the marker of the last run still there: it did not quit cleanly
        ReminderUi.InstallCss();
        _ui = new ReminderUi(_app, new ReminderActions(Join, Dismiss, Snooze, OpenSettingsFromCard, OpenUri, ShowSettings));
        _keys = new JoinShortcutHost(SynchronizationContext.Current ?? new SynchronizationContext());
        _keys.Pressed += () => { if (_lease.Held != null) ShortcutPressed(); };   // a press counts only while the shortcut is held (not after release or while recording)
        AddAction(JoinShortcutKeys.ActionName, _ => ShortcutPressed(), false);   // calendar-desk --join-meeting (the desktop's own keyboard settings)
        AddAction("reminder-join", key => Join(ReminderUi.DecodeKey(key), null), true);
        AddAction("reminder-dismiss", key => { var k = ReminderUi.DecodeKey(key); if (k.Length > 0) Dismiss(new[] { k }); }, true);
        AddAction("show-settings", _ => ShowSettings(), false);
        AddAction("show-welcome", _ => ShowWelcome(), false);
        _tray = new StatusNotifier(IconDir(), SynchronizationContext.Current ?? new SynchronizationContext());
        _tray.MenuAboutToShow += () => { _engine.ClickedBar(_ctx.Now); Rebuild(); };   // a click on the tray stops the reminder signal for good
        _tray.Activated += () => OpenCalendar();
        GLib.Functions.TimeoutAdd(0, 2500, () => { _firstLoadDone = true; Rebuild(); return false; });   // a slow first read must not keep the icon away
        Refresh(true);   // the tray registers after the first read, so the host sees one final menu (a layout change during its first fetch left the GNOME extension without a menu)
        GLib.Functions.TimeoutAdd(0, 1000, () => { Evaluate(); UpdateDateIcon(); return true; });   // every second: a midnight, a wake from sleep or a dark/light switch shows within a second
        GLib.Functions.TimeoutAdd(0, 20000, () => { Rebuild(); return true; });
        GLib.Functions.TimeoutAdd(0, 4000, () => { CheckTrayHost(); return true; });
        GLib.Functions.TimeoutAdd(0, 300000, () => { Refresh(false); return true; });
        GLib.Functions.TimeoutAdd(0, 5000, () => { if (_state.RetryDue(_ctx.Now)) Refresh(true, retry: true); return true; });   // offline: read again after 30 seconds, then every 55 seconds (OfflineBackoff)
        try { Gio.Functions.NetworkMonitorGetDefault().OnNetworkChanged += (m, _) => { if (m.NetworkAvailable && _state.Offline) GLib.Functions.TimeoutAdd(0, 2000, () => { if (_state.Offline) Refresh(true, retry: true); return false; }); }; }
        catch (Exception ex) { Console.Error.WriteLine("network monitor: " + ex.Message); }
        _started = true;
        var first = Pick(_args);
        if (first != null) _app.ActivateAction(first, null); else if (!_args.Contains("--background")) Launch();
        if (crashed) AfterCrash();
        if (Environment.GetEnvironmentVariable("NEXTCAL_OPEN_REPORT") is { Length: > 0 } what) GLib.Functions.TimeoutAdd(0, 800, () => { OpenReportState(what); return false; });
    }

    /// <summary>Once the app is up (after Welcome if it is showing) a small window asks once about the crash.</summary>
    void AfterCrash() => GLib.Functions.TimeoutAdd(0, 1000, () =>
    {
        if (_welcome != null && _welcome.Window.GetVisible()) return true;
        ReportWindow.ShowCrashPrompt(_app, () => ReportWindow.Show(_app, () => _settings.SetupDone, () => _events.Select(e => e.Title), "after-crash"));
        return false;
    });

    /// <summary>NEXTCAL_OPEN_REPORT=error|menu|feedback|feedback-chooser|after-crash-prompt: opens that state (for pictures).</summary>
    void OpenReportState(string what)
    {
        switch (what)
        {
            case "error": ReportInfo.Failure ??= new CalendarDesk.Core.SetupFailureInfo("site", "firefoxpwa site install", 1); ShowReportAfterError(); break;
            case "menu": ShowReport(); break;
            case "feedback": ReportWindow.ShowFeedback(_app, () => _settings.SetupDone, () => _events.Select(e => e.Title)); break;
            case "feedback-chooser": ShowFeedback(); break;
            case "after-crash-prompt": ReportWindow.ShowCrashPrompt(_app, () => ReportWindow.Show(_app, () => _settings.SetupDone, () => _events.Select(e => e.Title), "after-crash")); break;
        }
    }

    // ---- the date icon of the Calendar window ----
    CalendarSetup.Site? _iconSite; (DateTime Date, bool Dark)? _iconDone; DateTime _iconSiteLook = DateTime.MinValue, _iconCheck = DateTime.MinValue;
    void UpdateDateIcon()
    {
        var date = _ctx.Now.Date; var dark = IsDarkDesktop();
        var now = DateTime.UtcNow;
        var changed = _iconDone != (date, dark);
        if (DateIcon.TakeInvalidated()) { _iconSite = null; _iconSiteLook = DateTime.MinValue; changed = true; }   // the Calendar window was set up again
        if (!changed && (now - _iconCheck).TotalSeconds < 60) return;   // otherwise look again once a minute: firefoxpwa may write its own icon files again
        _iconCheck = now;
        if (_iconSite == null || (now - _iconSiteLook).TotalSeconds >= 60)
        {
            if (_iconSite == null && (now - _iconSiteLook).TotalSeconds < 15) return;
            _iconSiteLook = now; var site = CalendarSetup.FindSite();
            if (site?.Id != _iconSite?.Id) { _iconSite = site; changed = true; }
            if (_iconSite == null) return;
        }
        var wrote = DateIcon.Apply(_iconSite!, date, dark);
        if (wrote || changed) { if (Environment.GetEnvironmentVariable("CALDESK_DEBUG") == "1") Console.Error.WriteLine($"date-icon {DateTime.Now:HH:mm:ss.fff} {date:yyyy-MM-dd} {(dark ? "dark" : "light")} written={wrote}"); }
        _iconDone = (date, dark);
    }

    /// <summary>Dark colours wanted: libadwaita's answer (the colour scheme setting or the desktop portal), or the dark theme of Cinnamon or KDE.</summary>
    static bool IsDarkDesktop()
    {
        try { return Adw.StyleManager.GetDefault().GetDark() || DesktopDark.Detect(); }
        catch { return false; }
    }

    void Launch()
    {
        if (!_settings.SetupDone && CalendarSetup.FindSite() == null) ShowWelcome(); else OpenCalendar();
    }

    void AddAction(string name, Action<string> handler, bool withKey)
    {
        var act = withKey ? Gio.SimpleAction.New(name, GLib.VariantType.New("s")) : Gio.SimpleAction.New(name, null);
        act.OnActivate += (_, e) => { nuint len; handler(withKey ? e.Parameter?.GetString(out len) ?? "" : ""); };
        _app.AddAction(act);
    }

    // ---- reading events ----
    List<IEventProvider> Providers()
    {
        var p = new List<IEventProvider>();
        if (_registry.Fake != null) p.Add(new FakeIcsFilesProvider(_registry));
        else
        {
            if (_settings.LiveUpdates) p.Add(new LiveProvider(_registry));
            if (Environment.GetEnvironmentVariable("NEXTCAL_ICS") is { Length: > 0 } addr) p.Add(new IcsProvider(addr));
        }
        return p;
    }

    /// <summary>`retry`: an offline retry or the network coming back. It does not start the one-minute gate (a click on Refresh Now while offline must go out)
    /// and, when a read is running, asks for one more read right after it.</summary>
    void Refresh(bool force, bool retry = false)
    {
        if (_loading) { if (retry) _refreshAgain = true; return; }
        if (!_refreshClock.Allow(force, retry, DateTime.Now)) { _refusedRefresh = true; Rebuild(); return; }
        _loading = true; _refusedRefresh = false;
        var (from, to) = Loader.Window(_ctx);
        var providers = Providers();
        var live = _settings.LiveUpdates;
        Task.Run(() =>
        {
            LoadResult r;
            try { r = Loader.Load(_ctx, _registry, providers, from, to, live); }
            catch (Exception e) { r = new LoadResult(null, null, new List<string> { Plain.Live(e) }, Plain.Live(e)) { Offline = Loader.IsNetworkFailure(e) }; }
            GLib.Functions.IdleAdd(0, () =>
            {
                _loading = false;
                var again = _refreshAgain; _refreshAgain = false;
                if (providers.Count == 0 && r.Events == null) _state.ShowEmpty(_ctx.Now, Plain.LiveOff);   // Live updates off: no meetings in the menu
                else _state.Apply(r, _ctx.Now);
                _firstLoadDone = true;
                ApplyTicks();
                if (again) Refresh(true, retry: true);
                return false;
            });
        });
    }

    void ApplyTicks()
    {
        _events = _registry.ApplyCalendarChoices(_state.Raw);
        Evaluate(); Rebuild();
    }

    // ---- reminders: the core decides, this shows ----
    void Evaluate()
    {
        // after the computer slept the wall clock jumps ahead of the ticks: read again once the network is back (as the Mac app does after wake)
        var tick = Environment.TickCount64; var wall = DateTime.UtcNow;
        if (_lastWall != default && (wall - _lastWall).TotalSeconds - (tick - _lastTick) / 1000.0 > 20) GLib.Functions.TimeoutAdd(0, 5000, () => { Refresh(true); return false; });
        _lastWall = wall; _lastTick = tick;
        _out = _engine.Evaluate(_ctx.Now, _events, _rem, new ReminderEnv { MicInUse = MicInUse() });
        UpdateShortcut();
        _ui.Apply(_out);
        if (_engine.TakeStateChanged()) ReminderStateStore.Save(_ctx, _engine.State);
        var alert = _out.Signal != BarSignal.None;
        if (alert != _alert || _out.Signal != _signal || _out.BarTitle != _barTitle) { _alert = alert; _signal = _out.Signal; _barTitle = _out.BarTitle; Rebuild(); }
    }
    DateTime _lastWall; long _lastTick;

    // ---- the join shortcut: held only while a reminder shows (REQ-KEY-01), never stolen (REQ-KEY-04) ----
    JoinShortcutHost _keys = null!;
    readonly ShortcutLease _lease = new();
    bool _recording;
    /// <summary>While Settings records a new combination the shortcut is let go, so pressing the current one is recorded, not used.</summary>
    void SetRecording(bool on) { if (_recording == on) return; _recording = on; Evaluate(); }
    void UpdateShortcut()
    {
        if (_keys == null || !_keys.BackendKnown) { _ui.ShortcutLabel = null; _ui.TakenLine = null; return; }
        var act = _lease.Step(!_recording && JoinShortcut.ShouldHold(_rem, _out), _rem.JoinShortcut);
        if (act.Release) { _keys.Release(); Debug("join shortcut: released"); }
        if (act.Register != null && Shortcut.Parse(act.Register) is { } sc)
        {
            var asked = act.Register;
            _keys.Register(sc, r =>
            {
                _lease.Result(r == RegisterResult.Ok);
                if (r == RegisterResult.Ok) Debug("join shortcut: held " + asked);
                else if (r == RegisterResult.Taken) Console.Error.WriteLine("join shortcut: taken by another app (not stolen)");
                else Console.Error.WriteLine("join shortcut: not available on this desktop");
            });
        }
        var cur = JoinShortcut.Current(_rem);
        _ui.ShortcutLabel = _lease.Held != null && cur != null ? cur.Label("linux") : null;
        _ui.TakenLine = _lease.Taken != null && _keys.LastFailure == RegisterResult.Taken && cur != null ? JoinShortcutKeys.TakenLine(cur) : null;
    }
    static void Debug(string line) { if (Environment.GetEnvironmentVariable("CALDESK_DEBUG") == "1") Console.Error.WriteLine(line); }

    /// <summary>The shortcut was pressed (or <c>--join-meeting</c> asked): join the target of the reminder on screen, end the whole alert (REQ-KEY-02, 03). No reminder: nothing happens.</summary>
    void ShortcutPressed()
    {
        if (JoinShortcut.Target(_out) is not { } t) return;
        var cardKeys = t.FromCard ? (_out.Full?.Rows.Select(r => r.Key).ToList() ?? new List<string>()) : new List<string>();
        var e = _engine.Event(t.Key);
        _engine.JoinedByShortcut(t.Key, cardKeys, _ctx.Now);
        SaveState();
        if (e != null)
        {
            var join = _registry.AccountJoinUrl(e);
            if (join != null) OpenLinkUrl(join); else OpenCalendar((_registry.AccountPageUrl(e) ?? e.PageUrl)?.AbsoluteString);
        }
        Debug("join shortcut: pressed, joined");
        Evaluate();
    }
    /// <summary>A microphone is capturing (ALSA reports a RUNNING capture stream): the card gives way to the notice (setting "Not while my microphone is in use").</summary>
    static bool MicInUse()
    {
        try
        {
            if (!Directory.Exists("/proc/asound")) return false;
            foreach (var f in Directory.EnumerateFiles("/proc/asound", "status", SearchOption.AllDirectories))
                if (f.Contains("pcm") && f.Contains("c/sub") && File.ReadAllText(f).Contains("RUNNING")) return true;
        }
        catch { }
        return false;
    }
    bool _alert; BarSignal _signal; string? _barTitle; bool _firstLoadDone, _trayStarted, _lastLive = true;

    void Join(string key, IReadOnlyList<string>? cardKeys)
    {
        var e = _engine.Event(key);
        if (cardKeys != null) _engine.JoinedFromCard(key, cardKeys, _ctx.Now); else _engine.Acted(new[] { key }, _ctx.Now);
        SaveState();
        if (e == null) return;
        var join = _registry.AccountJoinUrl(e);
        if (join != null) OpenLinkUrl(join); else OpenCalendar((_registry.AccountPageUrl(e) ?? e.PageUrl)?.AbsoluteString);
        Evaluate();
    }
    void Dismiss(IReadOnlyList<string> keys)
    {
        // from the card (the notice is never up with it): the whole alert of that minute ends on every surface
        if (_engine.LastOutput.Full is { } c && keys.All(x => c.Rows.Any(r => r.Key == x))) _engine.DismissCard(keys, _ctx.Now); else _engine.Acted(keys, _ctx.Now);
        SaveState(); Evaluate();
    }
    void Snooze(IReadOnlyList<string> keys) { _engine.Snooze(keys, _ctx.Now); SaveState(); Evaluate(); }
    void OpenSettingsFromCard(IReadOnlyList<string> keys) { _engine.FullToNotice(keys); SaveState(); Evaluate(); ShowSettings(); }
    void SaveState() { if (_engine.TakeStateChanged()) ReminderStateStore.Save(_ctx, _engine.State); }

    // ---- opening things ----
    /// <summary>Where a link opens: Google Meet in the Calendar window, Zoom and Teams in the default browser (the core's routing rule).</summary>
    void OpenLinkUrl(Url u)
    {
        switch (Links.Route(u))
        {
            case LinkRoute.CalendarApp: OpenCalendar(u.AbsoluteString); break;
            case LinkRoute.Browser: OpenUri(u.AbsoluteString); break;
        }
    }
    static void OpenUri(string u) => Env.OpenUri(u);
    void OpenCalendar(string? url = null)
    {
        if (Env.OpenLog is { } log) { Env.RecordOpen(log, "calendar-app " + (url ?? "(bring to front)")); return; }
        if (CalendarSetup.FindSite() == null || CalendarSetup.FirefoxPwa == null) { ShowWelcome(); return; }
        CalendarSetup.Open(url);
    }

    /// <summary>Calendar Desk for Linux does not update itself and has no package repository: this says how to update (download the newer .deb or .rpm) and offers the releases page.</summary>
    void ShowUpdateInfo()
    {
        var d = Adw.MessageDialog.New(null, CalendarDesk.Core.UpdateInfo.Title, CalendarDesk.Core.UpdateInfo.Message(CalendarDesk.Core.UpdateInfo.System.Linux, SettingsWindow.Version));
        d.AddResponse("close", CalendarDesk.Core.UpdateInfo.CloseButton); d.AddResponse("open", CalendarDesk.Core.UpdateInfo.OpenButton); d.SetResponseAppearance("open", Adw.ResponseAppearance.Suggested); d.SetDefaultResponse("open"); d.SetCloseResponse("close");
        d.OnResponse += (_, e) => { if (e.Response == "open") OpenUri(CalendarDesk.Core.UpdateInfo.ReleasesPage.AbsoluteString); };
        d.Present();
    }

    void ShowSettings()
    {
        if (_settingsWin == null)
        {
            _settingsWin = SettingsWindow.Build(_app, _ctx, _settings, () => _rem, r => { _rem = r; ReminderSettingsStore.Save(_ctx, r); }, _registry, _ui.Mode, () => _keys.BackendKnown ? _keys.Backend : ShortcutBackend.Unavailable, SetRecording,
                () => { ApplyTicks(); if (_lastLive != _settings.LiveUpdates) { _lastLive = _settings.LiveUpdates; Refresh(true); } }, OpenUri, () => ShowWelcome(), ShowUpdateInfo, ShowReport, ShowFeedback);
            _settingsWin.OnCloseRequest += (_, _) => { _settingsWin = null; SetRecording(false); return false; };
        }
        _settingsWin.Present();
    }
    void ShowReport() => ReportWindow.Show(_app, () => _settings.SetupDone, () => _events.Select(e => e.Title));
    void ShowReportAfterError() => ReportWindow.Show(_app, () => _settings.SetupDone, () => _events.Select(e => e.Title), "error");
    void ShowFeedback() => ReportWindow.ShowFeedbackChooser(_app, () => ReportWindow.ShowFeedback(_app, () => _settings.SetupDone, () => _events.Select(e => e.Title)));

    void ShowWelcome()
    {
        _welcome ??= new WelcomeWindow(_app, _settings, () => OpenCalendar(), ShowReportAfterError);
        _welcome.Show();
    }

    // ---- no tray on this desktop: a small window instead ----
    TrayHelpWindow? _trayHelp; bool _trayHelpShown;
    void CheckTrayHost()
    {
        if (_tray == null || !_trayStarted) return;
        if (_tray.Registered) { _trayHelp?.Hide(); return; }
        if (_settings.HideTrayHelp || (DateTime.UtcNow - _tray.StartedAt).TotalSeconds < 12) return;   // the host may start a moment after us
        _trayHelp ??= new TrayHelpWindow(_app, _settings, () => OpenCalendar(), ShowSettings, () => _app.Quit());
        _trayHelp.SetNext(NextMeetingsText());
        if (!_trayHelpShown) { _trayHelpShown = true; _trayHelp.Show(); }
    }
    string NextMeetingsText()
    {
        var now = _ctx.Now;
        var next = _events.Where(e => !e.AllDay && e.End > now).OrderBy(e => e.Start).Take(3).ToList();
        if (next.Count == 0) return _state.LastError ?? "No more meetings today.";
        return string.Join("\n", next.Select(e => $"{(e.Start.Date == now.Date ? "" : "Tomorrow ")}{e.Start.ToString(Fmt.Use12h ? "h:mm tt" : "HH:mm", System.Globalization.CultureInfo.InvariantCulture)}  {e.Title}"));
    }

    // ---- tray ----
    void Rebuild()
    {
        if (_tray == null) return;
        var input = new MenuInput { Events = _events, LastUpdated = _state.LastUpdated, LastError = _state.LastError, Offline = _state.Offline, Source = _state.Source, SetUpPending = !_settings.SetupDone && CalendarSetup.FindSite() == null, RefusedRefresh = _refusedRefresh, HeightBudget = MenuBudget() };
        var look = CoreMenu.Look(_ctx, input);
        var alert = _out.Signal != BarSignal.None;
        var title = _out.BarTitle ?? look.Text;
        _tray.SetLook(new TrayLook(alert ? (_out.Signal == BarSignal.Glow ? "calendar-desk-glow" : "calendar-desk-now") : Adapter.BarIcon(look.Symbol), title, look.Tooltip ?? title, alert));
        var nodes = Adapter.ToNodes(CoreMenu.Build(_ctx, _registry, input), new Adapter.Handlers(Click));
        var rp = nodes.FindIndex(n => n.Label == "Report a Problem…");
        if (rp >= 0) nodes.Insert(rp + 1, new MenuNode { Label = "Send Feedback…", IconName = "mail-send-symbolic", OnClick = ShowFeedback });   // right under Report a Problem…
        if (int.TryParse(Environment.GetEnvironmentVariable("CALDESK_MENU_LIMIT"), out var lim)) nodes = nodes.Take(lim).ToList();
        _tray.SetMenu(nodes);
        _trayHelp?.SetNext(NextMeetingsText());
        if (_firstLoadDone && !_trayStarted)
        {
            _trayStarted = true;
            _ = _tray.StartAsync().ContinueWith(t => { if (t.IsFaulted) Console.Error.WriteLine("tray: " + t.Exception?.GetBaseException().Message); });
        }
    }

    /// <summary>The core plans the menu in its own units (a 22-point row); a GNOME menu row is about 36 px and the panel and a margin take the rest of the screen.</summary>
    double? MenuBudget()
    {
        try
        {
            var d = Gdk.Display.GetDefault(); if (d?.GetMonitors().GetObject(0) is not Gdk.Monitor m) return null;
            m.GetGeometry(out var g);
            return Math.Max(200, (g.Height - 32 - 60) * 22.0 / 36.0);
        }
        catch { return null; }
    }

    void Click(MenuEntry e)
    {
        switch (e.Action)
        {
            case MenuAction.Join: if (e.JoinUrl != null) OpenLinkUrl(e.JoinUrl); break;
            case MenuAction.OpenLink: if (e.Target != null) OpenLinkUrl(e.Target); break;
            case MenuAction.OpenEvent: OpenCalendar(e.Target?.AbsoluteString); break;
            case MenuAction.OpenCalendar: OpenCalendar(); break;
            case MenuAction.Refresh: Refresh(false); break;
            case MenuAction.SignIn: case MenuAction.TurnOnLive: ShowWelcome(); break;
            case MenuAction.CheckForUpdates: ShowUpdateInfo(); break;
            case MenuAction.Settings: ShowSettings(); break;
            case MenuAction.ReportProblem: ShowReport(); break;
            case MenuAction.Quit: _app.Quit(); break;
        }
    }
}

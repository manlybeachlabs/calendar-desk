using System.Diagnostics;
using CalendarDesk.Linux.Tray;

namespace CalendarDesk.Linux;

public sealed class CalendarDeskApp
{
    readonly Adw.Application _app = Adw.Application.New(Env.AppId, Gio.ApplicationFlags.DefaultFlags);
    readonly IAgenda _agenda = new FakeAgenda();
    readonly AppSettings _settings = AppSettings.Load();
    StatusNotifier? _tray;
    ReminderEngine _engine = null!; ReminderUi _ui = null!;
    IReadOnlyList<Meeting> _all = new List<Meeting>(), _events = new List<Meeting>();
    DateTime? _updated; string? _error; int? _signalMinute;
    Adw.PreferencesWindow? _settingsWin; WelcomeWindow? _welcome;
    DateTime _lastRefresh = DateTime.MinValue;
    bool _started;

    string[] _args = Array.Empty<string>();
    public int Run(string[] args)
    {
        _args = args;
        _app.OnStartup += (_, _) => { _app.Hold(); GLib.Functions.IdleAdd(0, () => { Init(); return false; }); };
        _app.OnActivate += (_, _) => { if (_started) Launch(false); };
        _app.Register(null);
        if (_app.GetIsRemote())
        {   // another copy runs: hand over and leave (single instance)
            var a = Pick(args);
            if (a != null) _app.ActivateAction(a, null); else if (!args.Contains("--background")) _app.Activate();
            Thread.Sleep(300);
            return 0;
        }
        return _app.RunWithSynchronizationContext(null);
    }
    static string? Pick(string[] args) => args.Contains("--settings") ? "show-settings" : args.Contains("--welcome") ? "show-welcome" : args.Contains("--fire-cover") ? "fire-cover" : args.Contains("--fire-notice") ? "fire-notice" : null;

    static string IconDir()
    {
        var env = Environment.GetEnvironmentVariable("CALDESK_ICON_DIR"); if (env != null) return env;
        foreach (var d in new[] { Path.Combine(AppContext.BaseDirectory, "icons"), "/usr/share/calendar-desk/icons", Path.Combine(AppContext.BaseDirectory, "../../../../data/icons") })
            if (Directory.Exists(d)) return Path.GetFullPath(d);
        return "";
    }

    void Init()
    {
        ReminderUi.InstallCss();
        Adw.StyleManager.GetDefault();
        _engine = new ReminderEngine(() => _agenda.Now, () => _settings);
        _ui = new ReminderUi(_app, _engine, Join, () => ShowSettings());
        _engine.ShowNotice += (m, snooze) => _ui.Notice(m, snooze);
        _engine.ShowCover += (ms, snooze) => _ui.Cover(ms, snooze);
        _engine.Signal += min => { if (_signalMinute != min) { _signalMinute = min; Rebuild(); } };
        AddAction("reminder-join", (key) => { var m = Find(key); if (m != null) { Join(m); _engine.Dismiss(key); } }, true);
        AddAction("reminder-dismiss", (key) => _engine.Dismiss(key), true);
        AddAction("show-settings", _ => ShowSettings(), false);
        AddAction("show-welcome", _ => ShowWelcome(), false);
        AddAction("fire-cover", _ => { var m = _events.FirstOrDefault(e => !e.AllDay); if (m != null) _ui.Cover(new[] { m }, true); }, false);
        AddAction("fire-notice", _ => { var m = _events.FirstOrDefault(e => !e.AllDay && e.End > _agenda.Now); if (m != null) _ui.Notice(m, true); }, false);
        _tray = new StatusNotifier(IconDir(), SynchronizationContext.Current ?? new SynchronizationContext());
        _tray.MenuAboutToShow += () => { _engine.TrayClicked(); Rebuild(); };
        _tray.Activated += () => OpenCalendar();
        _ = _tray.StartAsync().ContinueWith(t => { if (t.IsFaulted) Console.Error.WriteLine("tray: " + t.Exception?.GetBaseException().Message); });
        Refresh();
        GLib.Functions.TimeoutAdd(0, 1000, () => { _engine.Tick(); return true; });
        GLib.Functions.TimeoutAdd(0, 20000, () => { Rebuild(); return true; });
        GLib.Functions.TimeoutAdd(0, 300000, () => { Refresh(); return true; });
        _started = true;
        var first = Pick(_args);
        if (first != null) _app.ActivateAction(first, null); else if (!_args.Contains("--background")) Launch(true);
    }

    void Launch(bool first)
    {
        if (!_settings.SetupDone && CalendarSetup.FindSite() == null) ShowWelcome(); else OpenCalendar();
    }

    void AddAction(string name, Action<string> handler, bool withKey)
    {
        var act = withKey ? Gio.SimpleAction.New(name, GLib.VariantType.New("s")) : Gio.SimpleAction.New(name, null);
        act.OnActivate += (_, e) => { nuint len; handler(withKey ? e.Parameter?.GetString(out len) ?? "" : ""); };
        _app.AddAction(act);
    }

    Meeting? Find(string key) => _all.FirstOrDefault(m => ReminderEngine.Key(m) == key);

    void Refresh()
    {
        _lastRefresh = DateTime.Now;
        var now = _agenda.Now;
        var r = _agenda.Load(now.Date, now.Date.AddDays(2));
        if (r.Meetings != null) { _all = r.Meetings; _updated = DateTime.Now; }
        _error = r.Problem;
        ApplyTicks();
        Rebuild();
    }

    void ApplyTicks()
    {
        _events = _all.Where(m => !_settings.CalendarTicks.TryGetValue(m.Account + "|" + m.CalendarName, out var on) || on).ToList();
        _engine.Update(_events);
    }

    void Join(Meeting m)
    {
        if (m.JoinUrl == null) { OpenCalendar(m.PageUrl); return; }
        if (m.JoinUrl.Contains("meet.google.com") && CalendarSetup.FindSite() != null) CalendarSetup.Open(m.JoinUrl);   // Meet opens in the Calendar window
        else OpenUri(m.JoinUrl);                                                                                         // Zoom, Teams: the default browser
    }
    static void OpenUri(string u) { try { Gtk.Functions.ShowUri(null, u, 0); } catch { Process.Start(new ProcessStartInfo("xdg-open", u) { UseShellExecute = false }); } }
    void OpenCalendar(string? url = null)
    {
        if (CalendarSetup.FindSite() == null || CalendarSetup.FirefoxPwa == null) { ShowWelcome(); return; }
        CalendarSetup.Open(url);
    }

    void ShowSettings()
    {
        if (_settingsWin == null)
        {
            _settingsWin = SettingsWindow.Build(_app, _settings, _all, _ui.Mode, () => { ApplyTicks(); Rebuild(); }, OpenUri, () => ShowWelcome());
            _settingsWin.OnCloseRequest += (_, _) => { _settingsWin = null; return false; };
        }
        _settingsWin.Present();
    }
    void ShowWelcome()
    {
        _welcome ??= new WelcomeWindow(_app, _settings, () => OpenCalendar());
        _welcome.Show();
    }

    void Rebuild()
    {
        if (_tray == null) return;
        var now = _agenda.Now;
        var timed = _events.Where(e => !e.AllDay).ToList();
        var current = timed.Where(e => e.Start <= now && e.End > now).OrderBy(e => e.Start).FirstOrDefault();
        var next = timed.Where(e => e.Start > now && e.Start.Date == now.Date).OrderBy(e => e.Start).FirstOrDefault();
        var look = MenuBuilder.BarLook(_updated != null, _error, current, next, now);
        var alert = _signalMinute != null;
        _tray.SetLook(new TrayLook(alert ? "calendar-desk-alert-symbolic" : look.icon, look.title, look.tooltip.Length > 0 ? look.tooltip : look.title, alert));
        _tray.SetMenu(MenuBuilder.Build(_events, _error, _updated, now, new MenuBuilder.Actions(
            OpenJoin: u => { var m = _events.FirstOrDefault(e => e.JoinUrl == u); if (m != null) Join(m); else OpenUri(u); },
            OpenLink: OpenUri,
            OpenEvent: m => OpenCalendar(m.PageUrl),
            Refresh: () => { if ((DateTime.Now - _lastRefresh).TotalSeconds >= 60) Refresh(); },
            OpenCalendar: () => OpenCalendar(),
            Settings: () => ShowSettings(),
            Quit: () => _app.Quit())));
    }
}

namespace CalendarDesk.Linux;

/// <summary>
/// Shows reminders. Corner notice: X11 and KDE (layer-shell) get a small window at the top right; GNOME on Wayland lets apps
/// place no window, so it gets a desktop notification (org.freedesktop.Notifications) with Join and Dismiss. Full screen: one window per monitor.
/// </summary>
public sealed class ReminderUi
{
    readonly Adw.Application _app; readonly ReminderEngine _engine; readonly Action<Meeting> _join; readonly Action _settings;
    readonly Dictionary<string, Gtk.Window> _notices = new();
    readonly List<Gtk.Window> _cover = new();
    public ReminderUi(Adw.Application app, ReminderEngine engine, Action<Meeting> join, Action openSettings)
    { _app = app; _engine = engine; _join = join; _settings = openSettings; engine.Withdraw += Withdraw; }

    public static string Service(Meeting m) => m.JoinUrl is null ? "" : m.JoinUrl.Contains("zoom") ? "Zoom" : m.JoinUrl.Contains("teams") ? "Teams" : m.JoinUrl.Contains("meet.google") ? "Google Meet" : "call";
    static string Range(Meeting m) => $"{MenuBuilder.T(m.Start)} – {MenuBuilder.T(m.End)}";

    public bool UsesCornerWindow => Env.Session == SessionKind.X11 || (Env.Session is SessionKind.KdeWayland or SessionKind.OtherWayland && Native.LayerShellAvailable);
    public string Mode => UsesCornerWindow ? "corner window" : "desktop notification";

    public void Notice(Meeting m, bool canSnooze)
    {
        if (UsesCornerWindow) CornerWindow(m); else Notification(m);
    }

    // ---- desktop notification (GNOME Wayland) ----
    void Notification(Meeting m)
    {
        var n = Gio.Notification.New(m.Title);
        var mins = (int)Math.Ceiling((m.Start - DateTime.Now).TotalMinutes);
        n.SetBody($"{Range(m)}" + (m.JoinUrl != null ? $" · {Service(m)}" : ""));
        n.SetPriority(Gio.NotificationPriority.Urgent);
        var key = "('" + ReminderEngine.Key(m) + "')";
        n.AddButton(m.JoinUrl != null ? "Join" : "Open Event", "app.reminder-join" + key);
        n.AddButton("Dismiss", "app.reminder-dismiss" + key);
        n.SetDefaultAction("app.reminder-join" + key);
        _app.SendNotification("reminder-" + ReminderEngine.Key(m), n);
    }
    void Withdraw(string key)
    {
        _app.WithdrawNotification("reminder-" + key);
        if (_notices.Remove(key, out var w)) w.Close();
    }

    // ---- corner window (X11, KDE layer-shell) ----
    void CornerWindow(Meeting m)
    {
        var key = ReminderEngine.Key(m);
        var win = Gtk.Window.New();
        win.SetApplication(_app); win.SetDecorated(false); win.SetResizable(false); win.SetDefaultSize(360, -1); win.SetTitle("Meeting reminder");
        win.AddCssClass("cd-notice");
        var box = Gtk.Box.New(Gtk.Orientation.Vertical, 6);
        box.SetMarginTop(14); box.SetMarginBottom(14); box.SetMarginStart(16); box.SetMarginEnd(16);
        var title = Gtk.Label.New(m.Title); title.AddCssClass("title-4"); title.SetXalign(0); title.SetWrap(true); title.SetEllipsize(Pango.EllipsizeMode.End);
        var mins = Math.Max(0, (int)Math.Ceiling((m.Start - DateTime.Now).TotalMinutes));
        var detail = Gtk.Label.New($"{Range(m)} · {(mins == 0 ? "starting now" : mins == 1 ? "in 1 minute" : $"in {mins} minutes")}"); detail.AddCssClass("dim-label"); detail.SetXalign(0);
        var row = Gtk.Box.New(Gtk.Orientation.Horizontal, 8); row.SetMarginTop(6);
        var join = Gtk.Button.NewWithLabel(m.JoinUrl != null ? $"Join {Service(m)}" : "Open Event"); join.AddCssClass("suggested-action"); join.AddCssClass("pill");
        join.OnClicked += (_, _) => { _join(m); _engine.Dismiss(key); };
        var dismiss = Gtk.Button.NewWithLabel("Dismiss"); dismiss.AddCssClass("pill");
        dismiss.OnClicked += (_, _) => _engine.Dismiss(key);
        row.Append(join); row.Append(dismiss);
        if (m.JoinUrl == null) { var nc = Gtk.Label.New("No call link"); nc.AddCssClass("dim-label"); row.Append(nc); }
        box.Append(title); box.Append(detail); box.Append(row);
        win.SetChild(box);
        _notices[key] = win;
        if (Env.Session != SessionKind.X11) Native.PinTopRight(win, 16);
        win.Present();
        if (Env.Session == SessionKind.X11)
            GLib.Functions.TimeoutAdd(0, 150, () =>
            {
                var d = Gdk.Display.GetDefault(); var mon = d?.GetMonitors().GetObject(0) as Gdk.Monitor;
                var w = 1280; if (mon != null) { mon.GetGeometry(out var g); w = g.Width; } Native.MoveOnX11(win, w - 360 - 20, 40); return false;
            });
    }

    // ---- full screen: one window per monitor ----
    public void Cover(IReadOnlyList<Meeting> ms, bool canSnooze)
    {
        CloseCover();
        var display = Gdk.Display.GetDefault(); var mons = display!.GetMonitors();
        for (uint i = 0; i < mons.GetNItems(); i++)
        {
            var mon = (Gdk.Monitor)mons.GetObject(i)!;
            var win = Gtk.Window.New(); win.SetApplication(_app); win.SetDecorated(false); win.SetTitle("Meeting starting");
            win.AddCssClass("cd-cover");
            var outer = Gtk.Box.New(Gtk.Orientation.Vertical, 0); outer.SetHexpand(true); outer.SetVexpand(true);
            outer.SetHalign(Gtk.Align.Fill); outer.SetValign(Gtk.Align.Fill);
            var card = Gtk.Box.New(Gtk.Orientation.Vertical, 14); card.AddCssClass("cd-card"); card.SetHalign(Gtk.Align.Center); card.SetValign(Gtk.Align.Center); card.SetVexpand(true);
            var now = Gtk.Label.New("● STARTING NOW"); now.AddCssClass("cd-now");
            card.Append(now);
            foreach (var m in ms.Take(3))
            {
                var t = Gtk.Label.New(m.Title); t.AddCssClass("cd-title"); t.SetWrap(true); t.SetJustify(Gtk.Justification.Center); card.Append(t);
                var d = Gtk.Label.New($"{Range(m)} · {m.CalendarName} · {m.Account}"); d.AddCssClass("dim-label"); card.Append(d);
                var j = Gtk.Button.NewWithLabel(m.JoinUrl != null ? $"Join {Service(m)}" : "Open Event"); j.AddCssClass("suggested-action"); j.AddCssClass("pill"); j.AddCssClass("cd-join"); j.SetHalign(Gtk.Align.Center);
                var mm = m; j.OnClicked += (_, _) => { _join(mm); _engine.Dismiss(ReminderEngine.Key(mm)); CloseCover(); };
                card.Append(j);
            }
            var actions = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); actions.SetHalign(Gtk.Align.Center);
            if (canSnooze) { var sn = Gtk.Button.NewWithLabel("Snooze"); sn.AddCssClass("pill"); sn.OnClicked += (_, _) => DoSnooze(ms); actions.Append(sn); }
            var dm = Gtk.Button.NewWithLabel(ms.Count > 1 ? "Dismiss All" : "Dismiss"); dm.AddCssClass("pill"); dm.OnClicked += (_, _) => DoDismiss(ms); actions.Append(dm);
            var st = Gtk.Button.NewWithLabel("Settings"); st.AddCssClass("pill"); st.OnClicked += (_, _) => { DoDismiss(ms); _settings(); }; actions.Append(st);
            card.Append(actions);
            var foot = Gtk.Label.New($"Powered by {Brand.Name}"); foot.AddCssClass("cd-foot"); foot.SetMarginBottom(14);
            outer.Append(card); outer.Append(foot);
            win.SetChild(outer);
            var keys = Gtk.EventControllerKey.New();
            var born = DateTime.Now;
            keys.OnKeyPressed += (_, e) =>
            {
                if ((DateTime.Now - born).TotalMilliseconds < 600) return false;   // keys are ignored for the first 0.6 s
                switch (e.Keyval)
                {
                    case 0xff0d: { var m = ms[0]; _join(m); _engine.Dismiss(ReminderEngine.Key(m)); CloseCover(); return true; }
                    case 0xff1b: DoDismiss(ms); return true;
                    case 's' when canSnooze: DoSnooze(ms); return true;
                    case ',': DoDismiss(ms); _settings(); return true;
                }
                return false;
            };
            ((Gtk.Widget)win).AddController(keys);
            _cover.Add(win);
            win.FullscreenOnMonitor(mon);
            win.Present();
        }
    }
    void DoDismiss(IReadOnlyList<Meeting> ms) { foreach (var m in ms) _engine.Dismiss(ReminderEngine.Key(m)); CloseCover(); }
    void DoSnooze(IReadOnlyList<Meeting> ms) { foreach (var m in ms) _engine.Snooze(ReminderEngine.Key(m)); CloseCover(); }
    public void CloseCover() { foreach (var w in _cover) w.Close(); _cover.Clear(); }
    public bool CoverOpen => _cover.Count > 0;

    public static void InstallCss()
    {
        var css = Gtk.CssProvider.New();
        css.LoadFromData(@"
.cd-notice { border-radius: 14px; }
.cd-cover { background: rgba(10,10,14,0.88); color: white; }
.cd-card { background: alpha(@window_bg_color, 0.96); color: @window_fg_color; border-radius: 28px; padding: 48px 72px; min-width: 760px; }
.cd-title { font-size: 56px; font-weight: 800; }
.cd-now { font-weight: 700; letter-spacing: 2px; color: #e5484d; }
.cd-join { font-size: 20px; padding: 12px 40px; }
.cd-foot { color: rgba(255,255,255,0.7); font-size: 12px; }
", -1);
        Gtk.StyleContext.AddProviderForDisplay(Gdk.Display.GetDefault()!, css, 800);
    }
}

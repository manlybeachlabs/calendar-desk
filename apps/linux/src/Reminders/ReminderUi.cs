using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>What the reminder UI asks of the app (the core's planner owns the rules).</summary>
public sealed record ReminderActions(Action<string, IReadOnlyList<string>?> Join, Action<IReadOnlyList<string>> Dismiss, Action<IReadOnlyList<string>> Snooze,
                                     Action<IReadOnlyList<string>> OpenSettings, Action<string> OpenUri, Action ChangeShortcut);

/// <summary>
/// Shows what the core's planner decides. Corner notice: X11 and KDE (layer-shell) get a small window at the top right; GNOME on Wayland lets apps
/// place no window, so it gets a desktop notification (org.freedesktop.Notifications) with Join and Dismiss. Full screen: one window per monitor.
/// </summary>
public sealed class ReminderUi
{
    readonly Adw.Application _app; readonly ReminderActions _a;
    readonly Dictionary<string, Gtk.Window> _notices = new();
    readonly HashSet<string> _notified = new();
    readonly List<Gtk.Window> _cover = new();
    string _coverSig = "";
    readonly List<Gtk.EventControllerKey> _keep = new();
    DateTime _coverShownAt;

    public ReminderUi(Adw.Application app, ReminderActions actions) { _app = app; _a = actions; }

    public bool UsesCornerWindow => Env.UsesCornerWindow(Env.Session, Native.LayerShellAvailable);
    public string Mode => UsesCornerWindow ? "corner window" : "desktop notification";
    /// <summary>A meeting key (it holds the invite's UID, which anybody can write) as hex for an action target, and back.</summary>
    public static string EncodeKey(string key) => Convert.ToHexString(System.Text.Encoding.UTF8.GetBytes(key));
    public static string DecodeKey(string hex) { try { return System.Text.Encoding.UTF8.GetString(Convert.FromHexString(hex)); } catch { return ""; } }
    /// <summary>The join shortcut as shown on the first Join (null: not held, nothing shown) and the quiet line when another app holds it (REQ-KEY-04, REQ-KEY-07).</summary>
    public string? ShortcutLabel { get; set; }
    public string? TakenLine { get; set; }
    static Gtk.Label KeyCap(string text) { var l = Gtk.Label.New(text); l.AddCssClass("cd-keycap"); l.SetValign(Gtk.Align.Center); return l; }
    Gtk.Widget? TakenWidget(Action change)
    {
        if (TakenLine == null) return null;
        var box = Gtk.Box.New(Gtk.Orientation.Horizontal, 4); box.SetHalign(Gtk.Align.Start);
        var t = Gtk.Label.New(TakenLine + " ·"); t.AddCssClass("dim-label"); t.AddCssClass("caption");
        var b = Gtk.Button.NewWithLabel("Change…"); b.AddCssClass("flat"); b.AddCssClass("caption"); b.OnClicked += (_, _) => change();
        box.Append(t); box.Append(b);
        return box;
    }
    public bool CoverOpen => _cover.Count > 0;
    static string JoinLabel(ReminderRow r) => r.Service != null ? $"Join {r.Service}" : "Open Event";

    /// <summary>Reconcile the screen with the planner's output.</summary>
    public void Apply(ReminderOutput o)
    {
        // notice rows: show new ones, withdraw the ones the planner dropped
        var want = o.Notice.ToDictionary(r => r.Key);
        foreach (var k in _notified.Concat(_notices.Keys).Distinct().ToList())
            if (!want.ContainsKey(k)) Withdraw(k);
        foreach (var r in o.Notice)
            if (!_notified.Contains(r.Key) && !_notices.ContainsKey(r.Key)) { bool first = o.Notice[0].Key == r.Key; if (UsesCornerWindow) Corner(r, o.NoticeKeys, first); else Notify(r, o.NoticeKeys, first); }
        // full screen card
        if (o.Full == null) { CloseCover(); return; }
        var sig = string.Join(",", o.Full.Rows.Select(r => r.Key)) + (o.Full.CanSnooze ? "s" : "");
        if (sig != _coverSig || !CoverOpen) { Cover(o.Full); _coverSig = sig; }
    }

    // ---- desktop notification (GNOME Wayland) ----
    void Notify(ReminderRow r, IReadOnlyList<string> allKeys, bool first)
    {
        _notified.Add(r.Key);
        var n = Gio.Notification.New(r.Title);
        n.SetBody(r.Detail + (r.Pill.Length > 0 ? " · " + r.Pill : "") );
        n.SetPriority(Gio.NotificationPriority.Urgent);
        var key = "('" + EncodeKey(r.Key) + "')";   // the meeting key comes from the invite: hex, so it can never break the action's text form
        n.AddButton(JoinLabel(r) + (first && ShortcutLabel != null ? $" ({ShortcutLabel})" : ""), "app.reminder-join" + key);
        n.AddButton("Dismiss", "app.reminder-dismiss" + key);
        n.SetDefaultAction("app.reminder-join" + key);
        _app.SendNotification("reminder-" + r.Key, n);
    }
    void Withdraw(string key)
    {
        if (_notified.Remove(key)) _app.WithdrawNotification("reminder-" + key);
        if (_notices.Remove(key, out var w)) w.Close();
    }

    // ---- corner window (X11, KDE layer-shell) ----
    void Corner(ReminderRow r, IReadOnlyList<string> allKeys, bool first)
    {
        var win = Gtk.Window.New();
        win.SetApplication(_app); win.SetDecorated(false); win.SetResizable(false); win.SetDefaultSize(360, -1); win.SetTitle("Meeting reminder");
        win.AddCssClass("cd-notice");
        var box = Gtk.Box.New(Gtk.Orientation.Vertical, 6);
        box.SetMarginTop(14); box.SetMarginBottom(14); box.SetMarginStart(16); box.SetMarginEnd(16);
        var title = Gtk.Label.New(r.Title); title.AddCssClass("title-4"); title.SetXalign(0); title.SetWrap(true); title.SetEllipsize(Pango.EllipsizeMode.End);
        var detail = Gtk.Label.New(r.Detail + (r.Pill.Length > 0 ? " · " + r.Pill : "")); detail.AddCssClass("dim-label"); detail.SetXalign(0); detail.SetWrap(true);
        var row = Gtk.Box.New(Gtk.Orientation.Horizontal, 8); row.SetMarginTop(6);
        var join = Gtk.Button.NewWithLabel(JoinLabel(r)); join.AddCssClass("suggested-action"); join.AddCssClass("pill");
        join.OnClicked += (_, _) => _a.Join(r.Key, null);
        var dismiss = Gtk.Button.NewWithLabel("Dismiss"); dismiss.AddCssClass("pill");
        dismiss.OnClicked += (_, _) => _a.Dismiss(new[] { r.Key });
        row.Append(join); if (first && ShortcutLabel != null) row.Append(KeyCap(ShortcutLabel)); row.Append(dismiss);
        if (r.Service == null) { var nc = Gtk.Label.New("No call link"); nc.AddCssClass("dim-label"); row.Append(nc); }
        box.Append(title); box.Append(detail); box.Append(row);
        if (first && TakenWidget(() => _a.ChangeShortcut()) is { } taken) box.Append(taken);
        win.SetChild(box);
        _notices[r.Key] = win;
        if (Env.Session != SessionKind.X11) Native.PinTopRight(win, 16);
        win.Present();
        if (Env.Session == SessionKind.X11)
            GLib.Functions.TimeoutAdd(0, 150, () =>
            {
                var d = Gdk.Display.GetDefault(); var w = 1280;
                if (d?.GetMonitors().GetObject(0) is Gdk.Monitor mon) { mon.GetGeometry(out var g); w = g.Width; }
                Native.MoveOnX11(win, w - 360 - 20, 40); return false;
            });
    }

    // ---- full screen: one window per monitor ----
    void Cover(FullCard card)
    {
        CloseCover();
        _coverShownAt = DateTime.Now;
        var keys = card.Rows.Select(r => r.Key).ToList();
        var display = Gdk.Display.GetDefault(); var mons = display!.GetMonitors();
        for (uint i = 0; i < mons.GetNItems(); i++)
        {
            var mon = (Gdk.Monitor)mons.GetObject(i)!;
            var win = Gtk.Window.New(); win.SetApplication(_app); win.SetDecorated(false); win.SetTitle("Meeting starting");
            win.AddCssClass("cd-cover");
            var outer = Gtk.Box.New(Gtk.Orientation.Vertical, 0);
            var cardBox = Gtk.Box.New(Gtk.Orientation.Vertical, 14); cardBox.AddCssClass("cd-card"); cardBox.SetHalign(Gtk.Align.Center); cardBox.SetValign(Gtk.Align.Center); cardBox.SetVexpand(true);
            var now = Gtk.Label.New("● STARTING NOW"); now.AddCssClass("cd-now"); cardBox.Append(now);
            foreach (var r in card.Rows)
            {
                bool firstRow = r == card.Rows[0];
                var t = Gtk.Label.New(r.Title); t.AddCssClass("cd-title"); t.SetWrap(true); t.SetJustify(Gtk.Justification.Center); cardBox.Append(t);
                var d = Gtk.Label.New(r.Detail); d.AddCssClass("dim-label"); cardBox.Append(d);
                var j = Gtk.Button.NewWithLabel(JoinLabel(r)); j.AddCssClass("suggested-action"); j.AddCssClass("pill"); j.AddCssClass("cd-join"); j.SetHalign(Gtk.Align.Center);
                if (firstRow && ShortcutLabel != null)
                {   // the first Join shows the shortcut on a key cap
                    var inner = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); inner.Append(Gtk.Label.New(JoinLabel(r))); inner.Append(KeyCap(ShortcutLabel)); j.SetLabel(""); j.SetChild(inner);
                }
                var key = r.Key; j.OnClicked += (_, _) => _a.Join(key, keys);
                cardBox.Append(j);
            }
            if (card.More > 0) { var more = Gtk.Label.New($"+{card.More} more"); more.AddCssClass("dim-label"); cardBox.Append(more); }
            if (TakenWidget(() => _a.OpenSettings(keys)) is { } takenLine) { takenLine.SetHalign(Gtk.Align.Center); cardBox.Append(takenLine); }
            var actions = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); actions.SetHalign(Gtk.Align.Center);
            if (card.CanSnooze) { var sn = Gtk.Button.NewWithLabel("Snooze"); sn.AddCssClass("pill"); sn.OnClicked += (_, _) => _a.Snooze(keys); actions.Append(sn); }
            var dm = Gtk.Button.NewWithLabel(card.Rows.Count > 1 ? "Dismiss All" : "Dismiss"); dm.AddCssClass("pill"); dm.OnClicked += (_, _) => _a.Dismiss(keys); actions.Append(dm);
            var st = Gtk.Button.NewWithLabel("Settings"); st.AddCssClass("pill"); st.OnClicked += (_, _) => _a.OpenSettings(keys); actions.Append(st);
            cardBox.Append(actions);
            var foot = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); foot.SetHalign(Gtk.Align.Center); foot.SetMarginBottom(14);
            foot.Append(MakeFoot($"Powered by {Brand.Name}"));
            foreach (var (t, u) in new[] { ("Website", BrandLinks.ReminderWebsite), ("X", BrandLinks.ReminderX), ("GitHub", BrandLinks.ReminderGitHub) })
            { var b = Gtk.Button.NewWithLabel(t); b.AddCssClass("flat"); b.AddCssClass("cd-foot"); var uu = u.AbsoluteString; b.OnClicked += (_, _) => _a.OpenUri(uu); foot.Append(b); }
            outer.Append(cardBox); outer.Append(foot);
            win.SetChild(outer);
            var kc = Gtk.EventControllerKey.New();
            kc.OnKeyPressed += (_, e) =>
            {
                if (Environment.GetEnvironmentVariable("CALDESK_DEBUG_KEYS") != null) Console.Error.WriteLine("key " + e.Keyval);
                var name = e.Keyval switch { 0xff0d or 0xff8d => "return", 0xff1b => "esc", 's' or 'S' => "s", ',' => ",", '2' => "2", '3' => "3", _ => "" };
                var act = ReminderKeys.Action(name, card.Rows.Count, card.CanSnooze, (DateTime.Now - _coverShownAt).TotalSeconds);
                switch (act.Kind)
                {
                    case FullScreenActionKind.Join: _a.Join(keys[act.Index], keys); return true;
                    case FullScreenActionKind.Dismiss: _a.Dismiss(keys); return true;
                    case FullScreenActionKind.Snooze: _a.Snooze(keys); return true;
                    case FullScreenActionKind.Settings: _a.OpenSettings(keys); return true;
                }
                return false;
            };
            ((Gtk.Widget)win).AddController(kc);
            _keep.Add(kc);   // the managed handler must outlive this method (a collected controller stops delivering keys)
            _cover.Add(win);
            win.FullscreenOnMonitor(mon);
            win.Present();
        }
    }
    static Gtk.Label MakeFoot(string text) { var l = Gtk.Label.New(text); l.AddCssClass("cd-foot"); return l; }
    public void CloseCover() { foreach (var w in _cover) w.Close(); _cover.Clear(); _keep.Clear(); _coverSig = ""; }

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
.cd-keycap { font-size: 11px; font-weight: 600; padding: 1px 7px; border-radius: 6px; border: 1px solid alpha(currentColor, 0.45); }
.cd-field { background-color: alpha(currentColor, 0.1); border-radius: 6px; border: 1px solid alpha(currentColor, 0.15); }
.cd-field textview, .cd-field textview text { background: transparent; }
.cd-foot { color: rgba(255,255,255,0.7); font-size: 12px; }
", -1);
        Gtk.StyleContext.AddProviderForDisplay(Gdk.Display.GetDefault()!, css, 800);
    }
}

using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using CalendarDesk.Core;
using Microsoft.Win32;
using Color = System.Windows.Media.Color;
using Orientation = System.Windows.Controls.Orientation;
using HorizontalAlignment = System.Windows.HorizontalAlignment;
using Button = System.Windows.Controls.Button;
using TextBox = System.Windows.Controls.TextBox;

namespace CalendarDesk.Windows;

/// <summary>Open at login: the per-user Run key (no administrator rights). Off by default; nothing switches it on by itself.</summary>
public static class LoginItem
{
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run", ValueName = "CalendarDesk";
    static bool TestsOff => Env.Get("NEXTCAL_NO_LOGIN_ITEM") == "1";

    public static bool IsEnabled
    {
        get
        {
            if (TestsOff) return false;
            using var k = Registry.CurrentUser.OpenSubKey(RunKey);
            return k?.GetValue(ValueName) is string s && s.Length > 0;
        }
    }

    /// <summary>A plain-words problem for the person, null when it worked.</summary>
    public static string? Set(bool on)
    {
        if (TestsOff) return null;
        try
        {
            using var k = Registry.CurrentUser.CreateSubKey(RunKey);
            if (on) k.SetValue(ValueName, $"\"{Environment.ProcessPath}\" --login"); else k.DeleteValue(ValueName, false);
            return null;
        }
        catch (Exception e) when (e is UnauthorizedAccessException or System.Security.SecurityException or System.IO.IOException)
        {
            Env.Log("open at login: " + e.GetType().Name);
            return "Windows didn't allow it. You can switch Calendar Desk on in Settings > Apps > Startup.";
        }
    }
}

/// <summary>Settings &amp; More: reminders, calendars and accounts, open at login, live updates, the Manly Beach Labs links.</summary>
public sealed class SettingsWindow : Window
{
    readonly AppModel _m;
    readonly ReminderCenter _rc;
    readonly Action _showWelcome;
    static SettingsWindow? _instance;

    public static void ShowSettings(AppModel m, ReminderCenter rc, Action showWelcome, bool? dark = null)
    {
        if (_instance is { IsVisible: true } w) { w.Activate(); return; }
        _instance = new SettingsWindow(m, rc, showWelcome, dark) { Topmost = Env.Get("NEXTCAL_TOPMOST") == "1" };
        _instance.Show(); NativeMethods.ForceForeground(_instance);
    }

    SettingsWindow(AppModel m, ReminderCenter rc, Action showWelcome, bool? dark)
    {
        _m = m; _rc = rc; _showWelcome = showWelcome;
        var p = Theme.Current(dark);
        Title = "Calendar Desk"; Width = 600; Height = 760; MinWidth = 520; MinHeight = 420;
        WindowStartupLocation = WindowStartupLocation.CenterScreen; Background = Ui.Br(p.Window); FontFamily = Theme.Font;
        Icon = new BitmapImage(new Uri("pack://application:,,,/Assets/CalendarDesk.ico"));
        SourceInitialized += (_, _) => { Ui.DarkTitleBar(this, p.Dark); };
        Build(p);
        _m.Changed += OnModelChanged;
        Closed += (_, _) => { _m.Changed -= OnModelChanged; _rc.SetRecording(false); };
    }

    StackPanel? _calendarsHost;
    Theme.Palette _palette = Theme.Current();

    void OnModelChanged() { if (_calendarsHost != null) FillCalendars(_calendarsHost, _palette); }

    void Build(Theme.Palette p)
    {
        _palette = p;
        var root = new StackPanel { Margin = new Thickness(24, 18, 24, 24) };
        // header
        var head = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 10) };
        head.Children.Add(new System.Windows.Controls.Image { Width = 56, Height = 56, Source = new BitmapImage(new Uri($"pack://application:,,,/Assets/calendar-desk-{(p.Dark ? "dark" : "light")}-logo-128.png")), Margin = new Thickness(0, 0, 14, 0) });
        var names = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        names.Children.Add(Ui.Text("Calendar Desk", 22, p.Text, FontWeights.SemiBold, Theme.DisplayFont));
        names.Children.Add(Ui.Text($"{typeof(SettingsWindow).Assembly.GetName().Version?.ToString(3)} · Free and open source ({Brand.License})", 12.5, p.Secondary));
        var whats = Ui.Text("What's new", 12.5, p.AccentText); whats.Cursor = Cursors.Hand; whats.MouseLeftButtonUp += (_, _) => _m.Pwa.OpenLink(BrandLinks.SettingsWhatsNew); names.Children.Add(whats);
        var check = Ui.Btn(UpdateInfo.MenuItem, p.Text, p.Button, p.Hover, () => UpdateDialog.Show(), 12.5, null, null, 8, new Thickness(12, 5, 12, 6)); check.Margin = new Thickness(0, 6, 0, 0); check.HorizontalAlignment = HorizontalAlignment.Left;
        System.Windows.Automation.AutomationProperties.SetAutomationId(check, "check-for-updates"); System.Windows.Automation.AutomationProperties.SetName(check, UpdateInfo.MenuItem); names.Children.Add(check);
        head.Children.Add(names); root.Children.Add(head);

        // reminders
        var s = ReminderSettingsStore.Load(_m.Ctx);
        void Save(Func<ReminderSettings, ReminderSettings> f) { s = f(s); ReminderSettingsStore.Save(_m.Ctx, s); _rc.SettingsChanged(); }
        var leads = ReminderSettings.LeadChoices.Select(c => c.Title).ToArray();
        int leadIdx = Array.FindIndex(ReminderSettings.LeadChoices, c => c.Minutes == s.LeadMinutes);
        var rem = new List<UIElement>
        {
            RowWithChips(p, "Remind me", new Chips(p, leads, leadIdx, i => Save(x => x with { LeadMinutes = ReminderSettings.LeadChoices[i].Minutes }), "Remind me")),
            UiRows.Setting(p, "Animate the tray icon 1 minute before and at the start", new SwitchControl(p, s.AnimateBar, on => Save(x => x with { AnimateBar = on }), "Animate the tray icon"), "Stops when you click the tray icon. Works even with the notice off."),
            UiRows.Setting(p, "Cover the screen when a meeting starts", new SwitchControl(p, s.CoverScreen, on => Save(x => x with { CoverScreen = on, CoverChosen = true }), "Cover the screen"), "On unless you turn it off. Keys: Join (Enter), Dismiss (Esc), Snooze (S), Settings (,)."),
            UiRows.Setting(p, "Not while my microphone is in use (show the notice instead)", new SwitchControl(p, s.NotWhileMicInUse, on => Save(x => x with { NotWhileMicInUse = on }), "Not while my microphone is in use"), "Shows during Focus assist without notification permission. Dismiss ends all reminders of that meeting."),
            JoinShortcutRow(p, s.JoinShortcut, v => Save(x => WithShortcut(x, v))),
            RowWithChips(p, "Sound", new Chips(p, ReminderSettings.Sounds, Math.Max(0, Array.IndexOf(ReminderSettings.Sounds, s.Sound)), i => Save(x => x with { Sound = ReminderSettings.Sounds[i] }), "Sound")),
        };
        root.Children.Add(UiRows.Section(p, "Reminders", rem.ToArray()));

        // calendars and accounts
        _calendarsHost = new StackPanel();
        FillCalendars(_calendarsHost, p);
        root.Children.Add(UiRows.Section(p, "Calendars and Accounts", _calendarsHost));

        // general
        var login = new SwitchControl(p, LoginItem.IsEnabled, on => { var problem = LoginItem.Set(on); if (problem != null) { MessageBox.Show(this, problem, "Calendar Desk"); } }, "Open at login");
        var live = new SwitchControl(p, LiveSetting.IsOn(_m.Ctx), on => { LiveSetting.Set(_m.Ctx, on); _m.Poll(RefreshGate.Trigger.Setup); }, "Live updates");
        var addr = new TextBox { Text = _m.IcsSource() ?? "", MinWidth = 210, Padding = new Thickness(6, 4, 6, 4), FontSize = 12.5, Background = Ui.Br(p.Button), Foreground = Ui.Br(p.Text), BorderBrush = Ui.Br(p.Border), CaretBrush = Ui.Br(p.Text) };
        System.Windows.Automation.AutomationProperties.SetName(addr, "Private calendar address");
        addr.LostFocus += (_, _) => { _m.SetIcsSource(addr.Text); _m.Poll(RefreshGate.Trigger.Setup); };
        var setup = Ui.Btn("Set Up Calendar Desk…", p.Text, p.Button, p.Hover, () => _showWelcome(), 12.5, null, null, 8, new Thickness(12, 5, 12, 6));
        var report = Ui.Btn("Report a Problem…", p.Text, p.Button, p.Hover, () => ReportWindow.ShowReport(_m), 12.5, null, null, 8, new Thickness(12, 5, 12, 6));
        System.Windows.Automation.AutomationProperties.SetAutomationId(report, "report-a-problem");
        var feedback = Ui.Btn("Send Feedback…", p.Text, p.Button, p.Hover, () => ReportWindow.ShowFeedbackChooser(_m), 12.5, null, null, 8, new Thickness(12, 5, 12, 6));
        System.Windows.Automation.AutomationProperties.SetAutomationId(feedback, "send-feedback");
        root.Children.Add(UiRows.Section(p, "Settings",
            UiRows.Setting(p, "Open at login", login),
            UiRows.Setting(p, "Live updates", live, "Your next meetings in the tray. Off: no meetings in the menu."),
            UiRows.Setting(p, "Private calendar address", addr, "Optional: a secret iCal address, used when live updates are off or paused."),
            UiRows.Setting(p, "Calendar window", setup, "Sign in to Google, or set the Calendar window up again."),
            UiRows.Setting(p, "Problems", report, "Shows what would be sent, with private details removed. Nothing is sent until you choose to."),
            UiRows.Setting(p, "Feedback", feedback, "Tell us what you think, on GitHub or in a message.")));

        // made by
        var links = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var (label, url) in new[] { ("Website", BrandLinks.SettingsWebsite), ("Follow on X", BrandLinks.SettingsX), ("GitHub", BrandLinks.SettingsGitHub) })
        { var b = Ui.Btn(label, p.Text, p.Button, p.Hover, () => _m.Pwa.OpenLink(url), 12.5, null, null, 8, new Thickness(12, 5, 12, 6)); b.Margin = new Thickness(0, 0, 8, 0); links.Children.Add(b); }
        root.Children.Add(UiRows.Section(p, "Made by " + Brand.Name, Ui.Text("More free apps for your PC.", 12.5, p.Secondary), new Border { Height = 8 }, links));

        Content = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = root };
    }

    // ---- the join shortcut: shows the combination, records a new one (Esc cancels), or switches off ----

    bool _recording;
    Action<Key, ModifierKeys>? _onRecordKey;
    /// <summary>The last combination that was not Off, kept for the life of the app so Off then On brings it back.</summary>
    static string? s_lastCombo;

    /// <summary>Saving a recorded combination or Off counts as the person's choice (so it is written to the file).</summary>
    public static ReminderSettings WithShortcut(ReminderSettings x, string v) => x.WithShortcut(v);

    void SetRecording(bool on) { _recording = on; _rc.SetRecording(on); }

    protected override void OnPreviewKeyDown(KeyEventArgs e)
    {
        if (_recording && _onRecordKey != null)
        {
            var key = e.Key == Key.System ? e.SystemKey : e.Key;
            if (key is Key.LeftCtrl or Key.RightCtrl or Key.LeftAlt or Key.RightAlt or Key.LeftShift or Key.RightShift or Key.LWin or Key.RWin or Key.None) { e.Handled = true; return; }   // wait for the real key
            e.Handled = true;
            _onRecordKey(key, Keyboard.Modifiers);
            return;
        }
        base.OnPreviewKeyDown(e);
    }

    /// <summary>A letter or digit of a pressed key, else null.</summary>
    public static char? KeyChar(Key k)
    {
        if (k >= Key.A && k <= Key.Z) return (char)('a' + (k - Key.A));
        if (k >= Key.D0 && k <= Key.D9) return (char)('0' + (k - Key.D0));
        if (k >= Key.NumPad0 && k <= Key.NumPad9) return (char)('0' + (k - Key.NumPad0));
        return null;
    }

    UIElement JoinShortcutRow(Theme.Palette p, string stored, Action<string> save)
    {
        string current = stored;
        if (stored != JoinShortcut.Off) s_lastCombo = stored;
        string lastCombo() => s_lastCombo ?? JoinShortcut.Default;
        string Label(string v) => v == JoinShortcut.Off ? "Off" : Shortcut.Parse(v)?.Label("windows") ?? v;
        var cap = new TextBlock { FontFamily = Theme.Font, FontSize = 12.5, Foreground = Ui.Br(p.Text), VerticalAlignment = VerticalAlignment.Center };
        var capBox = new Border { Padding = new Thickness(8, 3, 8, 4), CornerRadius = new CornerRadius(5), BorderThickness = new Thickness(1), BorderBrush = Ui.Br(p.Border), Child = cap, Margin = new Thickness(0, 0, 8, 0) };
        var feedback = Ui.Text("", 12, p.Secondary); feedback.Margin = new Thickness(0, 2, 0, 0); feedback.Visibility = Visibility.Collapsed;
        var off = new CheckBox { Content = "Off", IsChecked = stored == JoinShortcut.Off, VerticalAlignment = VerticalAlignment.Center, Foreground = Ui.Br(p.Text), Margin = new Thickness(10, 0, 0, 0) };
        System.Windows.Automation.AutomationProperties.SetName(off, "Join shortcut off");
        Button? change = null;
        void Note(string? t) { feedback.Text = t ?? ""; feedback.Visibility = string.IsNullOrEmpty(t) ? Visibility.Collapsed : Visibility.Visible; }
        void Refresh()
        {
            cap.Text = Label(current); capBox.Opacity = current == JoinShortcut.Off ? 0.5 : 1;
            if (change != null) change.IsEnabled = current != JoinShortcut.Off;
        }
        void Stop() { SetRecording(false); _onRecordKey = null; SetChangeText("Change…"); }
        void SetChangeText(string t) { if (change?.Content is Border b && b.Child is StackPanel sp && sp.Children[^1] is TextBlock tb) tb.Text = t; }
        change = Ui.Btn("Change…", p.Text, p.Button, p.Hover, () =>
        {
            if (_recording) { Stop(); Note(null); return; }
            SetRecording(true); Note(null); SetChangeText("Press keys…");
            _onRecordKey = (key, mods) =>
            {
                if (key == Key.Escape) { Stop(); Note(null); return; }
                var ch = KeyChar(key);
                var sc = ch is { } c ? new Shortcut(mods.HasFlag(ModifierKeys.Control), mods.HasFlag(ModifierKeys.Alt), mods.HasFlag(ModifierKeys.Shift), mods.HasFlag(ModifierKeys.Windows), c) : null;
                var check = JoinShortcut.Validate(sc, "windows");
                if (!check.Ok || sc == null) { Note(check.Message); return; }   // the old one stays; keep listening
                current = s_lastCombo = sc.Store; off.IsChecked = false; Refresh(); save(current);   // saved first: the hold then comes back with the new keys, never the old ones
                Stop(); Note(null);
            };
        }, 12.5, null, null, 8, new Thickness(12, 5, 12, 6));
        System.Windows.Automation.AutomationProperties.SetAutomationId(change, "join-shortcut-change");
        off.Click += (_, _) =>
        {
            if (_recording) { Stop(); Note(null); }
            current = off.IsChecked == true ? JoinShortcut.Off : lastCombo(); Refresh(); save(current);
        };
        Refresh();
        Deactivated += (_, _) => { if (_recording) { Stop(); Note(null); } };   // left for another window while it waited for keys: stop waiting, the shortcut is held again
        var controls = new StackPanel { Orientation = Orientation.Horizontal };
        controls.Children.Add(capBox); controls.Children.Add(change); controls.Children.Add(off);
        var host = new StackPanel();
        host.Children.Add(UiRows.Setting(p, "Join shortcut", controls, "Only during reminders."));
        host.Children.Add(feedback);
        return host;
    }

    static UIElement RowWithChips(Theme.Palette p, string label, Chips chips)
    {
        var sp = new StackPanel { Margin = new Thickness(0, 6, 0, 4) };
        var t = Ui.Text(label, 13.5, p.Text); t.Margin = new Thickness(0, 0, 0, 6); sp.Children.Add(t); sp.Children.Add(chips); return sp;
    }

    void FillCalendars(StackPanel host, Theme.Palette p)
    {
        host.Children.Clear();
        var accounts = _m.Registry.Accounts.Where(a => a.Address.Length > 0).ToList();
        if (accounts.Count == 0)
        {
            host.Children.Add(Ui.Text("No accounts yet. Sign in to Google in the Calendar window, and your calendars show here.", 12.5, p.Secondary));
        }
        foreach (var a in accounts)
        {
            var head = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 4, 0, 4) };
            head.Children.Add(Ui.Text(a.Address, 13.5, p.Text, FontWeights.SemiBold));
            head.Children.Add(Ui.Text("  Signed in", 12, p.Secondary));
            host.Children.Add(head);
            foreach (var c in a.Calendars)
            {
                var row = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 2, 0, 2) };
                var box = new CheckBox { IsChecked = _m.Registry.Choices.IsTicked(a.Address, c.Id), VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 8, 0) };
                System.Windows.Automation.AutomationProperties.SetName(box, c.Name);
                string addr = a.Address, id = c.Id;
                box.Click += (_, _) => { bool on = box.IsChecked == true; _m.Registry.Choices.SetTicked(addr, id, on); _m.CalendarTicked(on); };
                var dot = new System.Windows.Shapes.Ellipse { Width = 9, Height = 9, Margin = new Thickness(0, 0, 8, 0), Fill = Ui.Br(Theme.Safe(c.Color, "#8E8E93")), VerticalAlignment = VerticalAlignment.Center };
                row.Children.Add(box); row.Children.Add(dot); row.Children.Add(Ui.Text(c.Name, 13, p.Text, null, null, TextTrimming.CharacterEllipsis));
                host.Children.Add(row);
            }
        }
        var note = Ui.Text("A ticked calendar shows in the tray menu and reminds.", 12, p.Secondary); note.Margin = new Thickness(0, 8, 0, 6);
        host.Children.Add(note);
        host.Children.Add(Ui.Btn("Add Google Account…", p.Text, p.Button, p.Hover, () => _m.Pwa.OpenInCalendarApp(Url.Parse("https://accounts.google.com/AddSession?continue=https://calendar.google.com/calendar/")), 12.5, null, null, 8, new Thickness(12, 5, 12, 6)));
    }
}

using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using CalendarDesk.Core;
using Color = System.Windows.Media.Color;
using Orientation = System.Windows.Controls.Orientation;
using Button = System.Windows.Controls.Button;
using HorizontalAlignment = System.Windows.HorizontalAlignment;
using Cursors = System.Windows.Input.Cursors;

namespace CalendarDesk.Windows;

/// <summary>What the person did in a reminder window; the ReminderCenter acts on it.</summary>
public interface IReminderActions
{
    void Join(string key, bool fromCard);
    void OpenEvent(string key, bool fromCard);
    void Dismiss(IReadOnlyList<string> keys);
    void Details(string key);
    void OpenMenu();
    void Snooze();
    void FullSettings();
    void CardKey(string key);
    /// <summary>The label of the join shortcut while it is held (e.g. "Win+Alt+J"), else null.</summary>
    string? ShortcutHeld { get; }
    /// <summary>The label while another app holds the combination (the quiet line shows), else null.</summary>
    string? ShortcutTaken { get; }
    /// <summary>"Change…" on the quiet line: Settings at Reminders.</summary>
    void ShortcutChange();
}

static class Placement
{
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int cx, int cy, uint flags);
    static readonly IntPtr HWND_TOPMOST = new(-1);
    const uint SWP_NOACTIVATE = 0x10, SWP_SHOWWINDOW = 0x40;

    public static System.Windows.Forms.Screen ScreenInUse()
    {
        // the screen of the window in front, or where the mouse is (the Mac app uses the same two rules)
        return NativeMethods.GetCursorPos(out var p) ? System.Windows.Forms.Screen.FromPoint(p) : System.Windows.Forms.Screen.PrimaryScreen!;
    }

    public static void Move(Window w, int x, int y, int cx, int cy, bool noActivate)
    {
        var hwnd = new WindowInteropHelper(w).EnsureHandle();
        SetWindowPos(hwnd, HWND_TOPMOST, x, y, cx, cy, (noActivate ? SWP_NOACTIVATE : 0) | SWP_SHOWWINDOW);
    }

    public static double Scale(Window w) => VisualTreeHelper.GetDpi(w).DpiScaleX;
}

/// <summary>The corner notice: a borderless window at the bottom right above the taskbar (Windows' place for notifications), rounded like
/// Windows 11, always on top and never taking the focus. 360 wide; one row per meeting (3 at most) with its Join, Dismiss and a pill.</summary>
public sealed class NoticeWindow : Window
{
    readonly IReminderActions _actions;
    readonly Border _card = new();
    public const double Width360 = 360;
    public IReadOnlyList<ReminderRow> Rows { get; private set; } = Array.Empty<ReminderRow>();

    public NoticeWindow(IReminderActions actions)
    {
        _actions = actions;
        WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = System.Windows.Media.Brushes.Transparent; ShowInTaskbar = false; Topmost = true;
        ShowActivated = false; ResizeMode = ResizeMode.NoResize; SizeToContent = SizeToContent.Height; Width = Width360 + 28; Focusable = false;
        Title = "Calendar Desk reminder";
        Content = new Grid { Margin = new Thickness(14), Children = { _card } };
        _card.CornerRadius = new CornerRadius(16); _card.BorderThickness = new Thickness(1);
        _card.Effect = new DropShadowEffect { BlurRadius = 18, ShadowDepth = 4, Opacity = 0.28, Color = Colors.Black };
        SourceInitialized += (_, _) => NativeMethods.NoActivateToolWindow(this);
        System.Windows.Automation.AutomationProperties.SetName(this, "Calendar Desk reminder");
    }

    public void Show(IReadOnlyList<ReminderRow> rows, int more, int keysCount, bool dark)
    {
        Rows = rows;
        var p = Theme.Current(dark);
        _card.Background = Ui.Br(p.Card); _card.BorderBrush = Ui.Br(p.Border);
        var stack = new StackPanel();
        for (int i = 0; i < rows.Count; i++)
        {
            var r = rows[i];
            var body = new StackPanel { Margin = new Thickness(i == 0 ? 0 : 0, 0, 0, 0) };
            var head = new DockPanel { LastChildFill = true };
            var pill = Ui.Pill(r.Pill, r.Urgent ? Colors.White : p.Secondary, r.Urgent ? Theme.Red : p.Pill);
            DockPanel.SetDock(pill, Dock.Right); head.Children.Add(pill);
            head.Children.Add(Ui.Text(r.Title, 14, p.Text, FontWeights.SemiBold, null, TextTrimming.CharacterEllipsis));
            body.Children.Add(head);
            body.Children.Add(Ui.Text(r.Detail, 12, p.Secondary, null, null, TextTrimming.CharacterEllipsis));
            var buttons = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 8, 0, 0) };
            var key = r.Key;
            var cap = i == 0 ? _actions.ShortcutHeld : null;   // the held shortcut, as a key cap on the first row's button
            if (r.Service != null)
            {
                buttons.Children.Add(Ui.Btn("Join", Colors.White, p.Accent, Lighten(p.Accent), () => _actions.Join(key, false), 13, Ui.Glyph("video"), cap, 9, new Thickness(12, 5, 14, 6), Colors.White));
                buttons.Children.Add(new TextBlock { Text = r.Service, FontSize = 12, Foreground = Ui.Br(p.Secondary), VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(9, 0, 0, 0), FontFamily = Theme.Font });
            }
            else buttons.Children.Add(Ui.Btn("Open Event", Colors.White, p.Accent, Lighten(p.Accent), () => _actions.OpenEvent(key, false), 13, Ui.Glyph("calendar"), cap, 9, new Thickness(12, 5, 14, 6), Colors.White));
            var dismiss = Ui.Btn("Dismiss", p.Text, p.Button, p.Hover, () => _actions.Dismiss(new[] { key }), 13, null, null, 9, new Thickness(14, 5, 14, 6));
            var spacer = new DockPanel { LastChildFill = true };
            DockPanel.SetDock(dismiss, Dock.Right);
            var line = new DockPanel { Margin = new Thickness(0, 8, 0, 0) };
            DockPanel.SetDock(dismiss, Dock.Right); line.Children.Add(dismiss);
            buttons.Margin = new Thickness(0); line.Children.Add(buttons);
            body.Children.Add(line);
            var bar = new Border { Width = 4, CornerRadius = new CornerRadius(2), Background = Ui.Br(Theme.Safe(r.ColorHex)), Margin = new Thickness(0, 0, 11, 0) };
            var rowGrid = new Grid { Margin = new Thickness(0, i == 0 ? 0 : 10, 0, 0), Cursor = Cursors.Arrow };
            rowGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rowGrid.ColumnDefinitions.Add(new ColumnDefinition());
            Grid.SetColumn(body, 1); rowGrid.Children.Add(bar); rowGrid.Children.Add(body);
            rowGrid.MouseLeftButtonUp += (s, e) => { if (e.OriginalSource is not (Button or System.Windows.Controls.Primitives.ButtonBase) && !IsInButton(e.OriginalSource as DependencyObject)) _actions.Details(key); };
            if (i > 0) stack.Children.Add(new Border { Height = 1, Background = Ui.Br(p.Border), Margin = new Thickness(0, 10, 0, 0) });
            stack.Children.Add(rowGrid);
        }
        if (_actions.ShortcutTaken is { } taken) stack.Children.Add(TakenLine(taken, p, 12, HorizontalAlignment.Left, new Thickness(15, 8, 0, 0), _actions));
        if (more > 0) stack.Children.Add(MoreLink($"+{more} more · open the menu", p));
        if (rows.Count > 1 || more > 0)
            stack.Children.Add(new Border { Margin = new Thickness(0, 10, 0, 0), HorizontalAlignment = HorizontalAlignment.Right,
                Child = Ui.Btn("Dismiss All", p.Text, p.Button, p.Hover, () => _actions.Dismiss(Array.Empty<string>()), 12, null, null, 9, new Thickness(12, 4, 12, 5)) });
        _card.Padding = new Thickness(16, 14, 16, 14);
        _card.Child = stack;
        if (!IsVisible) { Opacity = 0; Show(); }
        UpdateLayout();
        Reposition();
        if (Opacity < 1) BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(160)));
    }

    internal static TextBlock TakenLine(string label, Theme.Palette p, double size, HorizontalAlignment align, Thickness margin, IReminderActions actions)
    {
        var t = new TextBlock { FontSize = size, FontFamily = Theme.Font, Foreground = Ui.Br(p.Secondary), Margin = margin, HorizontalAlignment = align, TextWrapping = TextWrapping.Wrap };
        t.Inlines.Add(label + " is used by another app · ");
        var change = new System.Windows.Documents.Run("Change…") { Foreground = Ui.Br(p.AccentText), Cursor = Cursors.Hand };
        change.MouseLeftButtonUp += (_, _) => actions.ShortcutChange();
        t.Inlines.Add(change);
        return t;
    }

    static bool IsInButton(DependencyObject? d)
    {
        while (d != null) { if (d is Button) return true; d = d is Visual or System.Windows.Media.Media3D.Visual3D ? VisualTreeHelper.GetParent(d) : LogicalTreeHelper.GetParent(d); }
        return false;
    }

    static Color Lighten(Color c) => Color.FromRgb((byte)Math.Min(255, c.R + 18), (byte)Math.Min(255, c.G + 18), (byte)Math.Min(255, c.B + 18));

    TextBlock MoreLink(string text, Theme.Palette p)
    {
        var t = Ui.Text(text, 12, p.AccentText); t.Margin = new Thickness(15, 8, 0, 0); t.Cursor = Cursors.Hand;
        t.MouseLeftButtonUp += (_, _) => _actions.OpenMenu();
        return t;
    }

    /// <summary>Bottom right of the work area (the screen minus the taskbar) of the screen in use, 12 px from the edges.</summary>
    public void Reposition()
    {
        var scr = Placement.ScreenInUse(); var wa = scr.WorkingArea;
        double s = Placement.Scale(this);
        int cx = (int)Math.Round(Width * s), cy = (int)Math.Round(ActualHeight * s);
        int margin = (int)Math.Round(12 * s) - (int)Math.Round(14 * s);   // the 14 DIP shadow margin sits inside the window
        Placement.Move(this, wa.Right - cx - margin, wa.Bottom - cy - margin, cx, cy, true);
    }

    public void Close(bool animate)
    {
        if (!IsVisible) return;
        var a = new DoubleAnimation(Opacity, 0, TimeSpan.FromMilliseconds(120));
        a.Completed += (_, _) => Hide();
        BeginAnimation(OpacityProperty, a);
    }
}

/// <summary>The full-screen reminder when a meeting starts: a window on every monitor, always on top, with the card (Join, Dismiss, Snooze, Settings).</summary>
public sealed class FullScreenWindow : Window
{
    readonly IReminderActions _actions;
    readonly DateTime _shownAt = DateTime.UtcNow;
    readonly System.Windows.Forms.Screen _screen;

    public FullScreenWindow(IReminderActions actions, System.Windows.Forms.Screen screen)
    {
        _actions = actions; _screen = screen;
        WindowStyle = WindowStyle.None; AllowsTransparency = true; ResizeMode = ResizeMode.NoResize; ShowInTaskbar = false; Topmost = true;
        Background = Ui.Br(Color.FromArgb(150, 12, 12, 16));
        WindowStartupLocation = WindowStartupLocation.Manual; Left = screen.Bounds.Left; Top = screen.Bounds.Top; Width = 800; Height = 600;
        Title = "Calendar Desk: meeting starting now";
        PreviewKeyDown += OnKey;
        System.Windows.Automation.AutomationProperties.SetName(this, "Calendar Desk: meeting starting now");
    }

    void OnKey(object s, KeyEventArgs e)
    {
        var name = e.Key switch { Key.Return or Key.Enter => "return", Key.Escape => "esc", Key.S => "s", Key.OemComma => ",", Key.D2 or Key.NumPad2 => "2", Key.D3 or Key.NumPad3 => "3", _ => null };
        if (name == null) return;
        e.Handled = true;
        _actions.CardKey(name);
    }

    public double SinceShown => (DateTime.UtcNow - _shownAt).TotalSeconds;

    public void Render(FullCard card, bool dark)
    {
        var p = Theme.Current(dark);
        var cardBox = new Border { CornerRadius = new CornerRadius(26), Background = Ui.Br(p.Card), BorderBrush = Ui.Br(p.Border), BorderThickness = new Thickness(1), Padding = new Thickness(48, 30, 48, 34),
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, MinWidth = 640, MaxWidth = 900,
            Effect = new DropShadowEffect { BlurRadius = 40, ShadowDepth = 10, Opacity = 0.4, Color = Colors.Black } };
        var col = new StackPanel { HorizontalAlignment = HorizontalAlignment.Stretch };
        var top = new Grid();
        var starting = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center };
        starting.Children.Add(new System.Windows.Shapes.Ellipse { Width = 14, Height = 14, Fill = Ui.Br(Theme.Red), Margin = new Thickness(0, 0, 10, 0), VerticalAlignment = VerticalAlignment.Center });
        starting.Children.Add(Ui.Text(card.Rows.Count > 1 ? $"{card.Rows.Count} MEETINGS STARTING NOW" : "STARTING NOW", 14, p.Secondary, FontWeights.SemiBold));
        top.Children.Add(starting);
        var settings = Ui.Btn("Settings", p.Secondary, Colors.Transparent, p.Hover, () => _actions.FullSettings(), 12, Ui.Glyph("gear"), ",", 8, new Thickness(8, 3, 8, 4), p.Secondary);
        settings.HorizontalAlignment = HorizontalAlignment.Right; settings.VerticalAlignment = VerticalAlignment.Top;
        top.Children.Add(settings);
        col.Children.Add(top);

        for (int i = 0; i < card.Rows.Count; i++)
        {
            var r = card.Rows[i]; var key = r.Key;
            var block = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, i == 0 ? 20 : 26, 0, 0) };
            var title = Ui.Text(r.Title, card.Rows.Count > 1 ? 30 : 46, p.Text, FontWeights.Bold, Theme.DisplayFont, TextTrimming.CharacterEllipsis);
            title.HorizontalAlignment = HorizontalAlignment.Center; title.TextAlignment = TextAlignment.Center;
            block.Children.Add(title);
            var when = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 10, 0, 0) };
            when.Children.Add(new Border { Width = 4, Height = 20, CornerRadius = new CornerRadius(2), Margin = new Thickness(0, 0, 9, 0), Background = Ui.Br(Theme.Safe(r.ColorHex)) });
            when.Children.Add(Ui.Text(r.Detail, 18, p.Secondary));
            block.Children.Add(when);
            var hint = i == 0 ? (_actions.ShortcutHeld ?? "Enter") : (i + 1).ToString();   // Enter still works; the cap shows the held shortcut
            Button go = r.Service != null
                ? Ui.Btn("Join " + r.Service, Colors.White, p.Accent, p.Accent with { A = 230 }, () => _actions.Join(key, true), 18, Ui.Glyph("video"), hint, 14, new Thickness(24, 11, 24, 12), Colors.White)
                : Ui.Btn("Open Event", Colors.White, p.Accent, p.Accent with { A = 230 }, () => _actions.OpenEvent(key, true), 18, Ui.Glyph("calendar"), hint, 14, new Thickness(24, 11, 24, 12), Colors.White);
            go.HorizontalAlignment = HorizontalAlignment.Center; go.Margin = new Thickness(0, 18, 0, 0);
            block.Children.Add(go);
            col.Children.Add(block);
        }
        if (card.More > 0) { var m = Ui.Text($"+{card.More} more · open the menu", 14, p.AccentText); m.HorizontalAlignment = HorizontalAlignment.Center; m.Margin = new Thickness(0, 16, 0, 0); m.Cursor = Cursors.Hand; m.MouseLeftButtonUp += (_, _) => _actions.OpenMenu(); col.Children.Add(m); }

        var bottom = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 22, 0, 0) };
        var keys = card.Rows.Select(r => r.Key).ToList();
        bottom.Children.Add(Ui.Btn(card.Rows.Count > 1 ? "Dismiss All" : "Dismiss", p.Text, p.Button, p.Hover, () => _actions.Dismiss(keys), 14, null, "Esc", 18, new Thickness(18, 8, 18, 9), p.Text));
        if (card.CanSnooze)
        {
            var sn = Ui.Btn("Snooze 1 minute", p.Secondary, Colors.Transparent, p.Hover, () => _actions.Snooze(), 14, Ui.Glyph("snooze"), "S", 18, new Thickness(16, 8, 16, 9), p.Secondary);
            sn.Margin = new Thickness(14, 0, 0, 0); bottom.Children.Add(sn);
        }
        col.Children.Add(bottom);
        if (_actions.ShortcutTaken is { } taken) col.Children.Add(NoticeWindow.TakenLine(taken, p, 13, HorizontalAlignment.Center, new Thickness(0, 16, 0, 0), _actions));
        cardBox.Child = col;
        Content = new Grid { Children = { cardBox } };
    }

    public void Cover()
    {
        var b = _screen.Bounds;
        Show();
        Placement.Move(this, b.Left, b.Top, b.Width, b.Height, false);
    }
}

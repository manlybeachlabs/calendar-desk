using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using Color = System.Windows.Media.Color;
using Orientation = System.Windows.Controls.Orientation;
using Button = System.Windows.Controls.Button;
using HorizontalAlignment = System.Windows.HorizontalAlignment;

namespace CalendarDesk.Windows;

/// <summary>A Windows 11 style switch (an on/off pill with a round thumb).</summary>
public sealed class SwitchControl : ToggleButton
{
    readonly Border _track = new() { Width = 40, Height = 20, CornerRadius = new CornerRadius(10), BorderThickness = new Thickness(1) };
    readonly System.Windows.Shapes.Ellipse _thumb = new() { Width = 12, Height = 12, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(3, 0, 0, 0) };
    readonly Theme.Palette _p;

    public SwitchControl(Theme.Palette p, bool on, Action<bool> changed, string name)
    {
        _p = p; Cursor = Cursors.Hand; Focusable = true; IsChecked = on;
        Template = new ControlTemplate(typeof(ToggleButton)) { VisualTree = new FrameworkElementFactory(typeof(ContentPresenter)) };
        _track.Child = _thumb; Content = _track;
        System.Windows.Automation.AutomationProperties.SetName(this, name);
        Checked += (_, _) => { Paint(); changed(true); }; Unchecked += (_, _) => { Paint(); changed(false); };
        Paint();
    }

    void Paint()
    {
        bool on = IsChecked == true;
        _track.Background = Ui.Br(on ? _p.Accent : Colors.Transparent);
        _track.BorderBrush = Ui.Br(on ? _p.Accent : _p.Secondary);
        _thumb.Fill = Ui.Br(on ? Colors.White : _p.Secondary);
        _thumb.Margin = new Thickness(on ? 23 : 3, 0, 0, 0);
        _thumb.Width = on ? 14 : 12; _thumb.Height = on ? 14 : 12;
        if (on) _thumb.Margin = new Thickness(22, 0, 0, 0);
    }
}

/// <summary>A row of choices where one is chosen (the "Remind me" and "Sound" settings).</summary>
public sealed class Chips : WrapPanel
{
    readonly List<(Border Box, TextBlock Label)> _items = new();
    readonly Theme.Palette _p;
    int _selected;

    public Chips(Theme.Palette p, IEnumerable<string> labels, int selected, Action<int> changed, string groupName)
    {
        _p = p; _selected = selected; Orientation = Orientation.Horizontal;
        int i = 0;
        foreach (var l in labels)
        {
            int idx = i++;
            var t = new TextBlock { Text = l, FontFamily = Theme.Font, FontSize = 12.5, VerticalAlignment = VerticalAlignment.Center };
            var b = new Border { CornerRadius = new CornerRadius(8), BorderThickness = new Thickness(1), Padding = new Thickness(11, 5, 11, 6), Margin = new Thickness(0, 0, 6, 6), Child = t, Cursor = Cursors.Hand, Focusable = true };
            b.MouseLeftButtonUp += (_, _) => { _selected = idx; Paint(); changed(idx); };
            b.KeyDown += (_, e) => { if (e.Key is Key.Space or Key.Return) { _selected = idx; Paint(); changed(idx); e.Handled = true; } };
            System.Windows.Automation.AutomationProperties.SetName(b, groupName + ": " + l);
            _items.Add((b, t)); Children.Add(b);
        }
        Paint();
    }

    void Paint()
    {
        for (int i = 0; i < _items.Count; i++)
        {
            bool on = i == _selected; var (b, t) = _items[i];
            b.Background = Ui.Br(on ? _p.Accent : _p.Button);
            b.BorderBrush = Ui.Br(on ? _p.Accent : _p.Border);
            t.Foreground = Ui.Br(on ? Colors.White : _p.Text);
            t.FontWeight = on ? FontWeights.SemiBold : FontWeights.Normal;
        }
    }
}

public static class UiRows
{
    /// <summary>A label on the left, a control at the right, an optional one-line note under it.</summary>
    public static UIElement Setting(Theme.Palette p, string label, UIElement control, string? note = null)
    {
        var g = new Grid { Margin = new Thickness(0, 6, 0, 6) };
        g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var left = new StackPanel();
        left.Children.Add(Ui.Text(label, 13.5, p.Text));
        if (note != null) { var n = Ui.Text(note, 12, p.Secondary); n.Margin = new Thickness(0, 2, 18, 0); left.Children.Add(n); }
        g.Children.Add(left);
        if (control is FrameworkElement fe) { fe.VerticalAlignment = VerticalAlignment.Top; fe.Margin = new Thickness(0, 2, 0, 0); }
        Grid.SetColumn(control, 1); g.Children.Add(control);
        return g;
    }

    public static UIElement Section(Theme.Palette p, string title, params UIElement[] rows)
    {
        var card = new Border { CornerRadius = new CornerRadius(12), Background = Ui.Br(p.Card), BorderBrush = Ui.Br(p.Border), BorderThickness = new Thickness(1), Padding = new Thickness(18, 12, 18, 12), Margin = new Thickness(0, 4, 0, 14) };
        var s = new StackPanel();
        foreach (var r in rows) s.Children.Add(r);
        card.Child = s;
        var outer = new StackPanel();
        var h = Ui.Text(title, 15, p.Text, FontWeights.SemiBold, Theme.DisplayFont); h.Margin = new Thickness(4, 8, 0, 4);
        outer.Children.Add(h); outer.Children.Add(card);
        return outer;
    }
}

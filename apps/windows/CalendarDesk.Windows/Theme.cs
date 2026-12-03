using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Microsoft.Win32;
using Color = System.Windows.Media.Color;
using Brushes = System.Windows.Media.Brushes;
using FontFamily = System.Windows.Media.FontFamily;
using Button = System.Windows.Controls.Button;
using Orientation = System.Windows.Controls.Orientation;

namespace CalendarDesk.Windows;

/// <summary>Light or dark, like Windows. The tray icon follows the taskbar's setting, Calendar Desk's windows follow the apps' setting.
/// NEXTCAL_THEME=light|dark forces the apps' theme, NEXTCAL_TASKBAR_THEME the taskbar's (tests and pictures).</summary>
public static class Theme
{
    static int Personalize(string name, int fallback)
    {
        try { return Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", name, fallback) is int i ? i : fallback; }
        catch (Exception e) when (e is System.Security.SecurityException or System.IO.IOException) { return fallback; }
    }

    public static bool AppsDark => Env.Get("NEXTCAL_THEME") is { } t ? t == "dark" : Personalize("AppsUseLightTheme", 1) == 0;
    public static bool TaskbarDark => Env.Get("NEXTCAL_TASKBAR_THEME") is { } t ? t == "dark" : Personalize("SystemUsesLightTheme", 0) == 0;

    public static Color C(string hex) => (Color)ColorConverter.ConvertFromString(hex);

    /// <summary>A calendar colour from outside ("#rrggbb", also without the #, or odd text): never throws, falls back to <paramref name="fallback"/>.</summary>
    public static Color Safe(string? hex, string fallback = "#4285F4")
    {
        var h = (hex ?? "").Trim(); if (!h.StartsWith('#')) h = "#" + h;
        try { if (h.Length == 7) return (Color)ColorConverter.ConvertFromString(h); } catch (FormatException) { }
        return (Color)ColorConverter.ConvertFromString(fallback);
    }
    public static SolidColorBrush B(string hex) { var b = new SolidColorBrush(C(hex)); b.Freeze(); return b; }

    // the Calendar Desk accent: purple #6450D5 in light, #7961E3 in dark; as link text on dark the lighter #A898F0
    public static Color Accent(bool dark) => C(dark ? "#7961E3" : "#6450D5");
    public static Color AccentText(bool dark) => C(dark ? "#A898F0" : "#6450D5");
    public static Color Red => C("#E5342F");

    public sealed record Palette(bool Dark, Color Window, Color Card, Color Text, Color Secondary, Color Pill, Color Button, Color Border, Color Accent, Color AccentText, Color Hover);

    public static Palette Current(bool? dark = null)
    {
        bool d = dark ?? AppsDark;
        return d
            ? new Palette(true, C("#202023"), C("#2B2B2F"), C("#F4F4F5"), C("#A6A6AD"), C("#3E3E44"), C("#46464D"), C("#4C4C53"), Accent(true), AccentText(true), C("#38383E"))
            : new Palette(false, C("#F3F3F5"), C("#FCFCFD"), C("#17171A"), C("#6C6C73"), C("#E6E6EA"), C("#E9E9ED"), C("#D3D3D8"), Accent(false), AccentText(false), C("#EDEDF1"));
    }

    public static readonly FontFamily Font = new("Segoe UI Variable Text, Segoe UI");
    public static readonly FontFamily DisplayFont = new("Segoe UI Variable Display, Segoe UI");
    public static readonly FontFamily Icons = new("Segoe Fluent Icons, Segoe MDL2 Assets");
}

/// <summary>Small building blocks for the code-only windows.</summary>
public static class Ui
{
    public static SolidColorBrush Br(Color c) { var b = new SolidColorBrush(c); b.Freeze(); return b; }

    public static TextBlock Text(string s, double size, Color color, FontWeight? weight = null, FontFamily? family = null, TextTrimming trim = TextTrimming.None)
        => new() { Text = s, FontSize = size, Foreground = Br(color), FontWeight = weight ?? FontWeights.Normal, FontFamily = family ?? Theme.Font, TextTrimming = trim, TextWrapping = trim == TextTrimming.None ? TextWrapping.Wrap : TextWrapping.NoWrap };

    public static Border Pill(string text, Color fg, Color bg, double size = 11)
        => new() { CornerRadius = new CornerRadius(100), Background = Br(bg), Padding = new Thickness(9, 2, 9, 3), Child = Text(text, size, fg, FontWeights.SemiBold), VerticalAlignment = VerticalAlignment.Center };

    /// <summary>A flat rounded button. <paramref name="hint"/> is a small key cap ("Esc", "Enter") shown inside.</summary>
    public static Button Btn(string text, Color fg, Color bg, Color hover, Action onClick, double size = 13, string? glyph = null, string? hint = null, double radius = 10, Thickness? pad = null, Color? hintColor = null)
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        if (glyph != null) row.Children.Add(new TextBlock { Text = glyph, FontFamily = Theme.Icons, FontSize = size + 1, Foreground = Br(fg), Margin = new Thickness(0, 1, 7, 0), VerticalAlignment = VerticalAlignment.Center });
        row.Children.Add(new TextBlock { Text = text, FontFamily = Theme.Font, FontSize = size, FontWeight = FontWeights.SemiBold, Foreground = Br(fg), VerticalAlignment = VerticalAlignment.Center });
        if (hint != null)
            row.Children.Add(new Border { Margin = new Thickness(9, 0, 0, 0), Padding = new Thickness(5, 0, 5, 1), CornerRadius = new CornerRadius(4), BorderThickness = new Thickness(1), BorderBrush = Br((hintColor ?? fg) with { A = 120 }),
                Child = new TextBlock { Text = hint, FontFamily = Theme.Font, FontSize = size - 3, Foreground = Br((hintColor ?? fg) with { A = 200 }), VerticalAlignment = VerticalAlignment.Center } });
        var chrome = new Border { CornerRadius = new CornerRadius(radius), Background = Br(bg), Padding = pad ?? new Thickness(14, 7, 14, 8), Child = row };
        var b = new Button { Content = chrome, Template = BareTemplate(), Cursor = Cursors.Hand, Focusable = true, FocusVisualStyle = null };
        chrome.MouseEnter += (_, _) => chrome.Background = Br(hover);
        chrome.MouseLeave += (_, _) => chrome.Background = Br(bg);
        b.Click += (_, _) => onClick();
        System.Windows.Automation.AutomationProperties.SetName(b, text);
        return b;
    }

    static ControlTemplate BareTemplate()
    {
        var t = new ControlTemplate(typeof(Button));
        var f = new FrameworkElementFactory(typeof(ContentPresenter));
        t.VisualTree = f; return t;
    }

    public static string Glyph(string name) => name switch
    {
        "video" => "", "gear" => "", "snooze" => "", "calendar" => "", "refresh" => "", "globe" => "", "power" => "",
        "link" => "", "doc" => "", "folder" => "", "table" => "", "play" => "", "check" => "", "code" => "", "person" => "", "close" => "",
        "arrow.clockwise" => "", "gearshape" => "", "person.badge.plus" => "", "chevron.left.forwardslash.chevron.right" => "",
        "arrow.down.circle" => "", "arrow.triangle.2.circlepath" => "", "doc.text" => "", "tablecells" => "", "play.rectangle" => "", "checklist" => "",
        _ => "",
    };

    public static void RoundCorners(Window w)
    {
        try
        {
            var hwnd = new System.Windows.Interop.WindowInteropHelper(w).EnsureHandle();
            int pref = 2;   // DWMWCP_ROUND
            NativeMethods.DwmSetWindowAttribute(hwnd, 33, ref pref, sizeof(int));
        }
        catch (Exception e) when (e is System.ComponentModel.Win32Exception or DllNotFoundException or EntryPointNotFoundException) { }
    }

    public static void RoundCornersHandle(IntPtr hwnd)
    {
        try { int pref = 2; NativeMethods.DwmSetWindowAttribute(hwnd, 33, ref pref, sizeof(int)); }
        catch (Exception e) when (e is System.ComponentModel.Win32Exception or DllNotFoundException or EntryPointNotFoundException) { }
    }

    public static void DarkTitleBar(Window w, bool dark)
    {
        try
        {
            var hwnd = new System.Windows.Interop.WindowInteropHelper(w).EnsureHandle();
            int v = dark ? 1 : 0;
            NativeMethods.DwmSetWindowAttribute(hwnd, 20, ref v, sizeof(int));
        }
        catch (Exception e) when (e is System.ComponentModel.Win32Exception or DllNotFoundException or EntryPointNotFoundException) { }
    }
}

internal static class NativeMethods
{
    [System.Runtime.InteropServices.DllImport("dwmapi.dll")] internal static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
    [System.Runtime.InteropServices.DllImport("user32.dll")] internal static extern int GetWindowLong(IntPtr hwnd, int index);
    [System.Runtime.InteropServices.DllImport("user32.dll")] internal static extern int SetWindowLong(IntPtr hwnd, int index, int value);
    [System.Runtime.InteropServices.DllImport("user32.dll")] internal static extern bool SetForegroundWindow(IntPtr hwnd);
    [System.Runtime.InteropServices.DllImport("user32.dll")] internal static extern bool GetCursorPos(out System.Drawing.Point p);

    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool AttachThreadInput(uint from, uint to, bool attach);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr hwnd);
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();

    /// <summary>Takes the keyboard focus for a window that has to be answered at once (the full-screen reminder): Windows only lets the
    /// foreground app do that, so this joins the foreground thread's input for a moment.</summary>
    internal static void ForceForeground(Window w)
    {
        var hwnd = new System.Windows.Interop.WindowInteropHelper(w).EnsureHandle();
        var fg = GetForegroundWindow();
        uint fgThread = fg == IntPtr.Zero ? 0 : GetWindowThreadProcessId(fg, out _), me = GetCurrentThreadId();
        if (fgThread != 0 && fgThread != me) AttachThreadInput(fgThread, me, true);
        BringWindowToTop(hwnd); SetForegroundWindow(hwnd);
        if (fgThread != 0 && fgThread != me) AttachThreadInput(fgThread, me, false);
        w.Activate(); w.Focus();
    }

    internal const int GWL_EXSTYLE = -20, WS_EX_TOOLWINDOW = 0x80, WS_EX_NOACTIVATE = 0x08000000;

    internal static void NoActivateToolWindow(Window w)
    {
        var hwnd = new System.Windows.Interop.WindowInteropHelper(w).EnsureHandle();
        SetWindowLong(hwnd, GWL_EXSTYLE, GetWindowLong(hwnd, GWL_EXSTYLE) | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE);
    }
}

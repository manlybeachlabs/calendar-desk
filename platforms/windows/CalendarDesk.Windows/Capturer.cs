using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Threading;

namespace CalendarDesk.Windows;

/// <summary>Real screenshots of the app's own windows, for the test pictures (never of anyone else's window): the screen is copied after the
/// window is up, and the app quits. Used by `CalendarDesk --capture menu|notice|full|settings|welcome|welcome-signin &lt;png&gt; [delay ms] [--dark]`.</summary>
static class Capturer
{
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr hwnd, int attr, out RECT rect, int size);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int Left, Top, Right, Bottom; }

    /// <summary>A plain window of our own over the work area (not over the taskbar), so a picture of a menu or a window holds nothing of anyone else's.
    /// `CalendarDesk --backdrop` shows it for real-click tests; it is never part of the product's behaviour.</summary>
    public static Window Backdrop(bool dark)
    {
        var wa = System.Windows.Forms.Screen.PrimaryScreen!.WorkingArea;
        var w = new Window
        {
            WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize, ShowInTaskbar = false, WindowStartupLocation = WindowStartupLocation.Manual, Width = 800, Height = 600,
            Background = new System.Windows.Media.LinearGradientBrush(dark ? System.Windows.Media.Color.FromRgb(38, 40, 52) : System.Windows.Media.Color.FromRgb(188, 200, 222), dark ? System.Windows.Media.Color.FromRgb(18, 18, 24) : System.Windows.Media.Color.FromRgb(236, 232, 244), 60),
            Title = "Calendar Desk test backdrop",
        };
        w.Show();
        var hwnd = new System.Windows.Interop.WindowInteropHelper(w).Handle;
        SetWindowPos(hwnd, IntPtr.Zero, wa.Left, wa.Top, wa.Width, wa.Height, 0x0010 /* no activate */ | 0x0040);
        return w;
    }

    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int cx, int cy, uint flags);

    public static void Schedule(System.Windows.Application app, AppModel m, ReminderCenter rc, TrayController tray, string what, string png, int delayMs, bool dark)
    {
        // a plain backdrop of our own behind every picture, so a screenshot never holds anyone else's window
        var backdrop = new Window
        {
            WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize, ShowInTaskbar = false, WindowStartupLocation = WindowStartupLocation.Manual,
            Left = System.Windows.Forms.Screen.PrimaryScreen!.Bounds.Left, Top = System.Windows.Forms.Screen.PrimaryScreen.Bounds.Top, Width = 800, Height = 600,
            Background = new System.Windows.Media.LinearGradientBrush(dark ? System.Windows.Media.Color.FromRgb(38, 40, 52) : System.Windows.Media.Color.FromRgb(188, 200, 222), dark ? System.Windows.Media.Color.FromRgb(18, 18, 24) : System.Windows.Media.Color.FromRgb(236, 232, 244), 60),
            Title = "Calendar Desk test backdrop", Topmost = true,
        };
        backdrop.Show();
        var bb = System.Windows.Forms.Screen.PrimaryScreen.Bounds;
        Placement.Move(backdrop, bb.Left, bb.Top, bb.Width, bb.Height, false);
        var t = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(Math.Max(200, delayMs / 3)) };
        bool opened = false;
        t.Tick += (_, _) =>
        {
            if (!opened)
            {
                opened = true;
                switch (what)
                {
                    case "menu": ShowMenuAt(tray, NativeCursor()); break;
                    case "settings": SettingsWindow.ShowSettings(m, rc, () => WelcomeWindow.ShowWelcome(m, true, dark), dark); break;
                    case "welcome": WelcomeWindow.ShowWelcome(m, false, dark, WelcomeWindow.Stage.Install); break;
                    case "welcome-signin": WelcomeWindow.ShowWelcome(m, false, dark, WelcomeWindow.Stage.SignIn); break;
                }
                t.Interval = TimeSpan.FromMilliseconds(delayMs);
                return;
            }
            t.Stop();
            try { Take(what, png, tray); } catch (Exception e) when (e is ExternalException or IOException or InvalidOperationException) { Env.Log("capture failed: " + e.GetType().Name); }
            app.Shutdown();
        };
        t.Start();
    }

    static System.Windows.Forms.Form? _owner;

    /// <summary>The menu closes at once when nothing of ours is in front: a tiny invisible form takes the focus first, as a click on the icon does.</summary>
    static void ShowMenuAt(TrayController tray, System.Drawing.Point p)
    {
        _owner = new System.Windows.Forms.Form { FormBorderStyle = System.Windows.Forms.FormBorderStyle.None, ShowInTaskbar = false, StartPosition = System.Windows.Forms.FormStartPosition.Manual, Location = p, Size = new System.Drawing.Size(1, 1), Opacity = 0.01, TopMost = true };
        _owner.Show(); _owner.Activate();
        tray.Menu.Opening += (_, e) => Env.Log("menu opening cancel=" + e.Cancel);
        tray.Menu.Opened += (_, _) => Env.Log("menu opened");
        tray.Menu.Show(_owner, new System.Drawing.Point(0, 0));
        Env.Log("after Show: visible=" + tray.Menu.Visible + " items=" + tray.Menu.Items.Count);
    }

    static System.Drawing.Point NativeCursor()
    {
        var wa = System.Windows.Forms.Screen.PrimaryScreen!.WorkingArea;
        return new System.Drawing.Point(wa.Right - 440, wa.Bottom - 760);   // the tray menu opens at the bottom right, like a click on the icon
    }

    static void Take(string what, string png, TrayController tray)
    {
        var scr = System.Windows.Forms.Screen.PrimaryScreen!;
        Rectangle r;
        switch (what)
        {
            case "full": r = scr.Bounds; break;
            case "notice": { var wa = scr.WorkingArea; r = new Rectangle(wa.Right - 760, wa.Bottom - 520, 760, 520); break; }
            case "menu": Env.Log($"capture: menu visible={tray.Menu.Visible} bounds={tray.Menu.Bounds} screen={scr.Bounds} dpi={tray.Menu.DeviceDpi}"); r = Rectangle.Inflate(tray.Menu.Bounds, 14, 14); break;
            default: r = WindowRect(what); break;
        }
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(png))!);
        using var bmp = new Bitmap(r.Width, r.Height);
        using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(r.Location, System.Drawing.Point.Empty, r.Size);
        bmp.Save(png, ImageFormat.Png);
    }

    static Rectangle WindowRect(string what)
    {
        var w = System.Windows.Application.Current.Windows.OfType<Window>().FirstOrDefault(x => x.IsVisible && x is SettingsWindow or WelcomeWindow);
        if (w == null) return System.Windows.Forms.Screen.PrimaryScreen!.Bounds;
        var hwnd = new System.Windows.Interop.WindowInteropHelper(w).Handle;
        DwmGetWindowAttribute(hwnd, 9, out var rc, Marshal.SizeOf<RECT>());
        return Rectangle.FromLTRB(rc.Left, rc.Top, rc.Right, rc.Bottom);
    }
}

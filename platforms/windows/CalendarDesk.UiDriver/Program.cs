using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Automation;

namespace CalendarDesk.UiDriver;

/// <summary>Real mouse and keyboard for the GUI tests of Calendar Desk, on this PC's interactive desktop. It only ever looks for and clicks
/// Calendar Desk's own things: its tray icon (by name), and elements inside windows of the Calendar Desk process.
///   UiDriver tray-find                     list our tray icon (taskbar and overflow flyout) with its tooltip name and rectangle
///   UiDriver tray-click [left|right]       real click on our tray icon (opens the overflow flyout first when the icon is hidden there)
///   UiDriver click "<window title>" "<element name>"   real click on a named element of a Calendar Desk window
///   UiDriver key <name>...                 real key presses: ENTER ESC S COMMA 2 3 TAB SPACE CTRL+R ...
///   UiDriver shot <png> [x y w h]          copy the screen (or a rectangle) to a picture
///   UiDriver elements "<window title>"     list the named elements of one of our windows
///   UiDriver wait "<window title>" [ms]    wait for a window of ours
/// </summary>
public static class Program
{
    const string OurPrefix = "Calendar Desk";

    public static int Main(string[] args)
    {
        if (args.Length == 0) { Console.WriteLine("see the summary in Program.cs"); return 2; }
        switch (args[0])
        {
            case "tray-find": return TrayFind(true);
            case "tray-click": _shellClicks = true; return TrayClick(args.Length > 1 && args[1] == "right");
            case "click": return ClickElement(args[1], args[2]);
            case "elements": return Elements(args[1]);
            case "key": foreach (var k in args.Skip(1)) { Key(k); Thread.Sleep(120); } return 0;
            case "shot": return Shot(args);
            case "wait": return Wait(args[1], args.Length > 2 ? int.Parse(args[2]) : 5000) ? 0 : 1;
            case "menu-shot": return MenuShot(args[1]);
            case "menu-items": return MenuItems();
            case "menu-click": return MenuClick(args[1], args.Length > 2 && args[2] == "join");
            case "at":
                {
                    var e = AutomationElement.FromPoint(new System.Windows.Point(int.Parse(args[1]), int.Parse(args[2])));
                    var w = TreeWalker.ControlViewWalker; int depth = 0;
                    for (var c = e; c != null && depth < 6; c = w.GetParent(c), depth++)
                    { using var pr = System.Diagnostics.Process.GetProcessById(c.Current.ProcessId); Console.WriteLine($"{new string(' ', depth)}{pr.ProcessName} | {c.Current.ControlType.ProgrammaticName} | {c.Current.ClassName} | {SafeName(c)}"); }
                    return 0;
                }
            case "pwa-window": return PwaWindow(args[1], args.Length > 2 ? args[2] : null);
            case "taskbar-buttons": return TaskbarButtons(args.Length > 1 ? args[1] : "Calendar");
            case "kill-pwa":   // ends only the Firefox processes that run from firefoxpwa's own runtime folder (the Calendar window this test set up)
                {
                    var root = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "firefoxpwa", "runtime");
                    using var s = new System.Management.ManagementObjectSearcher("SELECT ProcessId, ExecutablePath FROM Win32_Process WHERE Name = 'firefox.exe'");
                    foreach (var o in s.Get())
                        if ((o["ExecutablePath"]?.ToString() ?? "").StartsWith(root, StringComparison.OrdinalIgnoreCase))
                        { try { System.Diagnostics.Process.GetProcessById(Convert.ToInt32(o["ProcessId"])).Kill(); Console.WriteLine("ended " + o["ProcessId"]); } catch (Exception e) when (e is ArgumentException or InvalidOperationException) { } }
                    return 0;
                }
            case "window-shot":   // a picture of one of our windows, only when it is in front (nothing else can be in the rectangle then)
                {
                    var w = OurWindow(args[1]); if (w == null) { Console.WriteLine("no window: " + args[1]); return 1; }
                    var r = w.Current.BoundingRectangle;
                    // the exact visible frame (the rectangle UI Automation gives includes the invisible resize border, where other windows can show)
                    var hw = new IntPtr(w.Current.NativeWindowHandle);
                    if (DwmGetWindowAttribute(hw, 9, out var fr, Marshal.SizeOf<RECT>()) == 0) r = new System.Windows.Rect(fr.Left + 2, fr.Top + 2, fr.Right - fr.Left - 4, fr.Bottom - fr.Top - 4);
                    foreach (var pt in new[] { new System.Windows.Point(r.X + 12, r.Y + 12), new System.Windows.Point(r.Right - 12, r.Y + 12), new System.Windows.Point(r.X + 12, r.Bottom - 12), new System.Windows.Point(r.Right - 12, r.Bottom - 12), new System.Windows.Point(r.X + r.Width / 2, r.Y + r.Height / 2) })
                        if (!Ours((int)pt.X, (int)pt.Y, null)) { Console.WriteLine("REFUSED: another window covers part of " + args[1]); return 3; }
                    return Shot(new[] { "shot", args[2], ((int)r.X).ToString(), ((int)r.Y).ToString(), ((int)r.Width).ToString(), ((int)r.Height).ToString() });
                }
            case "tray-icon-shot":   // our own tray icon only (its rectangle), enlarged; opens the hidden-icons flyout first when needed
                {
                    _shellClicks = true;
                    var icon = OurTrayIcons().FirstOrDefault(i => !i.Current.IsOffscreen && !i.Current.BoundingRectangle.IsEmpty);
                    if (icon == null)
                    {
                        var ch = Chevron(); if (ch == null) { Console.WriteLine("no icon"); return 1; }
                        ClickCenter(ch.Current.BoundingRectangle, false, ch); Thread.Sleep(900);
                        icon = OurTrayIcons().FirstOrDefault(i => !i.Current.IsOffscreen);
                        if (icon == null) { Console.WriteLine("our icon is not in the flyout"); return 1; }
                    }
                    var r = icon.Current.BoundingRectangle; int scale = args.Length > 2 ? int.Parse(args[2]) : 6;
                    int side = (int)Math.Min(r.Width, r.Height); int ix = (int)(r.X + (r.Width - side) / 2), iy = (int)(r.Y + (r.Height - side) / 2);
                    using var bmp = new Bitmap(side, side);
                    using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(new Point(ix, iy), Point.Empty, new Size(side, side));
                    using var big = new Bitmap(side * scale, side * scale);
                    using (var g = Graphics.FromImage(big)) { g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor; g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.Half; g.DrawImage(bmp, 0, 0, side * scale, side * scale); }
                    big.Save(args[1], ImageFormat.Png);
                    Console.WriteLine("tooltip: " + SafeName(icon));
                    return 0;
                }
            case "tray-name":   // the tooltip of our tray icon, as Windows reads it
                {
                    var icon = OurTrayIcons().FirstOrDefault(); if (icon == null) { Console.WriteLine("(no icon in the taskbar tray; hidden-icons flyout is closed)"); return 1; }
                    Console.WriteLine(SafeName(icon)); return 0;
                }
            case "compose":   // compose <out.png> <label left> <left.png> <label right> <right.png> [height]: two pictures side by side at one height, each with its caption
                {
                    int h = args.Length > 6 ? int.Parse(args[6]) : 720;
                    using var a = new Bitmap(args[3]); using var b = new Bitmap(args[5]);
                    int wa = (int)Math.Round(a.Width * (double)h / a.Height), wb = (int)Math.Round(b.Width * (double)h / b.Height), cap = 44, gap = 24;
                    using var o = new Bitmap(wa + wb + gap * 3, h + cap + gap * 2);
                    using var g = Graphics.FromImage(o);
                    g.Clear(Color.FromArgb(246, 246, 248)); g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic; g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
                    using var f = new Font("Segoe UI Semibold", 15f, FontStyle.Regular, GraphicsUnit.Pixel); using var br = new SolidBrush(Color.FromArgb(40, 40, 46));
                    g.DrawString(args[2], f, br, gap, gap + 8); g.DrawString(args[4], f, br, gap * 2 + wa, gap + 8);
                    g.DrawImage(a, gap, gap + cap, wa, h); g.DrawImage(b, gap * 2 + wa, gap + cap, wb, h);
                    o.Save(args[1], ImageFormat.Png); return 0;
                }
            case "crop":   // crop <in.png> <out.png> x y w h
                {
                    using var src = new Bitmap(args[1]); var r = new Rectangle(int.Parse(args[3]), int.Parse(args[4]), int.Parse(args[5]), int.Parse(args[6]));
                    using var dst = src.Clone(r, src.PixelFormat); dst.Save(args[2], ImageFormat.Png); return 0;
                }
            case "move": Move(int.Parse(args[1]), int.Parse(args[2])); return 0;
            default: Console.WriteLine("unknown command"); return 2;
        }
    }

    // ---- finding our own things ----

    static IEnumerable<AutomationElement> OurTrayIcons()
    {
        var root = AutomationElement.RootElement;
        var found = new List<AutomationElement>();
        foreach (var cls in new[] { "Shell_TrayWnd", "NotifyIconOverflowWindow", "TopLevelWindowForOverflowXamlIsland" })
        {
            var top = root.FindAll(TreeScope.Children, new PropertyCondition(AutomationElement.ClassNameProperty, cls));
            foreach (AutomationElement w in top)
                foreach (AutomationElement e in w.FindAll(TreeScope.Descendants, new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Button)))
                {
                    string n = SafeName(e);
                    if (!n.Contains("running window") && (n == OurPrefix || n.StartsWith(OurPrefix + ":", StringComparison.OrdinalIgnoreCase))) found.Add(e);   // our tray icon: its tooltip starts with the app name
                }
        }
        return found;
    }

    static string SafeName(AutomationElement e) { try { return e.Current.Name ?? ""; } catch (ElementNotAvailableException) { return ""; } }

    static int TrayFind(bool print)
    {
        var icons = OurTrayIcons().ToList();
        if (print) foreach (var i in icons) Console.WriteLine($"{SafeName(i)} | {i.Current.BoundingRectangle}");
        if (icons.Count == 0 && print) Console.WriteLine("(our icon is not in the taskbar tray; it may sit in the hidden-icons flyout)");
        return icons.Count > 0 ? 0 : 1;
    }

    static AutomationElement? Chevron()
    {
        var root = AutomationElement.RootElement;
        var tray = root.FindFirst(TreeScope.Children, new PropertyCondition(AutomationElement.ClassNameProperty, "Shell_TrayWnd"));
        if (tray == null) return null;
        foreach (AutomationElement e in tray.FindAll(TreeScope.Descendants, new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Button)))
        {
            var n = SafeName(e);
            if (n.Contains("Show Hidden Icons", StringComparison.OrdinalIgnoreCase) || n.Contains("hidden icons", StringComparison.OrdinalIgnoreCase)) return e;
        }
        return null;
    }

    static int TrayClick(bool right)
    {
        var icon = OurTrayIcons().FirstOrDefault(i => !i.Current.BoundingRectangle.IsEmpty && i.Current.BoundingRectangle.Width > 0 && !i.Current.IsOffscreen);
        if (icon == null)
        {
            var ch = Chevron();
            if (ch == null) { Console.WriteLine("no icon and no hidden-icons button"); return 1; }
            ClickCenter(ch.Current.BoundingRectangle, false, ch);
            Thread.Sleep(900);
            icon = OurTrayIcons().FirstOrDefault(i => !i.Current.IsOffscreen);
            if (icon == null) { Console.WriteLine("our icon is not in the flyout"); return 1; }
        }
        Console.WriteLine("clicking " + SafeName(icon));
        ClickCenter(icon.Current.BoundingRectangle, right, icon);
        return 0;
    }

    static AutomationElement? OurWindow(string title)
    {
        var uid = Environment.ProcessId;
        foreach (AutomationElement w in AutomationElement.RootElement.FindAll(TreeScope.Children, Condition.TrueCondition))
        {
            try
            {
                if (!SafeName(w).Contains(title, StringComparison.OrdinalIgnoreCase)) continue;
                var pid = w.Current.ProcessId;
                using var p = System.Diagnostics.Process.GetProcessById(pid);
                if (p.ProcessName.Equals("CalendarDesk", StringComparison.OrdinalIgnoreCase)) return w;   // only windows of Calendar Desk itself
            }
            catch (Exception e) when (e is ElementNotAvailableException or ArgumentException or InvalidOperationException) { }
        }
        return null;
    }

    static bool Wait(string title, int ms)
    {
        var end = DateTime.UtcNow.AddMilliseconds(ms);
        while (DateTime.UtcNow < end) { if (OurWindow(title) != null) return true; Thread.Sleep(150); }
        Console.WriteLine("no window: " + title); return false;
    }

    static int Elements(string title)
    {
        var w = OurWindow(title); if (w == null) { Console.WriteLine("no window: " + title); return 1; }
        foreach (AutomationElement e in w.FindAll(TreeScope.Descendants, Condition.TrueCondition))
        {
            var n = SafeName(e); if (n.Length > 0) Console.WriteLine($"{e.Current.ControlType.ProgrammaticName.Replace("ControlType.", "")} | {n} | {e.Current.BoundingRectangle}");
        }
        return 0;
    }

    static int ClickElement(string title, string name)
    {
        var w = OurWindow(title); if (w == null) { Console.WriteLine("no window: " + title); return 1; }
        foreach (AutomationElement e in w.FindAll(TreeScope.Descendants, Condition.TrueCondition))
            if (SafeName(e).Equals(name, StringComparison.OrdinalIgnoreCase) && !e.Current.BoundingRectangle.IsEmpty)
            { ClickCenter(e.Current.BoundingRectangle, false); Console.WriteLine("clicked " + name); return 0; }
        Console.WriteLine("no element: " + name); return 1;
    }

    // ---- real input ----

    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] inputs, int size);
    [StructLayout(LayoutKind.Sequential)] struct INPUT { public uint type; public InputUnion u; }
    [StructLayout(LayoutKind.Explicit)] struct InputUnion { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
    [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx, dy; public uint mouseData, flags, time; public IntPtr extra; }
    [StructLayout(LayoutKind.Sequential)] struct KEYBDINPUT { public ushort vk, scan; public uint flags, time; public IntPtr extra; }

    static void Move(int x, int y) { SetCursorPos(x, y); }

    /// <summary>A click goes out only when the thing under the pointer is ours: an element of a Calendar Desk process, or (for the tray) a
    /// taskbar button that is our icon or the hidden-icons button. Anything else (another program's window in front) refuses the click.</summary>
    static bool Ours(int x, int y, AutomationElement? expected)
    {
        try
        {
            var e = AutomationElement.FromPoint(new System.Windows.Point(x, y));
            if (e == null) return false;
            using var p = System.Diagnostics.Process.GetProcessById(e.Current.ProcessId);
            if (p.ProcessName.Equals("CalendarDesk", StringComparison.OrdinalIgnoreCase)) return true;
            // the tray: the thing under the pointer must be the very button we looked up (or a part of it), nothing else
            var walker = TreeWalker.ControlViewWalker;
            for (var cur = e; cur != null; cur = walker.GetParent(cur))
            {
                if (expected != null && Automation.Compare(cur, expected)) return true;
                if (cur.Current.ControlType == ControlType.Window || cur.Equals(AutomationElement.RootElement)) break;
            }
            // the Windows 11 taskbar answers for its buttons with its own pane: accept that (it is always on top of other windows) when the point
            // lies inside the rectangle of the button we looked up
            if (expected != null && p.ProcessName.Equals("explorer", StringComparison.OrdinalIgnoreCase) && e.Current.ClassName is "Shell_TrayWnd" or "TopLevelWindowForOverflowXamlIsland" or "NotifyIconOverflowWindow"
                && expected.Current.BoundingRectangle.Contains(new System.Windows.Point(x, y))) return true;
            return false;
        }
        catch (Exception ex) when (ex is ElementNotAvailableException or ArgumentException or InvalidOperationException) { return false; }
    }

    static bool _shellClicks;

    static void ClickCenter(System.Windows.Rect r, bool right, AutomationElement? expected = null)
    {
        int x = (int)(r.X + r.Width / 2), y = (int)(r.Y + r.Height / 2);
        if (!Ours(x, y, expected)) { Console.WriteLine($"REFUSED: something else is at {x},{y}, not clicking"); Environment.ExitCode = 3; return; }
        SetCursorPos(x, y); Thread.Sleep(250);
        uint down = right ? 0x0008u : 0x0002u, up = right ? 0x0010u : 0x0004u;
        var i = new INPUT[2];
        i[0].type = 0; i[0].u.mi.flags = down; i[1].type = 0; i[1].u.mi.flags = up;
        SendInput(1, new[] { i[0] }, Marshal.SizeOf<INPUT>()); Thread.Sleep(60); SendInput(1, new[] { i[1] }, Marshal.SizeOf<INPUT>());
    }

    static readonly Dictionary<string, ushort> Keys = new(StringComparer.OrdinalIgnoreCase)
    {
        ["ENTER"] = 0x0D, ["ESC"] = 0x1B, ["TAB"] = 0x09, ["SPACE"] = 0x20, ["COMMA"] = 0xBC, ["S"] = 0x53, ["2"] = 0x32, ["3"] = 0x33, ["R"] = 0x52, ["Q"] = 0x51, ["J"] = 0x4A, ["O"] = 0x4F,
        ["DOWN"] = 0x28, ["UP"] = 0x26, ["CTRL"] = 0x11, ["SHIFT"] = 0x10, ["ALT"] = 0x12,
    };

    static void Key(string spec)
    {
        var parts = spec.Split('+'); var codes = parts.Select(p => Keys.TryGetValue(p, out var c) ? c : throw new ArgumentException("key " + p)).ToList();
        foreach (var c in codes) SendKey(c, false);
        foreach (var c in Enumerable.Reverse(codes)) SendKey(c, true);
    }

    static void SendKey(ushort vk, bool up)
    {
        var i = new INPUT { type = 1 }; i.u.ki.vk = vk; i.u.ki.flags = up ? 2u : 0u;
        SendInput(1, new[] { i }, Marshal.SizeOf<INPUT>());
    }

    /// <summary>Calendar Desk's own open menu (a top-level popup of the CalendarDesk process).</summary>
    static AutomationElement? OurMenu()
    {
        foreach (AutomationElement w in AutomationElement.RootElement.FindAll(TreeScope.Children, Condition.TrueCondition))
        {
            try
            {
                using var p = System.Diagnostics.Process.GetProcessById(w.Current.ProcessId);
                if (!p.ProcessName.Equals("CalendarDesk", StringComparison.OrdinalIgnoreCase)) continue;
                var r = w.Current.BoundingRectangle;
                if (r.Width > 250 && r.Height > 120 && !w.Current.IsOffscreen && (w.Current.ControlType == ControlType.Menu || w.Current.ClassName.StartsWith("WindowsForms10") || w.Current.ClassName.Contains("Menu"))) return w;
            }
            catch (Exception e) when (e is ElementNotAvailableException or ArgumentException or InvalidOperationException) { }
        }
        return null;
    }

    /// <summary>The Calendar window of this app: top-level windows of the firefox.exe processes started for our site (FFPWA-&lt;id&gt; on their command line).</summary>
    static int PwaWindow(string siteId, string? png)
    {
        var pids = new HashSet<int>();
        using (var s = new System.Management.ManagementObjectSearcher("SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name = 'firefox.exe'"))
            foreach (var o in s.Get()) if ((o["CommandLine"]?.ToString() ?? "").Contains("FFPWA-" + siteId)) pids.Add(Convert.ToInt32(o["ProcessId"]));
        bool any = false;
        foreach (AutomationElement w in AutomationElement.RootElement.FindAll(TreeScope.Children, Condition.TrueCondition))
        {
            try
            {
                if (!pids.Contains(w.Current.ProcessId)) continue;
                var r = w.Current.BoundingRectangle; if (r.Width < 200 || r.IsEmpty) continue;
                any = true; Console.WriteLine($"{SafeName(w)} | {w.Current.ClassName} | {r}");
                if (png != null)
                {
                    var hw = new IntPtr(w.Current.NativeWindowHandle);
                    if (DwmGetWindowAttribute(hw, 9, out var fr, Marshal.SizeOf<RECT>()) == 0) r = new System.Windows.Rect(fr.Left + 2, fr.Top + 2, fr.Right - fr.Left - 4, fr.Bottom - fr.Top - 4);
                    bool front = true;
                    foreach (var pt in new[] { new System.Windows.Point(r.X + 20, r.Y + 20), new System.Windows.Point(r.Right - 20, r.Y + 20), new System.Windows.Point(r.X + 20, r.Bottom - 20), new System.Windows.Point(r.Right - 20, r.Bottom - 20), new System.Windows.Point(r.X + r.Width / 2, r.Y + r.Height / 2) })
                    { var at = AutomationElement.FromPoint(pt); if (at == null || !pids.Contains(at.Current.ProcessId)) front = false; }
                    if (!front) { Console.WriteLine("REFUSED: another window covers part of the Calendar window"); return 3; }
                    Shot(new[] { "shot", png, ((int)r.X).ToString(), ((int)r.Y).ToString(), ((int)r.Width).ToString(), ((int)r.Height).ToString() });
                }
            }
            catch (ElementNotAvailableException) { }
        }
        if (!any) Console.WriteLine("no Calendar window");
        return any ? 0 : 1;
    }

    /// <summary>Taskbar buttons whose name contains the given text (to see the Calendar window's own taskbar button).</summary>
    static int TaskbarButtons(string like)
    {
        var tray = AutomationElement.RootElement.FindFirst(TreeScope.Children, new PropertyCondition(AutomationElement.ClassNameProperty, "Shell_TrayWnd"));
        if (tray == null) { Console.WriteLine("no taskbar"); return 1; }
        foreach (AutomationElement e in tray.FindAll(TreeScope.Descendants, new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Button)))
        { var n = SafeName(e); if (n.Contains(like, StringComparison.OrdinalIgnoreCase)) Console.WriteLine($"{n} | {e.Current.AutomationId} | {e.Current.BoundingRectangle}"); }
        return 0;
    }

    static int MenuItems()
    {
        var m = OurMenu(); if (m == null) { Console.WriteLine("no menu is open"); return 1; }
        foreach (AutomationElement e in m.FindAll(TreeScope.Descendants, Condition.TrueCondition)) { var n = SafeName(e); if (n.Length > 0) Console.WriteLine(n); }
        return 0;
    }

    /// <summary>A real click on a row of our open menu, matched by the start of its name; "join" clicks the Join pill at the right end of the row.</summary>
    static int MenuClick(string name, bool pill)
    {
        var m = OurMenu(); if (m == null) { Console.WriteLine("no menu is open"); return 1; }
        foreach (AutomationElement e in m.FindAll(TreeScope.Descendants, Condition.TrueCondition))
        {
            var n = SafeName(e);
            if (n.Length == 0 || !n.Contains(name, StringComparison.OrdinalIgnoreCase)) continue;
            var r = e.Current.BoundingRectangle; if (r.IsEmpty) continue;
            if (pill) r = new System.Windows.Rect(r.Right - 45, r.Y, 20, r.Height);
            ClickCenter(r, false); Console.WriteLine("clicked " + n + (pill ? " (Join)" : "")); return 0;
        }
        Console.WriteLine("no row: " + name); return 1;
    }

    static int MenuShot(string png)
    {
        var m = OurMenu(); if (m == null) { Console.WriteLine("no menu is open"); return 1; }
        // the pointer goes onto the (disabled) day header so no row is highlighted and no tooltip shows
        foreach (AutomationElement e in m.FindAll(TreeScope.Descendants, Condition.TrueCondition))
            if (SafeName(e).StartsWith("Today", StringComparison.OrdinalIgnoreCase) && !e.Current.BoundingRectangle.IsEmpty) { var hr = e.Current.BoundingRectangle; Move((int)(hr.X + hr.Width / 2), (int)(hr.Y + hr.Height / 2)); break; }
        Thread.Sleep(900);
        var r = m.Current.BoundingRectangle;
        return Shot(new[] { "shot", png, ((int)r.X - 6).ToString(), ((int)r.Y - 6).ToString(), ((int)r.Width + 12).ToString(), ((int)r.Height + 6).ToString() });
    }

    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr hwnd, int attr, out RECT rect, int size);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int Left, Top, Right, Bottom; }

    static int Shot(string[] a)
    {
        var png = a[1];
        var scr = System.Windows.Forms.Screen.PrimaryScreen!.Bounds;
        var r = a.Length >= 6 ? new Rectangle(int.Parse(a[2]), int.Parse(a[3]), int.Parse(a[4]), int.Parse(a[5])) : scr;
        using var bmp = new Bitmap(r.Width, r.Height);
        using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(r.Location, Point.Empty, r.Size);
        bmp.Save(png, ImageFormat.Png); return 0;
    }
}

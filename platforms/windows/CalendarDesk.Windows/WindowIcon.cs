using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;

namespace CalendarDesk.Windows;

/// <summary>Windows plumbing for the date icon of the Calendar window: finding its window, changing the icon of its shortcuts (Start menu,
/// taskbar pin), the window's own icon, the overlay badge on its taskbar button, and the title.</summary>
public static class WindowIcon
{
    // ---- finding the Calendar window ----

    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, IntPtr w, IntPtr l, uint flags, uint timeout, out IntPtr result);
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
    [DllImport("user32.dll")] static extern int GetSystemMetricsForDpi(int index, uint dpi);
    [DllImport("shell32.dll")] static extern void SHChangeNotify(int evt, uint flags, IntPtr a, IntPtr b);

    const uint WM_SETICON = 0x0080; const int SM_CXICON = 11, SM_CXSMICON = 49;

    /// <summary>The top-level windows of one web app (their Firefox process carries FFPWA-&lt;site id&gt; on its command line).</summary>
    public static List<IntPtr> FindWindows(string siteId)
    {
        var result = new List<IntPtr>(); var mine = new Dictionary<uint, bool>();
        EnumWindows((h, _) =>
        {
            if (!IsWindowVisible(h)) return true;
            var cls = new StringBuilder(64); GetClassName(h, cls, 64);
            if (cls.ToString() != "MozillaWindowClass") return true;
            GetWindowThreadProcessId(h, out var pid);
            if (!mine.TryGetValue(pid, out var ok))
            {
                try { ok = Pwa.CommandLineOf(Process.GetProcessById((int)pid)).Contains("FFPWA-" + siteId); } catch (Exception e) when (e is ArgumentException or InvalidOperationException or System.ComponentModel.Win32Exception) { ok = false; }
                mine[pid] = ok;
            }
            if (ok) result.Add(h);
            return true;
        }, IntPtr.Zero);
        return result;
    }

    public static string TitleOf(IntPtr h) { var s = new StringBuilder(512); GetWindowText(h, s, 512); return s.ToString(); }

    // ---- icons made from the .ico bytes ----

    /// <summary>An HICON (the caller destroys it with <see cref="Free"/>) from PNG bytes.</summary>
    public static IntPtr HIcon(byte[] png) { using var ms = new MemoryStream(png); using var bmp = new Bitmap(ms); return bmp.GetHicon(); }
    public static void Free(IntPtr h) { if (h != IntPtr.Zero) DestroyIcon(h); }

    // ---- (c) the window's own icon: WM_SETICON sent to the window, which is owned by another process ----

    /// <summary>Gives the window this icon (taskbar button and title bar). The icons stay alive for as long as the window uses them: they are returned
    /// so the caller keeps them and frees the previous pair.</summary>
    public static (IntPtr Big, IntPtr Small) SetWindowIcon(IntPtr hwnd, Func<int, byte[]> png)
    {
        uint dpi = GetDpiForWindow(hwnd); if (dpi == 0) dpi = 96;
        IntPtr big = HIcon(png(GetSystemMetricsForDpi(SM_CXICON, dpi))), small = HIcon(png(GetSystemMetricsForDpi(SM_CXSMICON, dpi)));
        SendMessageTimeout(hwnd, WM_SETICON, (IntPtr)1, big, 2, 2000, out _);
        SendMessageTimeout(hwnd, WM_SETICON, (IntPtr)0, small, 2, 2000, out _);
        return (big, small);
    }

    // ---- (b) the overlay badge on the taskbar button: ITaskbarList3 ----

    [ComImport, Guid("56FDF344-FD6D-11d0-958A-006097C9A090"), ClassInterface(ClassInterfaceType.None)] class TaskbarList { }

    [ComImport, Guid("ea1afb91-9e28-4b86-90e9-9e9f8a5eefaf"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ITaskbarList3
    {
        // ITaskbarList
        [PreserveSig] int HrInit();
        [PreserveSig] int AddTab(IntPtr h); [PreserveSig] int DeleteTab(IntPtr h); [PreserveSig] int ActivateTab(IntPtr h); [PreserveSig] int SetActiveAlt(IntPtr h);
        // ITaskbarList2
        [PreserveSig] int MarkFullscreenWindow(IntPtr h, [MarshalAs(UnmanagedType.Bool)] bool full);
        // ITaskbarList3
        [PreserveSig] int SetProgressValue(IntPtr h, ulong done, ulong total);
        [PreserveSig] int SetProgressState(IntPtr h, int flags);
        [PreserveSig] int RegisterTab(IntPtr tab, IntPtr owner);
        [PreserveSig] int UnregisterTab(IntPtr tab);
        [PreserveSig] int SetTabOrder(IntPtr tab, IntPtr before);
        [PreserveSig] int SetTabActive(IntPtr tab, IntPtr owner, uint reserved);
        [PreserveSig] int ThumbBarAddButtons(IntPtr h, uint n, IntPtr buttons);
        [PreserveSig] int ThumbBarUpdateButtons(IntPtr h, uint n, IntPtr buttons);
        [PreserveSig] int ThumbBarSetImageList(IntPtr h, IntPtr list);
        [PreserveSig] int SetOverlayIcon(IntPtr h, IntPtr icon, [MarshalAs(UnmanagedType.LPWStr)] string? description);
        [PreserveSig] int SetThumbnailTooltip(IntPtr h, [MarshalAs(UnmanagedType.LPWStr)] string tip);
        [PreserveSig] int SetThumbnailClip(IntPtr h, IntPtr clip);
    }

    /// <summary>The overlay badge (small picture on the corner of the taskbar button). Returns the HRESULT; 0 is success. The caller keeps the icon alive.</summary>
    public static int SetOverlay(IntPtr hwnd, IntPtr icon, string description)
    {
        var tb = (ITaskbarList3)new TaskbarList();
        int hr = tb.HrInit(); if (hr != 0) return hr;
        return tb.SetOverlayIcon(hwnd, icon, description);
    }

    // ---- (a) the shortcuts: icon of the Start menu entry and of a taskbar pin, keeping their other properties (the AppUserModelID) ----

    [ComImport, Guid("00021401-0000-0000-C000-000000000046")] class ShellLink { }

    [ComImport, Guid("000214F9-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellLinkW
    {
        void GetPath([MarshalAs(UnmanagedType.LPWStr)] StringBuilder f, int n, IntPtr fd, uint flags);
        void GetIDList(out IntPtr p); void SetIDList(IntPtr p);
        void GetDescription([MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n); void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string s);
        void GetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n); void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string s);
        void GetArguments([MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n); void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string s);
        void GetHotkey(out short k); void SetHotkey(short k);
        void GetShowCmd(out int c); void SetShowCmd(int c);
        void GetIconLocation([MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n, out int index);
        void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string s, int index);
        void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string s, uint r);
        void Resolve(IntPtr h, uint f);
        void SetPath([MarshalAs(UnmanagedType.LPWStr)] string s);
    }

    [ComImport, Guid("0000010b-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPersistFile
    {
        void GetClassID(out Guid g); [PreserveSig] int IsDirty();
        void Load([MarshalAs(UnmanagedType.LPWStr)] string f, uint mode);
        void Save([MarshalAs(UnmanagedType.LPWStr)] string? f, [MarshalAs(UnmanagedType.Bool)] bool remember);
        void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string f); void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string f);
    }

    [StructLayout(LayoutKind.Sequential, Pack = 4)] struct PropertyKey { public Guid Fmtid; public uint Pid; }
    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore { void GetCount(out uint c); void GetAt(uint i, out PropertyKey k); [PreserveSig] int GetValue(ref PropertyKey k, IntPtr v); void SetValue(ref PropertyKey k, IntPtr v); void Commit(); }

    // PROPVARIANT is 16 bytes (24 on x64): a VT_LPWSTR (31) value is read here by hand
    [DllImport("ole32.dll")] static extern int PropVariantClear(IntPtr v);

    static readonly Guid AumidFmt = new("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");   // System.AppUserModel.ID, pid 5

    /// <summary>The AppUserModelID of a .lnk (null when none), and its icon, target.</summary>
    public static (string? Aumid, string Target, string Icon, int Index, string Args) ReadLink(string lnk)
    {
        var link = (IShellLinkW)new ShellLink(); ((IPersistFile)link).Load(lnk, 0);
        var t = new StringBuilder(520); link.GetPath(t, 520, IntPtr.Zero, 0);
        var ar = new StringBuilder(1024); link.GetArguments(ar, 1024);
        var ic = new StringBuilder(520); link.GetIconLocation(ic, 520, out var idx);
        string? aumid = null;
        var ps = (IPropertyStore)link; var key = new PropertyKey { Fmtid = AumidFmt, Pid = 5 };
        IntPtr pv = Marshal.AllocCoTaskMem(24);
        try
        {
            for (int i = 0; i < 24; i++) Marshal.WriteByte(pv, i, 0);
            int hrv = ps.GetValue(ref key, pv); if (Environment.GetEnvironmentVariable("NEXTCAL_DEBUG_AUMID") != null) Console.WriteLine($"   aumid hr {hrv:X} vt {Marshal.ReadInt16(pv)}"); if (hrv == 0 && Marshal.ReadInt16(pv) == 31) aumid = Marshal.PtrToStringUni(Marshal.ReadIntPtr(pv, 8));
            PropVariantClear(pv);
        }
        finally { Marshal.FreeCoTaskMem(pv); }
        return (aumid, t.ToString(), ic.ToString(), idx, ar.ToString());
    }

    /// <summary>Points a .lnk at another icon file, saving in place (the other properties, the AppUserModelID among them, stay).</summary>
    public static void SetLinkIcon(string lnk, string iconFile)
    {
        var link = (IShellLinkW)new ShellLink(); var pf = (IPersistFile)link;
        pf.Load(lnk, 2);   // STGM_READWRITE
        link.SetIconLocation(iconFile, 0);
        pf.Save(lnk, true);
    }

    /// <summary>The shortcuts of one web app: the Start menu entry and a taskbar pin (found by the site id in their arguments).</summary>
    public static List<string> LinksOf(string siteId)
    {
        var folders = new[]
        {
            Environment.GetFolderPath(Environment.SpecialFolder.Programs),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), @"Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar"),
        };
        var found = new List<string>();
        foreach (var f in folders.Where(Directory.Exists))
            foreach (var l in Directory.EnumerateFiles(f, "*.lnk", SearchOption.AllDirectories))
            {
                try { { var r = ReadLink(l); if (r.Aumid?.EndsWith(siteId, StringComparison.Ordinal) == true || r.Args.Contains(siteId, StringComparison.Ordinal)) found.Add(l); } } catch (Exception e) when (e is COMException or IOException or UnauthorizedAccessException) { }
            }
        return found;
    }

    /// <summary>Tells Explorer and the taskbar that icons changed (SHCNE_ASSOCCHANGED, SHCNF_IDLIST).</summary>
    public static void NotifyIconsChanged() => SHChangeNotify(0x08000000, 0, IntPtr.Zero, IntPtr.Zero);
}

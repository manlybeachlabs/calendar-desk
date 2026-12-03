using System.Runtime.InteropServices;
namespace CalendarDesk.Linux;

/// <summary>The few native calls GTK 4 does not offer: moving a window on X11, and wlr-layer-shell (KDE, wlroots) through libgtk4-layer-shell when present.</summary>
public static class Native
{
    [DllImport("libgtk-4.so.1")] static extern IntPtr gtk_native_get_surface(IntPtr native);
    [DllImport("libgtk-4.so.1")] static extern IntPtr gdk_x11_surface_get_xid(IntPtr surface);
    [DllImport("libgtk-4.so.1")] static extern IntPtr gdk_x11_display_get_xdisplay(IntPtr display);
    [DllImport("libgtk-4.so.1")] static extern IntPtr gtk_widget_get_display(IntPtr widget);
    [DllImport("libX11.so.6")] static extern int XMoveWindow(IntPtr display, IntPtr window, int x, int y);
    [DllImport("libX11.so.6")] static extern int XFlush(IntPtr display);

    [DllImport("libc", EntryPoint = "setenv")] static extern int setenv([MarshalAs(UnmanagedType.LPUTF8Str)] string name, [MarshalAs(UnmanagedType.LPUTF8Str)] string value, int overwrite);
    /// <summary>Set an environment variable for native libraries (Environment.SetEnvironmentVariable only changes the managed copy).</summary>
    public static void SetNativeEnv(string name, string value) { try { setenv(name, value, 1); } catch { } }

    /// <summary>Place a mapped toplevel at x,y (X11 only).</summary>
    public static bool MoveOnX11(Gtk.Window w, int x, int y)
    {
        try
        {
            var surface = gtk_native_get_surface(w.Handle.DangerousGetHandle());
            var xid = gdk_x11_surface_get_xid(surface);
            var xd = gdk_x11_display_get_xdisplay(gtk_widget_get_display(w.Handle.DangerousGetHandle()));
            XMoveWindow(xd, xid, x, y); XFlush(xd);
            return true;
        }
        catch { return false; }
    }

    const string LayerLib = "libgtk4-layer-shell.so.0";
    [DllImport(LayerLib)] static extern void gtk_layer_init_for_window(IntPtr window);
    [DllImport(LayerLib)] static extern void gtk_layer_set_layer(IntPtr window, int layer);
    [DllImport(LayerLib)] static extern void gtk_layer_set_anchor(IntPtr window, int edge, bool anchor);
    [DllImport(LayerLib)] static extern void gtk_layer_set_margin(IntPtr window, int edge, int margin);
    [DllImport(LayerLib)] static extern bool gtk_layer_is_supported();

    public static bool LayerShellAvailable
    {
        get { try { return gtk_layer_is_supported(); } catch { return false; } }
    }
    /// <summary>Top-right corner overlay with a margin. Call before the window is shown.</summary>
    public static bool PinTopRight(Gtk.Window w, int margin)
    {
        try
        {
            var h = w.Handle.DangerousGetHandle();
            gtk_layer_init_for_window(h); gtk_layer_set_layer(h, 3);
            gtk_layer_set_anchor(h, 1, true); gtk_layer_set_anchor(h, 2, true);
            gtk_layer_set_margin(h, 1, margin); gtk_layer_set_margin(h, 2, margin);
            return true;
        }
        catch { return false; }
    }
}

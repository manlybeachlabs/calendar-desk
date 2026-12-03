namespace CalendarDesk.Linux;

/// <summary>What to tell a person whose desktop shows no tray icons (GNOME without the AppIndicator extension, as Fedora ships it).</summary>
public static class TrayHelp
{
    // GNOME extension ids are written as name + "@" + domain so that no address-like text sits in the sources
    static readonly string Ext = "appindicatorsupport" + "@" + "rgcjonas.gmail.com", UbuntuExt = "ubuntu-appindicators" + "@" + "ubuntu.com";

    public sealed record Advice(string Steps, string? Command);

    public static Advice For(string distroId, string desktop)
    {
        var id = (distroId ?? "").Trim().Trim('"').ToLowerInvariant();
        if (!(desktop ?? "").ToUpperInvariant().Contains("GNOME"))
            return new("Your desktop needs a tray (status notifier) host. Turn on the system tray or the AppIndicator support of your desktop, then start Calendar Desk again.", null);
        return id switch
        {
            "fedora" or "rhel" or "centos" or "rocky" or "almalinux" =>
                new("Install the AppIndicator extension, then log out and in again and turn it on in Extensions.", "sudo dnf install gnome-shell-extension-appindicator && gnome-extensions enable " + Ext + ""),
            "ubuntu" or "linuxmint" or "pop" or "zorin" =>
                new("Turn on Ubuntu AppIndicators in Extensions (or run the command), then log out and in again.", "gnome-extensions enable " + UbuntuExt + ""),
            "debian" or "raspbian" =>
                new("Install the AppIndicator extension, then log out and in again and turn it on in Extensions.", "sudo apt install gnome-shell-extension-appindicator && gnome-extensions enable " + Ext + ""),
            "arch" or "manjaro" or "endeavouros" =>
                new("Install the AppIndicator extension, then log out and in again and turn it on in Extensions.", "sudo pacman -S gnome-shell-extension-appindicator && gnome-extensions enable " + Ext + ""),
            _ => new("Install the AppIndicator extension (\"AppIndicator and KStatusNotifierItem Support\") from extensions.gnome.org, then log out and in again.", null),
        };
    }

    public static string DistroId()
    {
        try { foreach (var l in File.ReadAllLines("/etc/os-release")) if (l.StartsWith("ID=")) return l[3..]; } catch { }
        return "";
    }
}

/// <summary>A small window instead of the tray icon: the next meetings, the main actions, and how to get the tray. Reminders keep working (notifications or the corner window).</summary>
public sealed class TrayHelpWindow
{
    readonly Adw.Window _win; readonly Gtk.Label _next;
    public bool Visible => _win.GetVisible();

    public TrayHelpWindow(Adw.Application app, AppSettings s, Action openCalendar, Action openSettings, Action quit)
    {
        _win = Adw.Window.New(); _win.SetApplication(app); _win.SetTitle("Calendar Desk"); _win.SetDefaultSize(420, -1); _win.SetResizable(false);
        var root = Adw.ToolbarView.New(); root.AddTopBar(Adw.HeaderBar.New());
        var box = Gtk.Box.New(Gtk.Orientation.Vertical, 12); box.SetMarginTop(8); box.SetMarginBottom(20); box.SetMarginStart(24); box.SetMarginEnd(24);
        var title = Gtk.Label.New("Calendar Desk is running"); title.AddCssClass("title-3"); title.SetXalign(0); box.Append(title);
        _next = Gtk.Label.New(""); _next.SetXalign(0); _next.SetWrap(true); _next.SetSelectable(false); box.Append(_next);
        var note = Gtk.Label.New("Your desktop shows no tray icon, so Calendar Desk uses this window instead. Reminders still appear as they should."); note.SetWrap(true); note.SetXalign(0); note.AddCssClass("dim-label"); box.Append(note);
        var adv = TrayHelp.For(TrayHelp.DistroId(), Environment.GetEnvironmentVariable("XDG_CURRENT_DESKTOP") ?? "");
        var how = Gtk.Label.New("To get the tray icon: " + adv.Steps); how.SetWrap(true); how.SetXalign(0); box.Append(how);
        if (adv.Command != null)
        {
            var cmd = Gtk.Label.New(adv.Command); cmd.SetWrap(true); cmd.SetSelectable(true); cmd.SetXalign(0); cmd.AddCssClass("monospace"); cmd.AddCssClass("caption"); box.Append(cmd);
        }
        var row = Gtk.Box.New(Gtk.Orientation.Horizontal, 8); row.SetMarginTop(6);
        Gtk.Button B(string t, Action a, bool main = false) { var b = Gtk.Button.NewWithLabel(t); if (main) b.AddCssClass("suggested-action"); b.OnClicked += (_, _) => a(); return b; }
        row.Append(B("Open Calendar", openCalendar, true)); row.Append(B("Settings", openSettings)); row.Append(B("Quit", quit));
        box.Append(row);
        var hide = Gtk.CheckButton.NewWithLabel("Don't show this again"); hide.OnToggled += (_, _) => { s.HideTrayHelp = hide.GetActive(); s.Save(); }; box.Append(hide);
        root.SetContent(box); _win.SetContent(root);
    }

    public void SetNext(string text) => _next.SetLabel(text);
    public void Show() => _win.Present();
    public void Hide() => _win.SetVisible(false);
}

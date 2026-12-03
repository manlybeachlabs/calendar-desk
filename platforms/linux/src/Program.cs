using CalendarDesk.Linux;
using CalendarDesk.Linux.Tray;

var app = Adw.Application.New("com.manlybeachlabs.CalendarDesk", Gio.ApplicationFlags.HandlesCommandLine);
IAgenda agenda = new FakeAgenda();
StatusNotifier? tray = null;
IReadOnlyList<Meeting> events = new List<Meeting>();
DateTime? updated = null; string? error = null;
var ui = SynchronizationContext.Current;

string IconDir()
{
    var env = Environment.GetEnvironmentVariable("CALDESK_ICON_DIR"); if (env != null) return env;
    foreach (var d in new[] { Path.Combine(AppContext.BaseDirectory, "icons"), "/usr/share/calendar-desk/icons", Path.Combine(AppContext.BaseDirectory, "../../../../data/icons") })
        if (Directory.Exists(d)) return Path.GetFullPath(d);
    return "";
}

void Refresh()
{
    var now = agenda.Now;
    var r = agenda.Load(now.Date, now.Date.AddDays(2));
    if (r.Meetings != null) { events = r.Meetings; updated = DateTime.Now; }
    error = r.Problem;
    Rebuild();
}

void Rebuild()
{
    if (tray == null) return;
    var now = agenda.Now;
    var timed = events.Where(e => !e.AllDay).ToList();
    var current = timed.Where(e => e.Start <= now && e.End > now).OrderBy(e => e.Start).FirstOrDefault();
    var next = timed.Where(e => e.Start > now && e.Start.Date == now.Date).OrderBy(e => e.Start).FirstOrDefault();
    var look = MenuBuilder.BarLook(updated != null, error, current, next, now);
    tray.SetLook(new TrayLook(look.icon, look.title, look.tooltip.Length > 0 ? look.tooltip : look.title, false));
    tray.SetMenu(MenuBuilder.Build(events, error, updated, now, new MenuBuilder.Actions(
        OpenJoin: u => Gtk.Functions.ShowUri(null, u, 0),
        OpenLink: u => Gtk.Functions.ShowUri(null, u, 0),
        OpenEvent: _ => { },
        Refresh: Refresh,
        OpenCalendar: () => { },
        Settings: () => { },
        Quit: () => app.Quit())));
}

app.OnCommandLine += (s, e) => { app.Activate(); return 0; };
app.OnActivate += (s, e) =>
{
    if (tray != null) return;
    app.Hold();
    tray = new StatusNotifier(IconDir(), SynchronizationContext.Current ?? new SynchronizationContext());
    tray.MenuAboutToShow += Rebuild;
    tray.StartAsync().ContinueWith(t => { if (t.IsFaulted) Console.Error.WriteLine(t.Exception); });
    Refresh();
    GLib.Functions.TimeoutAdd(0, 20000, () => { Rebuild(); return true; });
};
return app.RunWithSynchronizationContext(null);

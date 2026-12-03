namespace CalendarDesk.Linux;

/// <summary>Settings &amp; More: reminders, calendars and accounts, general (open at login, live updates), links. GNOME style (libadwaita preferences).</summary>
public sealed class SettingsWindow
{
    public static Adw.PreferencesWindow Build(Adw.Application app, AppSettings s, IReadOnlyList<Meeting> events, string reminderMode, Action onChanged, Action<string> openUri, Action signIn)
    {
        var win = Adw.PreferencesWindow.New(); win.SetApplication(app); win.SetTitle("Settings"); win.SetDefaultSize(560, 720); win.SetSearchEnabled(false);
        var page = Adw.PreferencesPage.New();

        // Reminders
        var rem = Adw.PreferencesGroup.New(); rem.SetTitle("Reminders");
        var lead = Adw.ComboRow.New(); lead.SetTitle("Remind me");
        lead.SetModel(Gtk.StringList.New(AppSettings.LeadChoices.Select(c => c.Title).ToArray()));
        lead.SetSelected((uint)Math.Max(0, Array.FindIndex(AppSettings.LeadChoices, c => c.Minutes == s.LeadMinutes)));
        lead.OnNotify += (_, e) => { if (e.Pspec.GetName() == "selected") { s.LeadMinutes = AppSettings.LeadChoices[lead.GetSelected()].Minutes; s.Save(); onChanged(); } };
        rem.Add(lead);
        rem.Add(Toggle("Animate the tray icon 1 minute before and at the start", "Stops when you click the tray icon. Works even with the notice off.", s.AnimateTray, v => { s.AnimateTray = v; s.Save(); onChanged(); }));
        rem.Add(Toggle("Cover the screen when a meeting starts", "On unless you turn it off. Keys: Join (Return), Dismiss (Esc), Snooze (S), Settings (,).", s.CoverScreen, v => { s.CoverScreen = v; s.Save(); onChanged(); }));
        rem.Add(Toggle("Not while my microphone is in use (show the notice instead)", null, s.NotWhileMic, v => { s.NotWhileMic = v; s.Save(); onChanged(); }));
        var how = Adw.ActionRow.New(); how.SetTitle("The notice appears as"); how.SetSubtitle(reminderMode == "corner window" ? "A small window at the top right." : "A desktop notification with Join and Dismiss (GNOME on Wayland cannot place app windows).");
        rem.Add(how);
        page.Add(rem);

        // Calendars and accounts
        var cal = Adw.PreferencesGroup.New(); cal.SetTitle("Calendars and accounts"); cal.SetDescription("Tick the calendars whose meetings you want in the menu and in reminders.");
        foreach (var g in events.GroupBy(e => e.Account))
        {
            var exp = Adw.ExpanderRow.New(); exp.SetTitle(g.Key); exp.SetSubtitle("Google");
            foreach (var c in g.Select(e => e.CalendarName).Distinct())
            {
                var id = g.Key + "|" + c;
                exp.AddRow(Toggle(c, null, !s.CalendarTicks.TryGetValue(id, out var on) || on, v => { s.CalendarTicks[id] = v; s.Save(); onChanged(); }));
            }
            exp.SetExpanded(true);
            cal.Add(exp);
        }
        var add = Adw.ActionRow.New(); add.SetTitle("Add Google Account…"); add.SetActivatable(true); add.AddSuffix(Gtk.Image.NewFromIconName("go-next-symbolic")); add.OnActivated += (_, _) => signIn();
        cal.Add(add);
        page.Add(cal);

        // General
        var gen = Adw.PreferencesGroup.New(); gen.SetTitle("General");
        gen.Add(Toggle("Open at login", null, Autostart.Enabled, v => Autostart.Set(v)));
        gen.Add(Toggle("Live updates", "Your next meetings in the tray. Off: no meetings in the menu.", s.LiveUpdates, v => { s.LiveUpdates = v; s.Save(); onChanged(); }));
        gen.Add(Toggle("Links with utm tags", "Links to Manly Beach Labs carry utm tags so we can see what helps. Off: plain links.", s.UtmTags, v => { s.UtmTags = v; s.Save(); }));
        page.Add(gen);

        // Made by
        var made = Adw.PreferencesGroup.New(); made.SetTitle($"Made by {Brand.Name}"); made.SetDescription("More free apps for your desktop.");
        var row = Adw.ActionRow.New(); row.SetTitle("Calendar Desk"); row.SetSubtitle($"{Version} · Free and open source");
        var box = Gtk.Box.New(Gtk.Orientation.Horizontal, 6); box.SetValign(Gtk.Align.Center);
        foreach (var (t, u, c) in new[] { ("Website", Brand.Website, "website"), ("Follow on X", Brand.X, "x"), ("GitHub", Brand.Repo, "github") })
        {
            var b = Gtk.Button.NewWithLabel(t); var uu = u; var cc = c; b.OnClicked += (_, _) => openUri(Brand.Utm(uu, "settings", cc, s.UtmTags)); box.Append(b);
        }
        row.AddSuffix(box); made.Add(row);
        page.Add(made);
        win.Add(page);
        return win;
    }
    public const string Version = "0.2.0-linux";

    static Adw.SwitchRow Toggle(string title, string? subtitle, bool on, Action<bool> set)
    {
        var r = Adw.SwitchRow.New(); r.SetTitle(title); if (subtitle != null) r.SetSubtitle(subtitle); r.SetActive(on);
        r.OnNotify += (_, e) => { if (e.Pspec.GetName() == "active") set(r.GetActive()); };
        return r;
    }
}

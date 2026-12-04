using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>Settings &amp; More: reminders, calendars and accounts, general (open at login, live updates), links. GNOME style (libadwaita preferences).</summary>
public sealed class SettingsWindow
{
    public static Adw.PreferencesWindow Build(Adw.Application app, CoreContext ctx, AppSettings s, Func<ReminderSettings> getRem, Action<ReminderSettings> setRem, CalendarRegistry registry, string reminderMode, Func<ShortcutBackend> backend, Action<bool> recording, Action onChanged, Action<string> openUri, Action signIn, Action checkForUpdates, Action reportProblem, Action sendFeedback)
    {
        var rs = getRem();
        var win = Adw.PreferencesWindow.New(); win.SetApplication(app); win.SetTitle("Settings"); win.SetDefaultSize(560, 720); win.SetSearchEnabled(false);
        var page = Adw.PreferencesPage.New();

        // Reminders
        var rem = Adw.PreferencesGroup.New(); rem.SetTitle("Reminders");
        var lead = Adw.ComboRow.New(); lead.SetTitle("Remind me");
        lead.SetModel(Gtk.StringList.New(ReminderSettings.LeadChoices.Select(c => c.Title).ToArray()));
        lead.SetSelected((uint)Math.Max(0, Array.FindIndex(ReminderSettings.LeadChoices, c => c.Minutes == rs.LeadMinutes)));
        lead.OnNotify += (_, e) => { if (e.Pspec.GetName() == "selected") { rs = rs with { LeadMinutes = ReminderSettings.LeadChoices[lead.GetSelected()].Minutes }; setRem(rs); onChanged(); } };
        rem.Add(lead);
        rem.Add(Toggle("Animate the tray icon 1 minute before and at the start", "Stops when you click the tray icon. Works even with the notice off.", rs.AnimateBar, v => { rs = rs with { AnimateBar = v }; setRem(rs); onChanged(); }));
        rem.Add(Toggle("Cover the screen when a meeting starts", "On unless you turn it off. Keys: Join (Return), Dismiss (Esc), Snooze (S), Settings (,).", rs.CoverScreen, v => { rs = rs with { CoverScreen = v, CoverChosen = true }; setRem(rs); onChanged(); }));
        rem.Add(Toggle("Not while my microphone is in use (show the notice instead)", null, rs.NotWhileMicInUse, v => { rs = rs with { NotWhileMicInUse = v }; setRem(rs); onChanged(); }));
        rem.Add(JoinShortcutRow(win, () => rs, v => { rs = v; setRem(rs); onChanged(); }, backend(), recording));
        var how = Adw.ActionRow.New(); how.SetTitle("The notice appears as"); how.SetSubtitle(reminderMode == "corner window" ? "A small window at the top right." : "A desktop notification with Join and Dismiss (GNOME on Wayland cannot place app windows).");
        rem.Add(how);
        page.Add(rem);

        // Calendars and accounts
        var cal = Adw.PreferencesGroup.New(); cal.SetTitle("Calendars and accounts"); cal.SetDescription("Tick the calendars whose meetings you want in the menu and in reminders.");
        foreach (var acct in registry.Accounts.Where(a => a.Address.Length > 0))
        {
            var exp = Adw.ExpanderRow.New(); exp.SetTitle(acct.Address); exp.SetSubtitle("Google");
            foreach (var c in acct.Calendars)
            {
                var a = acct.Address; var id = c.Id;
                exp.AddRow(Toggle(c.Name, null, registry.Choices.IsTicked(a, id), v => { registry.Choices.SetTicked(a, id, v); onChanged(); }));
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
        var problems = Adw.ActionRow.New(); problems.SetTitle("Report a Problem…"); problems.SetSubtitle("Shows what would be sent, with private details removed. Nothing is sent until you choose to."); problems.SetName("report-a-problem");
        problems.SetActivatable(true); problems.AddSuffix(Gtk.Image.NewFromIconName("go-next-symbolic")); problems.OnActivated += (_, _) => reportProblem();
        gen.Add(problems);
        var feedbackRow = Adw.ActionRow.New(); feedbackRow.SetTitle("Send Feedback…"); feedbackRow.SetSubtitle("Tell us what you think, on GitHub or in a message."); feedbackRow.SetName("send-feedback");
        feedbackRow.SetActivatable(true); feedbackRow.AddSuffix(Gtk.Image.NewFromIconName("go-next-symbolic")); feedbackRow.OnActivated += (_, _) => sendFeedback();
        gen.Add(feedbackRow);
        page.Add(gen);

        // Made by
        var made = Adw.PreferencesGroup.New(); made.SetTitle($"Made by {CalendarDesk.Core.Brand.Name}"); made.SetDescription("More free apps for your desktop.");
        var row = Adw.ActionRow.New(); row.SetTitle("Calendar Desk"); row.SetSubtitle($"{Version} · Free and open source");
        var box = Gtk.Box.New(Gtk.Orientation.Horizontal, 6); box.SetValign(Gtk.Align.Center);
        foreach (var (t, u, plain) in new[] { ("Website", BrandLinks.SettingsWebsite, CalendarDesk.Core.Brand.Website), ("Follow on X", BrandLinks.SettingsX, CalendarDesk.Core.Brand.X), ("GitHub", BrandLinks.SettingsGitHub, CalendarDesk.Core.Brand.Repo) })
        {
            var b = Gtk.Button.NewWithLabel(t); var uu = u.AbsoluteString; var pp = plain; b.OnClicked += (_, _) => openUri(s.UtmTags ? uu : pp); box.Append(b);
        }
        var check = Gtk.Button.NewWithLabel(CalendarDesk.Core.UpdateInfo.MenuItem); check.SetValign(Gtk.Align.Center); check.SetName("check-for-updates"); check.OnClicked += (_, _) => checkForUpdates();
        row.AddSuffix(check); made.Add(row);
        var linksRow = Adw.ActionRow.New(); linksRow.SetTitle("Find us online"); linksRow.AddSuffix(box); made.Add(linksRow);
        page.Add(made);
        win.Add(page);
        return win;
    }
    /// <summary>REQ-KEY-05: the current combination, a button to record another one (Esc cancels, a refused one says why and the old stays), an Off switch. Wayland without the portal: REQ-KEY-08.</summary>
    static Gtk.Widget JoinShortcutRow(Adw.PreferencesWindow win, Func<ReminderSettings> get, Action<ReminderSettings> set, ShortcutBackend backend, Action<bool> recording)
    {
        if (backend == ShortcutBackend.Unavailable)
        {
            var info = Adw.ActionRow.New(); info.SetTitle("Join shortcut"); info.SetSubtitle(JoinShortcutKeys.NoGlobalKeysText); info.SetSubtitleSelectable(true);
            return info;
        }
        var sw = Adw.SwitchRow.New(); sw.SetTitle("Join shortcut"); sw.SetSubtitle("Only during reminders.");
        if (JoinShortcut.Current(get()) is { } first) s_last = first.Store;
        var change = Gtk.Button.NewWithLabel("Change…"); change.SetValign(Gtk.Align.Center); change.SetTooltipText("Change the keys");
        void Refresh()
        {
            var cur = JoinShortcut.Current(get());
            sw.SetActive(cur != null);
            change.SetLabel(cur != null ? cur.Label("linux") : "Off");   // the combination is on the button; a click records another one
            change.SetSensitive(cur != null);
        }
        Refresh();
        sw.OnNotify += (_, e) =>
        {
            if (e.Pspec.GetName() != "active") return;
            var on = sw.GetActive(); var curOn = JoinShortcut.Current(get()) != null;
            if (on == curOn) return;
            set(get().WithShortcut(on ? (s_last ?? JoinShortcut.DefaultFor("linux")) : JoinShortcut.Off)); Refresh();
        };
        change.OnClicked += (_, _) => RecordShortcut(win, recording, s => { s_last = s.Store; set(get().WithShortcut(s.Store)); Refresh(); });
        sw.AddSuffix(change);
        return sw;
    }

    /// <summary>The last combination that was not Off, kept for the life of the app so Off then On brings it back.</summary>
    static string? s_last;

    static void RecordShortcut(Gtk.Window parent, Action<bool> recording, Action<Shortcut> save)
    {
        var d = Gtk.Window.New(); d.SetModal(true); d.SetTransientFor(parent); d.SetTitle("Join shortcut"); d.SetDefaultSize(380, 140);
        var box = Gtk.Box.New(Gtk.Orientation.Vertical, 10); box.SetMarginTop(20); box.SetMarginBottom(20); box.SetMarginStart(20); box.SetMarginEnd(20);
        var head = Gtk.Label.New("Press the new keys"); head.AddCssClass("title-4");
        var msg = Gtk.Label.New("Use two modifier keys and a letter. Esc cancels."); msg.AddCssClass("dim-label"); msg.SetWrap(true);
        box.Append(head); box.Append(msg); d.SetChild(box);
        var kc = Gtk.EventControllerKey.New();
        kc.OnKeyPressed += (_, e) =>
        {
            var state = (uint)e.State;
            if (e.Keyval == 0xff1b && (state & (JoinShortcutKeys.GdkControl | JoinShortcutKeys.GdkAlt | JoinShortcutKeys.GdkShift | JoinShortcutKeys.GdkSuper)) == 0) { d.Close(); return true; }
            if (JoinShortcutKeys.IsModifierKey(e.Keyval)) return true;
            var s = JoinShortcutKeys.FromGtk(e.Keyval, state);
            var check = JoinShortcut.Validate(s, "linux");
            if (!check.Ok) { msg.SetText(check.Message ?? ""); return true; }
            save(s!); d.Close(); return true;
        };
        ((Gtk.Widget)d).AddController(kc);
        d.OnCloseRequest += (_, _) => { recording(false); return false; };   // Esc, a saved key, or the window closing: the shortcut is held again
        recording(true);
        d.Present();
    }

    public static string Version { get; } = typeof(SettingsWindow).Assembly.GetName().Version is { } v ? $"{v.Major}.{v.Minor}.{v.Build}" : "";

    static Adw.SwitchRow Toggle(string title, string? subtitle, bool on, Action<bool> set)
    {
        var r = Adw.SwitchRow.New(); r.SetTitle(title); if (subtitle != null) r.SetSubtitle(subtitle); r.SetActive(on);
        r.OnNotify += (_, e) => { if (e.Pspec.GetName() == "active") set(r.GetActive()); };
        return r;
    }
}

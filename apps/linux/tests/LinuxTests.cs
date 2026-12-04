using System.Text;
using System.Text.Json.Nodes;
using CalendarDesk.Core;
using CalendarDesk.Linux;
using CalendarDesk.Linux.Tray;
using Xunit;

namespace CalendarDesk.Linux.Tests;

/// <summary>Linux parts that are not in the shared core: live JSON parsing, tray mapping, Calendar window setup, autostart, reminder mode. Made-up data only.</summary>
public class LinuxTests
{
    static CoreContext Ctx() => new() { Clock = () => new DateTimeOffset(2026, 12, 3, 9, 0, 0, TimeSpan.Zero), Zone = TimeZoneInfo.Utc, ConfigDir = Path.Combine(Path.GetTempPath(), "cd-test-" + Guid.NewGuid()) };
    [Fact] public void Offline_retry_does_not_start_the_refresh_minute()
    {
        var c = new RefreshClock(); var t = new DateTime(2026, 12, 3, 9, 0, 0);
        Assert.True(c.Allow(true, true, t));                       // a retry or network-back read
        Assert.True(c.Allow(false, false, t.AddSeconds(5)));       // Refresh Now right after it is not refused
        Assert.False(c.Allow(false, false, t.AddSeconds(30)));     // a real click started the minute
        Assert.True(c.Allow(true, true, t.AddSeconds(31)));        // retries still go out
        Assert.True(c.Allow(false, false, t.AddSeconds(66)));
    }

    [Fact] public void A_click_records_the_link_in_NEXTCAL_OPEN_LOG_instead_of_opening_it()
    {
        var log = Path.Combine(Path.GetTempPath(), "cd-open-" + Guid.NewGuid() + ".log"); var old = Environment.GetEnvironmentVariable("NEXTCAL_OPEN_LOG");
        try
        {
            Environment.SetEnvironmentVariable("NEXTCAL_OPEN_LOG", log);
            Env.OpenUri(UpdateInfo.ReleasesPage.AbsoluteString);
            Env.OpenUri("https://example.com/a");
            Assert.Equal(new[] { UpdateInfo.ReleasesPage.AbsoluteString, "https://example.com/a" }, File.ReadAllLines(log));
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_OPEN_LOG", old); File.Delete(log); }
    }

    static readonly CalendarInfo Cal = new("work@example.com", "Work", "#4285f4", true);

    [Fact] public void Live_hangout_link_is_the_join_link()
    {
        var it = JsonNode.Parse("""{"id":"a","summary":"Standup","start":{"dateTime":"2026-12-03T10:00:00Z"},"end":{"dateTime":"2026-12-03T10:15:00Z"},"hangoutLink":"https://meet.google.com/abc-defg-hij"}""")!.AsObject();
        var e = LiveProvider.ParseEvent(Ctx(), it, Cal, "work@example.com", "calendar-app")!;
        Assert.Equal("https://meet.google.com/abc-defg-hij", e.JoinUrl!.AbsoluteString);
        Assert.Equal("Standup", e.Title); Assert.False(e.AllDay);
    }

    [Fact] public void Live_zoom_in_description_and_documents_never_become_join()
    {
        var it = JsonNode.Parse("""{"id":"b","summary":"Review","start":{"dateTime":"2026-12-03T11:00:00Z"},"end":{"dateTime":"2026-12-03T12:00:00Z"},"description":"Zoom https://zoom.us/j/123456789 Spec https://docs.google.com/document/d/abc/edit"}""")!.AsObject();
        var e = LiveProvider.ParseEvent(Ctx(), it, Cal, "w", "x")!;
        Assert.Equal("https://zoom.us/j/123456789", e.JoinUrl!.AbsoluteString);
        Assert.Contains(e.Links, l => l.Url.AbsoluteString.Contains("docs.google.com"));
        Assert.DoesNotContain(e.Links, l => l.Url == e.JoinUrl);
    }

    [Fact] public void Live_cancelled_and_working_location_are_dropped_declined_is_kept_for_the_registry()
    {
        JsonObject J(string s) => JsonNode.Parse(s)!.AsObject();
        Assert.Null(LiveProvider.ParseEvent(Ctx(), J("""{"id":"c","status":"cancelled","start":{"dateTime":"2026-12-03T10:00:00Z"},"end":{"dateTime":"2026-12-03T11:00:00Z"}}"""), Cal, "w", "x"));
        Assert.Null(LiveProvider.ParseEvent(Ctx(), J("""{"id":"d","eventType":"workingLocation","start":{"date":"2026-12-03"},"end":{"date":"2026-12-04"}}"""), Cal, "w", "x"));
        var dec = LiveProvider.ParseEvent(Ctx(), J("""{"id":"e","summary":"X","start":{"dateTime":"2026-12-03T10:00:00Z"},"end":{"dateTime":"2026-12-03T11:00:00Z"},"attendees":[{"self":true,"responseStatus":"declined"}]}"""), Cal, "w", "x")!;
        Assert.Equal(Response.Declined, dec.Response);
    }

    [Fact] public void Live_all_day_event()
    {
        var e = LiveProvider.ParseEvent(Ctx(), JsonNode.Parse("""{"id":"f","summary":"Offsite","start":{"date":"2026-12-03"},"end":{"date":"2026-12-04"}}""")!.AsObject(), Cal, "w", "x")!;
        Assert.True(e.AllDay);
    }

    [Fact] public void Live_calendar_list_primary_address_and_names()
    {
        var list = JsonNode.Parse("""{"items":[{"id":"me@example.com","primary":true,"summary":"Me","backgroundColor":"#112233","selected":true},{"id":"x#holiday@group.v.calendar.google.com","summary":"Holidays"}]}""")!.AsObject();
        Assert.Equal("me@example.com", LiveProvider.PrimaryAddress(list));
        var info = LiveProvider.Info("me@example.com", list);
        Assert.Equal(2, info.Calendars.Count); Assert.Equal("Holidays", info.Calendars[1].Name);
    }

    [Fact] public void Tray_menu_gives_each_call_its_own_join_row_and_drops_the_alt_row()
    {
        var entries = new List<MenuEntry>
        {
            new() { Title = "Today · Thu, Dec 3", Header = true, Enabled = false },
            new() { Title = "10:00 – 10:15  Standup", IsEventRow = true, JoinUrl = Url.Parse("https://meet.google.com/abc-defg-hij"), Action = MenuAction.OpenEvent },
            new() { Title = "Join “Standup”", IsAlternate = true, Action = MenuAction.Join },
            new() { Separator = true },
            new() { Title = "Quit Calendar Desk", Action = MenuAction.Quit },
        };
        var clicked = new List<MenuAction>();
        var nodes = Adapter.ToNodes(entries, new Adapter.Handlers(e => clicked.Add(e.Action)));
        Assert.Equal(new[] { "Today · Thu, Dec 3", "10:00 – 10:15  Standup", "      Join Google Meet", "", "Quit Calendar Desk" }, nodes.Select(n => n.Label).ToArray());
        Assert.True(nodes[3].Separator); Assert.False(nodes[0].Enabled);
        nodes[2].OnClick!(); nodes[4].OnClick!();
        Assert.Equal(new[] { MenuAction.Join, MenuAction.Quit }, clicked.ToArray());
    }

    [Fact] public void Bar_icons_follow_the_core_symbols()
    {
        Assert.Equal("calendar-desk-day-symbolic", Adapter.BarIcon("beach.umbrella.fill"));
        Assert.Equal("calendar-desk-night-symbolic", Adapter.BarIcon("moon.stars.fill"));
        Assert.Equal("calendar-desk-symbolic", Adapter.BarIcon("calendar-desk"));
    }

    [Fact] public void Calendar_app_manifest_and_prefs()
    {
        var url = CalendarSetup.ManifestDataUrl("Calendar Desk");
        Assert.StartsWith("data:application/manifest+json;base64,", url);
        var json = Encoding.UTF8.GetString(Convert.FromBase64String(url["data:application/manifest+json;base64,".Length..]));
        Assert.Contains("\"start_url\":\"https://calendar.google.com/calendar/u/0/r\"", json);
        var file = Path.Combine(Path.GetTempPath(), "userjs-" + Guid.NewGuid());
        CalendarSetup.SetPref("firefoxpwa.launchType", "1", file); CalendarSetup.SetPref("firefoxpwa.launchType", "2", file);
        Assert.Equal("user_pref(\"firefoxpwa.launchType\", 2);\n", File.ReadAllText(file));
        Assert.Contains(CalendarSetup.Prefs, p => p.Key == "firefoxpwa.launchType" && p.Value == "1");
    }

    [Fact] public void Autostart_writes_and_removes_the_desktop_file()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cfg-" + Guid.NewGuid());
        Environment.SetEnvironmentVariable("XDG_CONFIG_HOME", dir);
        Environment.SetEnvironmentVariable("CALDESK_EXEC", "/usr/bin/calendar-desk");
        Autostart.Set(true);
        Assert.True(Autostart.Enabled);
        var text = File.ReadAllText(Path.Combine(dir, "autostart", "calendar-desk.desktop"));
        Assert.Contains("Exec=/usr/bin/calendar-desk --background", text);
        Autostart.Set(false);
        Assert.False(Autostart.Enabled);
    }

    [Theory]
    [InlineData(SessionKind.X11, false, true)]
    [InlineData(SessionKind.GnomeWayland, true, false)]       // GNOME cannot place windows: a desktop notification, even if layer-shell were around
    [InlineData(SessionKind.KdeWayland, true, true)]
    [InlineData(SessionKind.KdeWayland, false, false)]
    public void Corner_window_only_where_apps_may_place_windows(SessionKind kind, bool layer, bool corner) => Assert.Equal(corner, Env.UsesCornerWindow(kind, layer));

    [Fact] public void Session_kind_from_the_environment()
    {
        void Set(string type, string desktop) { Environment.SetEnvironmentVariable("XDG_SESSION_TYPE", type); Environment.SetEnvironmentVariable("XDG_CURRENT_DESKTOP", desktop); }
        Set("wayland", "ubuntu:GNOME"); Assert.Equal(SessionKind.GnomeWayland, Env.Session);
        Set("wayland", "KDE"); Assert.Equal(SessionKind.KdeWayland, Env.Session);
        Set("x11", "ubuntu:GNOME"); Assert.Equal(SessionKind.X11, Env.Session);
    }

    [Fact] public void Only_the_Calendar_app_Calendar_Desk_made_is_ours()
    {
        var data = Path.Combine(Path.GetTempPath(), "data-" + Guid.NewGuid()); Directory.CreateDirectory(Path.Combine(data, "firefoxpwa"));
        File.WriteAllText(Path.Combine(data, "firefoxpwa", "config.json"), """{"sites":{"A":{"profile":"P1","config":{"name":"My own calendar","document_url":"https://calendar.google.com/calendar/u/0/r"}},"B":{"profile":"P2","config":{"name":"Calendar Desk","document_url":"https://calendar.google.com/calendar/u/0/r"}}}}""");
        Environment.SetEnvironmentVariable("XDG_DATA_HOME", data);
        var site = CalendarSetup.FindSite();
        Assert.Equal("B", site!.Id); Assert.Equal("P2", site.ProfileId);
    }

    [Fact] public void Notification_key_round_trips_and_never_holds_a_quote()
    {
        var key = "uid'with\\quote|123";
        var hex = ReminderUi.EncodeKey(key);
        Assert.DoesNotContain("'", hex); Assert.Equal(key, ReminderUi.DecodeKey(hex)); Assert.Equal("", ReminderUi.DecodeKey("zz"));
    }

    // ---- the date icon of the Calendar window ----
    [Fact] public void DateIcon_shows_weekday_in_capitals_and_the_day_for_a_date()
    {
        Assert.Equal(("THU", "3"), DateIcon.Parts(new DateTime(2026, 12, 3)));
        Assert.Equal(("MON", "28"), DateIcon.Parts(new DateTime(2026, 12, 28)));
        var svg = DateIcon.Svg(new DateTime(2026, 12, 4), false);
        Assert.Contains(">FRI</text>", svg); Assert.Contains(">4</text>", svg);
        System.Xml.Linq.XDocument.Parse(svg);   // well-formed
    }

    [Fact] public void DateIcon_light_and_dark_differ_only_in_colour_and_change_each_day()
    {
        var d = new DateTime(2026, 12, 3);
        Assert.NotEqual(DateIcon.Svg(d, false), DateIcon.Svg(d, true));
        Assert.NotEqual(DateIcon.Svg(d, false), DateIcon.Svg(d.AddDays(1), false));
        Assert.Contains("#FFFFFF", DateIcon.Svg(d, false)); Assert.Contains("#302E42", DateIcon.Svg(d, true));
    }

    [Fact] public void DateIcon_replaces_the_icon_under_its_name_touches_the_desktop_file_and_removes_firefoxpwas_pngs()
    {
        var data = Path.Combine(Path.GetTempPath(), "cd-icon-" + Guid.NewGuid());
        var png = Path.Combine(data, "icons/hicolor/64x64/apps"); Directory.CreateDirectory(png);
        File.WriteAllText(Path.Combine(png, "FFPWA-ABC.png"), "x");
        Directory.CreateDirectory(Path.Combine(data, "applications"));
        var desk = Path.Combine(data, "applications/FFPWA-ABC.desktop"); File.WriteAllText(desk, "[Desktop Entry]\nIcon=FFPWA-ABC\n");
        File.SetLastWriteTimeUtc(desk, new DateTime(2020, 1, 1));
        var site = new CalendarSetup.Site("ABC", "P", "Calendar Desk");
        Assert.True(DateIcon.Apply(site, new DateTime(2026, 12, 3), false, data));
        var svg = Path.Combine(data, "icons/hicolor/scalable/apps/FFPWA-ABC.svg");
        Assert.Contains(">THU</text>", File.ReadAllText(svg));
        Assert.False(File.Exists(Path.Combine(png, "FFPWA-ABC.png")));
        Assert.True(File.GetLastWriteTimeUtc(desk) > new DateTime(2025, 1, 1));
        Assert.False(DateIcon.Apply(site, new DateTime(2026, 12, 3), false, data));   // already current: nothing written
        Assert.True(DateIcon.Apply(site, new DateTime(2026, 12, 4), true, data));     // past midnight, dark
        Assert.Contains(">FRI</text>", File.ReadAllText(svg));
        Assert.Empty(Directory.GetFiles(Path.GetDirectoryName(svg)!, ".*tmp"));
    }

    // ---- the Calendar window title and the no-tray fallback ----
    [Fact] public void Calendar_window_profile_turns_off_the_firefox_window_title_suffix()
        => Assert.Contains(("firefoxpwa.dynamicWindowTitle", "false"), CalendarSetup.Prefs);

    [Fact] public void Tray_help_tells_Fedora_GNOME_how_to_get_the_tray_and_other_desktops_what_to_turn_on()
    {
        var f = TrayHelp.For("fedora", "GNOME");
        Assert.Contains("dnf install gnome-shell-extension-appindicator", f.Command);
        Assert.Contains("gnome-extensions enable", f.Command);
        Assert.Contains("ubuntu-appindicators", TrayHelp.For("\"ubuntu\"", "ubuntu:GNOME").Command);
        Assert.Contains("apt install gnome-shell-extension-appindicator", TrayHelp.For("debian", "GNOME").Command);
        Assert.Null(TrayHelp.For("opensuse-tumbleweed", "GNOME").Command);
        Assert.Contains("tray", TrayHelp.For("fedora", "XFCE").Steps);
    }

    [Fact] public void EnsurePrefs_adds_missing_settings_to_an_older_profile_and_keeps_the_rest()
    {
        var data = Path.Combine(Path.GetTempPath(), "cd-prefs-" + Guid.NewGuid());
        var old = Environment.GetEnvironmentVariable("XDG_DATA_HOME");
        try
        {
            Environment.SetEnvironmentVariable("XDG_DATA_HOME", data);
            var dir = Path.Combine(data, "firefoxpwa/profiles/P1"); Directory.CreateDirectory(dir);
            File.WriteAllText(Path.Combine(dir, "user.js"), "user_pref(\"my.own\", 1);\nuser_pref(\"firefoxpwa.enableTabsMode\", true);\n");
            CalendarSetup.EnsurePrefs(new CalendarSetup.Site("S1", "P1", "Calendar Desk"));
            var text = File.ReadAllText(Path.Combine(dir, "user.js"));
            Assert.Contains("user_pref(\"firefoxpwa.dynamicWindowTitle\", false);", text);
            Assert.Contains("user_pref(\"my.own\", 1);", text);
        }
        finally { Environment.SetEnvironmentVariable("XDG_DATA_HOME", old); }
    }

    [Fact] public void Firefox_PWA_package_is_the_deb_with_apt_and_the_rpm_with_dnf()
    {
        var assets = new[] { "firefoxpwa-2.20.1-1.aarch64.rpm", "firefoxpwa-2.20.1-1.x86_64.rpm", "firefoxpwa_2.20.1_amd64.deb", "firefoxpwa_2.20.1_arm64.deb", "firefoxpwa-2.20.1-x86_64.msi" };
        if (System.Runtime.InteropServices.RuntimeInformation.OSArchitecture != System.Runtime.InteropServices.Architecture.X64) return;
        Assert.Equal(("firefoxpwa_2.20.1_amd64.deb", false), Requirements.PackageFor(assets, true, false));
        Assert.Equal(("firefoxpwa-2.20.1-1.x86_64.rpm", true), Requirements.PackageFor(assets, false, true));
        Assert.Null(Requirements.PackageFor(assets, false, false));
    }

    [Fact] public void DateIcon_way_depends_on_the_desktop()
    {
        Assert.Equal(DateIcon.Way.SameName, DateIcon.WayFor("ubuntu:GNOME"));
        Assert.Equal(DateIcon.Way.SameName, DateIcon.WayFor(null));
        Assert.Equal(DateIcon.Way.DatedName, DateIcon.WayFor("KDE"));
        Assert.Equal(DateIcon.Way.SameNameThenRescan, DateIcon.WayFor("X-Cinnamon"));
    }

    [Fact] public void DateIcon_on_KDE_uses_a_new_icon_name_each_day_and_edits_the_desktop_file()
    {
        var data = Path.Combine(Path.GetTempPath(), "cd-kde-" + Guid.NewGuid());
        Directory.CreateDirectory(Path.Combine(data, "applications"));
        var desk = Path.Combine(data, "applications/FFPWA-ABC.desktop"); File.WriteAllText(desk, "[Desktop Entry]\nName=Calendar Desk\nIcon=FFPWA-ABC\nExec=x\n");
        var site = new CalendarSetup.Site("ABC", "P", "Calendar Desk");
        var apps = Path.Combine(data, "icons/hicolor/scalable/apps");
        Assert.True(DateIcon.Apply(site, new DateTime(2026, 12, 3), false, data, "KDE"));
        Assert.Contains("Icon=FFPWA-ABC-20261203l", File.ReadAllText(desk)); Assert.Contains("Exec=x", File.ReadAllText(desk));
        Assert.True(File.Exists(Path.Combine(apps, "FFPWA-ABC-20261203l.svg"))); Assert.True(File.Exists(Path.Combine(apps, "FFPWA-ABC.svg")));
        Assert.False(DateIcon.Apply(site, new DateTime(2026, 12, 3), false, data, "KDE"));
        Assert.True(DateIcon.Apply(site, new DateTime(2026, 12, 4), true, data, "KDE"));
        Assert.Contains("Icon=FFPWA-ABC-20261204d", File.ReadAllText(desk));
        Assert.False(File.Exists(Path.Combine(apps, "FFPWA-ABC-20261203l.svg")));   // yesterday's picture is gone
        // another desktop later: back to the plain name, no dated files
        Assert.True(DateIcon.Apply(site, new DateTime(2026, 12, 4), true, data, "GNOME"));
        Assert.Contains("Icon=FFPWA-ABC\n", File.ReadAllText(desk) + "\n"); Assert.Empty(Directory.GetFiles(apps, "*-2026*"));
    }

    [Fact] public void Dark_desktop_is_read_from_the_theme_name_or_kdeglobals()
    {
        Assert.True(DesktopDark.ThemeNameIsDark("Mint-Y-Dark-Aqua")); Assert.True(DesktopDark.ThemeNameIsDark("Breeze-Dark")); Assert.True(DesktopDark.ThemeNameIsDark("Adwaita-dark"));
        Assert.False(DesktopDark.ThemeNameIsDark("Mint-Y-Aqua")); Assert.False(DesktopDark.ThemeNameIsDark(null));
        Assert.True(DesktopDark.KdeglobalsIsDark("[General]\nColorScheme=BreezeDark\nName=x\n")); Assert.False(DesktopDark.KdeglobalsIsDark("[General]\nColorScheme=BreezeLight\n")); Assert.False(DesktopDark.KdeglobalsIsDark(null));
    }

    [Fact] public void DateIcon_invalidate_is_taken_once()
    {
        DateIcon.TakeInvalidated(); Assert.False(DateIcon.TakeInvalidated());
        DateIcon.Invalidate(); Assert.True(DateIcon.TakeInvalidated()); Assert.False(DateIcon.TakeInvalidated());
    }
}

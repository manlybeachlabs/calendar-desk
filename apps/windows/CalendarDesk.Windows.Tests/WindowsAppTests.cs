using System;
using System.IO;
using System.Linq;
using CalendarDesk.Core;
using CalendarDesk.Windows;
using Xunit;

namespace CalendarDesk.Windows.Tests;

/// <summary>The Windows-only logic around the core: the live guard, the refresh gate, the cookie and signature helpers, firefoxpwa arguments and
/// settings, the first-run requirements. Made-up data and scratch folders only; nothing signs in anywhere.</summary>
public class LiveGuardTests
{
    static readonly DateTimeOffset T0 = new(2026, 12, 1, 9, 0, 0, TimeSpan.FromHours(7));

    [Fact] public void ThreeRefusalsInARowPauseForAnHour()
    {
        var g = new LiveGuard();
        Assert.False(g.RecordFailure(401, T0)); Assert.False(g.RecordFailure(401, T0));
        Assert.True(g.RecordFailure(401, T0));
        Assert.True(g.IsPaused(T0.AddMinutes(59))); Assert.False(g.IsPaused(T0.AddMinutes(61)));
    }

    [Fact] public void ASuccessInBetweenResetsTheCount()
    {
        var g = new LiveGuard();
        g.RecordFailure(401, T0); g.RecordFailure(401, T0); g.RecordSuccess();
        Assert.False(g.RecordFailure(401, T0)); Assert.False(g.IsPaused(T0));
    }

    [Fact] public void OtherFailuresNeverCount()
    {
        var g = new LiveGuard();
        for (int i = 0; i < 10; i++) Assert.False(g.RecordFailure(500, T0));
        for (int i = 0; i < 10; i++) Assert.False(g.RecordFailure(null, T0));
        Assert.False(g.IsPaused(T0));
    }

    [Fact] public void AfterThePauseOneMoreRefusalPausesAgainAtOnce()
    {
        var g = new LiveGuard();
        g.RecordFailure(403, T0); g.RecordFailure(403, T0); g.RecordFailure(429, T0);
        Assert.True(g.RecordFailure(403, T0.AddHours(2)));
    }

    [Fact] public void ThePauseIsKeptOnDisk()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-wt-" + Guid.NewGuid().ToString("N"));
        var ctx = new CoreContext { ConfigDir = dir };
        var g = new LiveGuard(); g.RecordFailure(401, T0); g.RecordFailure(401, T0); g.RecordFailure(401, T0); g.Save(ctx);
        var back = LiveGuard.Load(ctx);
        Assert.True(back.IsPaused(T0.AddMinutes(30)));
        LiveGuard.Reset(ctx); Assert.False(LiveGuard.Load(ctx).IsPaused(T0));
        Directory.Delete(dir, true);
    }
}

public class RefreshGateTests
{
    static readonly DateTimeOffset T0 = new(2026, 12, 1, 9, 0, 0, TimeSpan.FromHours(7));

    [Fact] public void TimerAndStartAlwaysPassMenuAndManualWaitAMinute()
    {
        var g = new RefreshGate();
        Assert.True(g.Allow(RefreshGate.Trigger.Start, T0));
        Assert.False(g.Allow(RefreshGate.Trigger.MenuOpen, T0.AddSeconds(30)));
        Assert.False(g.Allow(RefreshGate.Trigger.Manual, T0.AddSeconds(59)));
        Assert.True(g.Allow(RefreshGate.Trigger.Timer, T0.AddSeconds(30)));
        Assert.True(g.Allow(RefreshGate.Trigger.Manual, T0.AddSeconds(100)));
    }
}

public class LiveSessionHelpers
{
    [Fact] public void SapisidHashHasTheWebClientShape()
    {
        var h = BrowserSessionProvider.SapisidHash("SECRET", "https://calendar.google.com");
        Assert.Matches(@"^SAPISIDHASH \d{10}_[0-9a-f]{40}$", h);
        Assert.DoesNotContain("SECRET", h);
    }

    [Fact] public void NoCookieDatabaseMeansNotSignedInNeverACrash()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-wt-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(dir);
        var e = Assert.Throws<LiveException>(() => BrowserSessionProvider.ReadSessionCookies(dir));
        Assert.True(e.Kind is LiveErrorKind.LoginUnreadable or LiveErrorKind.NotSignedIn);
        Directory.Delete(dir, true);
    }

    [Fact] public void ReadsOnlyGoogleCookiesFromACopyAndFindsSapisid()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-wt-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(dir);
        var db = Path.Combine(dir, "cookies.sqlite");
        using (var c = new Microsoft.Data.Sqlite.SqliteConnection($"Data Source={db};Pooling=False"))
        {
            c.Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "CREATE TABLE moz_cookies (name TEXT, value TEXT, host TEXT, expiry INTEGER);" +
                "INSERT INTO moz_cookies VALUES ('SAPISID','made-up-1','.google.com',0),('SID','made-up-2','.google.com',0),('other','x','example.com',0),('old','y','.google.com',1);";
            cmd.ExecuteNonQuery();
        }
        var ck = BrowserSessionProvider.ReadSessionCookies(dir);
        Assert.Equal("made-up-1", ck.Sapisid);
        Assert.Contains("SID=made-up-2", ck.Header); Assert.DoesNotContain("example.com", ck.Header); Assert.DoesNotContain("old=", ck.Header);
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        Directory.Delete(dir, true);
    }
}

[Collection("env")]
public class PwaTests
{
    [Fact] public void LaunchArgumentsHaveNoMacOnlyOption()
    {
        var a = Pwa.LaunchArguments("SITE", Url.Parse("https://meet.google.com/abc-defg-hij"));
        Assert.Equal(new[] { "site", "launch", "SITE", "--url", "https://meet.google.com/abc-defg-hij" }, a);
        Assert.Equal(new[] { "site", "launch", "SITE" }, Pwa.LaunchArguments("SITE", null));
        Assert.DoesNotContain("--direct-launch", a);
    }

    [Fact] public void TheManifestIsADataAddressWithTheStartPage()
    {
        var u = Pwa.ManifestDataUrl("Calendar Desk Calendar");
        Assert.StartsWith("data:application/manifest+json;base64,", u);
        var json = System.Text.Encoding.UTF8.GetString(Convert.FromBase64String(u[(u.IndexOf(',') + 1)..]));
        Assert.Contains("https://calendar.google.com/calendar/u/0/r", json); Assert.Contains("\"display\":\"standalone\"", json);
    }

    [Fact] public void SetPrefKeepsOneLinePerKey()
    {
        var f = Path.Combine(Path.GetTempPath(), "cdesk-userjs-" + Guid.NewGuid().ToString("N") + ".js");
        Pwa.SetPref("a.b", "true", f); Pwa.SetPref("c.d", "3", f); Pwa.SetPref("a.b", "false", f);
        var lines = File.ReadAllLines(f);
        Assert.Equal(new[] { "user_pref(\"c.d\", 3);", "user_pref(\"a.b\", false);" }, lines);
        File.Delete(f);
    }

    [Fact] public void TheCalendarWindowIsFoundInFirefoxpwasConfigByItsAddress()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-pwa-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(dir);
        File.WriteAllText(Path.Combine(dir, "config.json"),
            "{\"profiles\":{},\"sites\":{\"S1\":{\"profile\":\"P1\",\"config\":{\"name\":\"Other\",\"document_url\":\"https://example.com/\"},\"manifest\":{\"start_url\":\"https://example.com/\"}}," +
            "\"S2\":{\"profile\":\"P2\",\"config\":{\"name\":\"Calendar Desk Calendar\",\"document_url\":\"https://calendar.google.com/calendar/u/0/r\"},\"manifest\":{\"start_url\":\"https://calendar.google.com/calendar/u/0/r\"}}}}");
        Environment.SetEnvironmentVariable("NEXTCAL_PWA_DIR", dir);
        try
        {
            var pwa = new Pwa(new CoreContext { ConfigDir = dir });
            var s = pwa.Site();
            Assert.NotNull(s); Assert.Equal("S2", s!.Value.Id); Assert.Equal(Path.Combine(dir, "profiles", "P2"), s.Value.Profile);
            Assert.Null(pwa.ProfileDir());   // no cookie database yet: not signed in
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_PWA_DIR", null); Directory.Delete(dir, true); }
    }

    [Fact] public void TheDownloadIsPinnedAndItsChecksumIsOneThatCanBeChecked()
    {
        Assert.Matches("^[0-9a-f]{64}$", Pwa.PinnedMsiSha256);
        Assert.Contains(Pwa.PinnedVersion, Pwa.PinnedMsiUrl);
        Assert.StartsWith("https://github.com/filips123/PWAsForFirefox/releases/download/", Pwa.PinnedMsiUrl);
    }
}

[Collection("env")]
public class RequirementsAndEnvTests
{
    [Fact] public void FakeDependenciesAnswerLikeTheMacOnes()
    {
        var ctx = new CoreContext { ConfigDir = Path.GetTempPath() };
        var r = new Requirements(new Pwa(ctx));
        Environment.SetEnvironmentVariable("NEXTCAL_FAKE_DEPS", "ready");
        try { Assert.Empty(r.Missing()); Environment.SetEnvironmentVariable("NEXTCAL_FAKE_DEPS", "missing:firefoxpwa,runtime"); Assert.Equal(2, r.Missing().Count); }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_FAKE_DEPS", null); }
    }

    [Fact] public void TheFakeClockKeepsRunningFromItsStart()
    {
        Environment.SetEnvironmentVariable("NEXTCAL_NOW", "2026-12-01T09:57:50+07:00");
        try
        {
            var ctx = Env.MakeContext(); var a = ctx.Now; System.Threading.Thread.Sleep(300); var b = ctx.Now;
            Assert.True(b > a); Assert.InRange(Math.Abs(new DateTimeOffset(2026, 12, 1, 9, 57, 50, TimeSpan.FromHours(7)).ToUnixTimeSeconds() - a.ToUnixTimeSeconds()), 0L, 2L);
            Environment.SetEnvironmentVariable("NEXTCAL_CLOCK", "fixed");
            var f = Env.MakeContext(); Assert.Equal(f.Now, f.Now);
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_NOW", null); Environment.SetEnvironmentVariable("NEXTCAL_CLOCK", null); }
    }
}

[Collection("env")]
public class AppModelTests
{
    [Fact] public void ARealReadWithMadeUpCalendarsFillsTheMenuModel()
    {
        var fx = FindFixtures();
        var home = Path.Combine(Path.GetTempPath(), "cdesk-wt-" + Guid.NewGuid().ToString("N"));
        var vars = new[] { ("NEXTCAL_HOME", home), ("NEXTCAL_ICS_FILE", Path.Combine(fx, "sample.ics")), ("NEXTCAL_NOW", "2026-12-01T09:00:00+07:00"), ("NEXTCAL_CLOCK", "fixed"), ("NEXTCAL_TZ", "Asia/Ho_Chi_Minh"), ("NEXTCAL_LOCALE", "en_GB") };
        foreach (var (k, v) in vars) Environment.SetEnvironmentVariable(k, v);
        try
        {
            var m = new AppModel();
            var r = m.Read();
            Assert.NotNull(r.Events); Assert.Equal("ics", r.Source);
            var input = new MenuInput { Events = r.Events!, LastUpdated = m.Ctx.Now, Source = r.Source };
            var text = MenuText.Render(MenuBuilder.Look(m.Ctx, input), MenuBuilder.Build(m.Ctx, m.Registry, input));
            Assert.Contains(text, l => l.Contains("Join button")); Assert.Contains(text, l => l.Contains("Quit Calendar Desk"));
        }
        finally { foreach (var (k, _) in vars) Environment.SetEnvironmentVariable(k, null); try { Directory.Delete(home, true); } catch (IOException) { } }
    }

    static string FindFixtures()
    {
        var d = new DirectoryInfo(AppContext.BaseDirectory);
        foreach (var name in new[] { "CALENDAR_DESK_TEST_CONTRACT", "CALENDAR_DESK_MAC_TESTS" })
        {
            var env = Environment.GetEnvironmentVariable(name);
            if (!string.IsNullOrEmpty(env) && Directory.Exists(Path.Combine(env, "fixtures"))) return Path.Combine(env, "fixtures");
        }
        while (d != null) { var c = Path.Combine(d.FullName, "shared", "tests", "fixtures"); if (Directory.Exists(c)) return c; d = d.Parent; }
        throw new DirectoryNotFoundException("shared/tests/fixtures of the shared test contract not found: set CALENDAR_DESK_TEST_CONTRACT to <calendar-desk>/shared/tests");
    }
}

[Collection("env")]
public class ReviewFixTests
{
    [Fact] public void OddCalendarColoursNeverThrow()
    {
        foreach (var h in new[] { "abcdef", " #abcdef ", "#zzzzzz", "", null, "#12" }) Assert.NotNull(CalendarDesk.Windows.Theme.Safe(h));
        Assert.Equal(System.Windows.Media.Color.FromRgb(0xAB, 0xCD, 0xEF), CalendarDesk.Windows.Theme.Safe("abcdef"));
    }

    [Fact] public void MicrophoneCanBeFaked()
    {
        Environment.SetEnvironmentVariable("NEXTCAL_FAKE_MIC", "on");
        try { Assert.True(CalendarDesk.Windows.Microphone.InUse()); Environment.SetEnvironmentVariable("NEXTCAL_FAKE_MIC", "off"); Assert.False(CalendarDesk.Windows.Microphone.InUse()); }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_FAKE_MIC", null); }
    }

    [Fact] public void OnlyTheWebAppWeMadeIsOurs()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cdesk-own-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(dir);
        File.WriteAllText(Path.Combine(dir, "config.json"),
            "{\"sites\":{\"MINE\":{\"profile\":\"P1\",\"config\":{\"document_url\":\"https://calendar.google.com/\"}},\"THEIRS\":{\"profile\":\"P2\",\"config\":{\"document_url\":\"https://calendar.google.com/\"}}}}");
        Environment.SetEnvironmentVariable("NEXTCAL_PWA_DIR", dir);
        try
        {
            var pwa = new CalendarDesk.Windows.Pwa(new CalendarDesk.Core.CoreContext { ConfigDir = dir });
            Assert.Null(pwa.OwnSite());                       // nothing recorded: nothing is ours, even though a calendar web app exists
            Assert.True(pwa.OtherSitesLeft());
            File.WriteAllText(Path.Combine(dir, "calendar-site-id"), "MINE\n");
            Assert.Equal("MINE", pwa.OwnSite()!.Value.Id);
            Assert.True(pwa.OtherSitesLeft());                // THEIRS is somebody's: firefoxpwa must stay
        }
        finally { Environment.SetEnvironmentVariable("NEXTCAL_PWA_DIR", null); Directory.Delete(dir, true); }
    }
}

public class UpdateDialogTests
{
    [Fact] public void SaysTheInstalledVersionAndHowToUpdate()
    {
        var t = UpdateDialog.Text;
        Assert.Contains("Calendar Desk " + UpdateDialog.InstalledVersion, t);
        Assert.Matches(@"^\d+\.\d+\.\d+$", UpdateDialog.InstalledVersion);
        Assert.Contains(".msi", t); Assert.Contains("does not update itself", t);
        Assert.DoesNotContain("apt", t); Assert.DoesNotContain("dnf", t); Assert.DoesNotContain("automatic", t);
    }
}

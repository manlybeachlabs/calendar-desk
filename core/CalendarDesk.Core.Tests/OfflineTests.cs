using System.Net;
using System.Net.Http;
using System.Net.Sockets;
using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>A network drop must not empty the menu: the last good list stays (also across a restart) and the status row says Offline.</summary>
public class OfflineTests
{
    sealed class Fake : IEventProvider
    {
        public string Name => "fake";
        public Func<List<Event>> Next = () => new();
        public List<Event> Fetch(CoreContext ctx, DateTimeOffset from, DateTimeOffset to) => Next();
    }

    static Event Ev(CoreContext ctx, string uid, string title, int startHour, string account = "") => new()
    {
        Uid = uid, Title = title, Start = ctx.StartOfDay(ctx.Now).AddHours(startHour), End = ctx.StartOfDay(ctx.Now).AddHours(startHour + 1), Source = "fake",
        JoinUrl = Url.Parse("https://meet.google.com/abc-defg-hij"), Location = "Room 4",
        Links = new[] { new EventLink("Notes", Url.Parse("https://docs.google.com/document/d/1")!, "doc.text") },
        Origin = new EventOrigin { Account = account, CalendarId = "c1", CalendarName = "Work", Response = Response.Accepted },
    };

    static LoadResult Read(Scenario s, Fake f) { var (a, b) = s.Window; return Loader.Load(s.Ctx, s.Registry, new[] { f }, a, b); }
    static Fake Good(Scenario s, params Event[] e) => new() { Next = () => e.ToList() };
    static Fake Failing(Exception e) => new() { Next = () => throw e };

    static List<string> MenuLines(Scenario s, MeetingState st) =>
        MenuText.Render(MenuBuilder.Look(s.Ctx, Input(s, st)), MenuBuilder.Build(s.Ctx, s.Registry, Input(s, st))).Select(l => l.Trim()).ToList();
    static MenuInput Input(Scenario s, MeetingState st) => new()
    {
        Events = s.Registry.ApplyCalendarChoices(st.Raw), LastUpdated = st.LastUpdated, LastError = st.LastError, Offline = st.Offline, Source = st.Source,
    };

    public static IEnumerable<object[]> NetworkFailures() => new[]
    {
        new object[] { new LiveException(LiveErrorKind.Offline, 0, "x") },
        new object[] { new HttpRequestException("no route") },
        new object[] { new HttpRequestException("proxy", new SocketException(10061)) },
        new object[] { new TaskCanceledException("timeout") },
        new object[] { new TimeoutException() },
        new object[] { new SocketException(10051) },
        new object[] { new IOException("broken", new SocketException(10054)) },
    };

    [Theory, MemberData(nameof(NetworkFailures))]
    public void NetworkFailuresAreOffline(Exception e)
    {
        using var s = new Scenario();
        var r = Read(s, Failing(e));
        Assert.Null(r.Events); Assert.True(r.Offline); Assert.False(r.SignedOut);
    }

    [Fact]
    public void RefusalsAreNotOffline()
    {
        using var s = new Scenario();
        foreach (var e in new Exception[] { new LiveException(LiveErrorKind.Http, 401), new LiveException(LiveErrorKind.Http, 429), new HttpRequestException("x", null, HttpStatusCode.Forbidden), new IOException("disk"), new InvalidDataException("bad") })
            Assert.False(Read(s, Failing(e)).Offline);
    }

    [Fact]
    public void OneFailureThatIsNotTheNetworkIsNotOffline()
    {
        using var s = new Scenario(); var (a, b) = s.Window;
        var r = Loader.Load(s.Ctx, s.Registry, new IEventProvider[] { Failing(new LiveException(LiveErrorKind.Http, 500)), Failing(new HttpRequestException("down")) }, a, b);
        Assert.False(r.Offline);
        r = Loader.Load(s.Ctx, s.Registry, new IEventProvider[] { Failing(new LiveException(LiveErrorKind.Offline)), Failing(new HttpRequestException("down")) }, a, b);
        Assert.True(r.Offline);
    }

    [Fact]
    public void NotSignedInIsSignedOut()
    {
        using var s = new Scenario();
        var r = Read(s, Failing(new LiveException(LiveErrorKind.NotSignedIn)));
        Assert.True(r.SignedOut); Assert.False(r.Offline);
    }

    [Fact]
    public void FailingReadKeepsTheListAndShowsOffline()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);
        st.Apply(Read(s, Failing(new HttpRequestException("down"))), s.Ctx.Now.AddMinutes(5));
        var lines = MenuLines(s, st);
        Assert.Contains(lines, l => l.Contains("Standup"));
        Assert.Contains("Offline · updated 09:00", lines);
        Assert.DoesNotContain(lines, l => l.StartsWith("Updated") || l.StartsWith("Up to date") || l.Contains("⚠︎"));
    }

    [Fact]
    public void OfflineRowNamesTheDayWhenTheListIsOlderThanToday()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);    // Tue 1 Dec 09:00
        var later = s.BaseNow.AddDays(1).AddHours(2);
        s.Ctx.Clock = () => later;                                                 // Wed
        st.Apply(Read(s, Failing(new HttpRequestException("down"))), later);
        Assert.Contains("Offline · updated Tue 09:00", MenuLines(s, st));
        Assert.True(Plain.OfflineSince("Wed 12:30 PM").Length <= Plain.MaxLength);
    }

    [Fact]
    public void RestartShowsTheSavedListWithTheOfflineRow()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10, "first-account"), Ev(s.Ctx, "b", "Review", 14, "second-account"))), s.Ctx.Now);
        var st2 = new MeetingState(s.Ctx);
        st2.Restore(SavedMeetings.Load(s.Ctx));
        Assert.Equal(2, st2.Raw.Count);
        var again = st2.Raw.First(e => e.Uid == "a");
        Assert.Equal("Room 4", again.Location); Assert.Equal("https://meet.google.com/abc-defg-hij", again.JoinUrl!.AbsoluteString);
        Assert.Single(again.Links); Assert.Equal(Response.Accepted, again.Response); Assert.Equal("first-account", again.Account);
        st2.Apply(Read(s, Failing(new LiveException(LiveErrorKind.Offline))), s.Ctx.Now.AddMinutes(1));
        var lines = MenuLines(s, st2);
        Assert.Contains(lines, l => l.Contains("Standup")); Assert.Contains(lines, l => l.Contains("Review"));
        Assert.Contains("Offline · updated 09:00", lines);
    }

    [Fact]
    public void RecoveryClearsOfflineAndShowsUpdated()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);
        st.Apply(Read(s, Failing(new HttpRequestException("down"))), s.Ctx.Now);
        Assert.True(st.Offline);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);
        Assert.False(st.Offline);
        var lines = MenuLines(s, st);
        Assert.Contains("Updated 09:00", lines); Assert.DoesNotContain(lines, l => l.StartsWith("Offline"));
    }

    [Fact]
    public void SignedOutClearsTheListAndTheFile()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);
        Assert.True(File.Exists(Path.Combine(s.Home, SavedMeetings.FileName)));
        st.Apply(Read(s, Failing(new LiveException(LiveErrorKind.NotSignedIn))), s.Ctx.Now);
        Assert.Empty(st.Raw); Assert.Null(st.LastUpdated); Assert.False(File.Exists(Path.Combine(s.Home, SavedMeetings.FileName)));
        var lines = MenuLines(s, st);
        Assert.DoesNotContain(lines, l => l.Contains("Standup")); Assert.Contains(lines, l => l.Contains(Plain.SignedOut)); Assert.Contains("Sign In Again…", lines);
    }

    [Fact]
    public void ExpiredSignInKeepsTheListAndShowsTodaysLine()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);
        st.Apply(Read(s, Failing(new LiveException(LiveErrorKind.Http, 401))), s.Ctx.Now);
        Assert.False(st.Offline);
        var lines = MenuLines(s, st);
        Assert.Contains(lines, l => l.Contains("Standup")); Assert.Contains("⚠︎ " + Plain.SignedOut, lines); Assert.Contains("Sign In Again…", lines);
        Assert.DoesNotContain(lines, l => l.StartsWith("Offline"));
    }

    [Fact]
    public void AccountMissingFromALaterGoodReadDropsOutOfTheFile()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10, "first-account"), Ev(s.Ctx, "b", "Review", 14, "second-account"))), s.Ctx.Now);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10, "first-account"))), s.Ctx.Now);
        var saved = SavedMeetings.Load(s.Ctx)!;
        Assert.Equal(new[] { "a" }, saved.Events.Select(e => e.Uid));
        Assert.DoesNotContain("second-account", File.ReadAllText(Path.Combine(s.Home, SavedMeetings.FileName)));
    }

    [Fact]
    public void LoadDropsMeetingsThatEndedBeforeToday()
    {
        using var s = new Scenario();
        var yesterday = Ev(s.Ctx, "old", "Old", 10) with { Start = s.Ctx.StartOfDay(s.Ctx.Now).AddHours(-20), End = s.Ctx.StartOfDay(s.Ctx.Now).AddHours(-19) };
        SavedMeetings.Save(s.Ctx, s.Ctx.Now, "fake", new[] { yesterday, Ev(s.Ctx, "new", "New", 10) });
        Assert.Equal(new[] { "new" }, SavedMeetings.Load(s.Ctx)!.Events.Select(e => e.Uid));
    }

    [Theory]
    [InlineData("not json")]
    [InlineData("{\"version\":2,\"savedAt\":\"2026-12-01T09:00:00+07:00\",\"accounts\":{}}")]
    [InlineData("{\"version\":1,\"savedAt\":\"2026-12-01T09:00:00+07:00\",\"accounts\":{\"\":[{\"uid\":1}]}}")]
    [InlineData("")]
    public void CorruptOrUnknownFileIsIgnored(string text)
    {
        using var s = new Scenario();
        File.WriteAllText(Path.Combine(s.Home, SavedMeetings.FileName), text);
        Assert.Null(SavedMeetings.Load(s.Ctx));
        var st = new MeetingState(s.Ctx); st.Restore(SavedMeetings.Load(s.Ctx));
        Assert.Null(st.LastUpdated);
    }

    [Fact]
    public void SavedFileIsPrivateOnUnix()
    {
        if (OperatingSystem.IsWindows()) return;
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);
        Assert.Equal(UnixFileMode.UserRead | UnixFileMode.UserWrite, File.GetUnixFileMode(Path.Combine(s.Home, SavedMeetings.FileName)));
    }

    [Fact]
    public void NothingLoadedKeepsTheOldMenuAndNoOfflineRow()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Failing(new HttpRequestException("down"))), s.Ctx.Now);
        var lines = MenuLines(s, st);
        Assert.Contains(lines, l => l.StartsWith("⚠︎")); Assert.DoesNotContain(lines, l => l.StartsWith("Offline"));
        Assert.Contains("TITLE: Not connected", lines);
    }

    [Fact]
    public void NeverStoresTheAddressOrCookies()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        var folder = Path.Combine(s.Home, "secretmarker-folder"); Directory.CreateDirectory(folder);
        var path = Path.Combine(folder, "secretmarker.ics");
        File.Copy(MacTests.Fixture("sample.ics"), path);
        var (a, b) = s.Window;
        var r = Loader.Load(s.Ctx, s.Registry, new IEventProvider[] { new IcsProvider(path) }, a, b);
        Assert.NotNull(r.Events); Assert.NotEmpty(r.Raw ?? r.Events!);
        st.Apply(r, s.Ctx.Now);
        Assert.NotEmpty(st.Raw);
        var text = File.ReadAllText(Path.Combine(s.Home, SavedMeetings.FileName));
        Assert.Contains("\"uid\"", text);
        Assert.DoesNotContain("secretmarker", text); Assert.DoesNotContain("SAPISID", text); Assert.DoesNotContain("webcal", text);
    }

    [Fact]
    public void OfflineBackoffIs30ThenEvery55Seconds()
    {
        Assert.Equal(TimeSpan.FromSeconds(30), OfflineBackoff.Delay(0));
        Assert.Equal(TimeSpan.FromSeconds(30), OfflineBackoff.Delay(1));   // after the first offline read: still 30 s
        for (int n = 2; n <= 5; n++) Assert.Equal(TimeSpan.FromSeconds(55), OfflineBackoff.Delay(n));
    }

    [Fact]
    public void ARetryThatArrivesDuringAReadReadsOnceMoreAfterIt()
    {
        var slot = new ReadSlot();
        Assert.True(slot.TryBegin());
        Assert.False(slot.TryBegin(askAgain: true)); Assert.False(slot.TryBegin(askAgain: true));
        Assert.True(slot.Finish());                       // one more read, not two
        Assert.False(slot.Running);
        Assert.True(slot.TryBegin()); Assert.False(slot.TryBegin());   // a plain trigger while reading asks for nothing
        Assert.False(slot.Finish());
    }

    [Fact]
    public void RetriesFollowTheBackoffAndStartOverAfterAGoodRead()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        var t0 = s.Ctx.Now;
        Assert.False(st.RetryDue(t0));
        st.Apply(Read(s, Failing(new HttpRequestException("down"))), t0);
        Assert.True(st.Offline);
        Assert.False(st.RetryDue(t0.AddSeconds(29))); Assert.True(st.RetryDue(t0.AddSeconds(30)));
        var t1 = t0.AddSeconds(30);
        st.Apply(Read(s, Failing(new HttpRequestException("down"))), t1);
        Assert.False(st.RetryDue(t1.AddSeconds(54))); Assert.True(st.RetryDue(t1.AddSeconds(55)));
        var t2 = t1.AddSeconds(55);
        st.Apply(Read(s, Failing(new HttpRequestException("down"))), t2);
        Assert.False(st.RetryDue(t2.AddSeconds(54))); Assert.True(st.RetryDue(t2.AddSeconds(55)));
        var t3 = t2.AddSeconds(55);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), t3);
        Assert.False(st.Offline); Assert.Equal(0, st.OfflineReads); Assert.False(st.RetryDue(t3.AddHours(1)));
        var t4 = t3.AddMinutes(5);
        st.Apply(Read(s, Failing(new HttpRequestException("down"))), t4);
        Assert.False(st.RetryDue(t4.AddSeconds(29))); Assert.True(st.RetryDue(t4.AddSeconds(30)));
    }

    static Discovery Discover(Func<AccountAnswer> pastFirst) =>
        AccountDiscovery.Discover(i => i == 0 ? new AccountAnswer(200, "first@example.com") : AccountDiscovery.Ask(pastFirst));

    [Fact]
    public void AccountSearchStopsOnANetworkFailureButNotOnAMissingAccount()
    {
        foreach (var e in new Exception[] { new LiveException(LiveErrorKind.Http, 401), new LiveException(LiveErrorKind.Http, 403), new HttpRequestException("x", null, HttpStatusCode.Forbidden), new InvalidDataException("bad"), new IOException("disk") })
        {
            var d = Discover(() => throw e);
            Assert.Equal(new[] { (0, "first@example.com") }, d.Accounts); Assert.Equal(1, d.StoppedAt);
        }
        var second = AccountDiscovery.Discover(i => i switch
        {
            0 => new AccountAnswer(200, "first@example.com"),
            1 => AccountDiscovery.Ask(() => new AccountAnswer(200, "second@example.org")),
            _ => AccountDiscovery.Ask(() => throw new LiveException(LiveErrorKind.Http, 401)),
        });
        Assert.Equal(2, second.Accounts.Count); Assert.Equal(2, second.StoppedAt);
        foreach (var e in new Exception[] { new LiveException(LiveErrorKind.Offline, 0, "x"), new HttpRequestException("no route"), new LiveException(LiveErrorKind.Http, 429) })
            Assert.Same(e, Assert.ThrowsAny<Exception>(() => Discover(() => throw e)));
    }

    [Fact]
    public void NoProviderAtAllClearsTheListAndTheFile()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx); var (a, b) = s.Window;
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);
        var file = Path.Combine(s.Home, SavedMeetings.FileName);
        Assert.True(File.Exists(file));
        var r = Loader.Load(s.Ctx, s.Registry, Array.Empty<IEventProvider>(), a, b);
        Assert.Null(r.Events); Assert.False(r.Offline);
        st.Apply(r, s.Ctx.Now.AddMinutes(1));
        Assert.Empty(st.Raw); Assert.Null(st.LastUpdated); Assert.False(st.Offline); Assert.False(File.Exists(file));
    }

    static Event AccEv(CoreContext ctx, string uid, string title, int hour, string account, string calId, string calName, string color) =>
        Ev(ctx, uid, title, hour, account) with { Origin = new EventOrigin { Account = account, CalendarId = calId, CalendarName = calName, CalendarColor = color, Response = Response.Accepted } };

    static List<(string Title, string? Who, string? Color)> Rows(Scenario s, MeetingState st) =>
        MenuBuilder.Build(s.Ctx, s.Registry, Input(s, st)).Where(m => m.IsEventRow).Select(m => (m.Title, m.Who, m.ColorHex)).ToList();

    [Fact]
    public void OfflineRestartWithTwoAccountsKeepsTheDotsAndLabels()
    {
        using var s = new Scenario(); var st = new MeetingState(s.Ctx);
        var events = new[]
        {
            AccEv(s.Ctx, "a", "Standup", 10, "first@example.com", "w1", "Work", "#112233"),
            AccEv(s.Ctx, "b", "Review", 12, "second@example.org", "p1", "Home", "#445566"),
            AccEv(s.Ctx, "c", "Planning", 14, "first@example.com", "w2", "Team", "#778899"),
        };
        s.Registry.SetAccounts(new()
        {
            new AccountInfo("first@example.com", new() { new("w1", "Work", "#112233", true), new("w2", "Team", "#778899", true) }),
            new AccountInfo("second@example.org", new() { new("p1", "Home", "#445566", true) }),
        });
        st.Apply(Read(s, Good(s, events)), s.Ctx.Now);
        var onlineRows = Rows(s, st);
        Assert.Equal(3, onlineRows.Count); Assert.All(onlineRows, r => Assert.NotNull(r.Color));
        Assert.Contains(onlineRows, r => r.Title.Contains("● ") && r.Who == "  · first");

        var s2 = new Scenario();   // a restart: new objects, a folder with only the saved meetings in it
        File.Copy(Path.Combine(s.Home, SavedMeetings.FileName), Path.Combine(s2.Home, SavedMeetings.FileName));
        var st2 = new MeetingState(s2.Ctx);
        var saved = SavedMeetings.Load(s2.Ctx);
        st2.Restore(saved, s2.Registry);
        Assert.Equal(new[] { "first@example.com", "second@example.org" }, s2.Registry.Accounts.Select(a => a.Address));
        Assert.Equal(new[] { "w1", "w2" }, s2.Registry.Accounts[0].Calendars.Select(c => c.Id).OrderBy(x => x));
        Assert.Equal(new[] { "Work", "Team" }.OrderBy(x => x), s2.Registry.Accounts[0].Calendars.Select(c => c.Name).OrderBy(x => x));
        Assert.Equal("#445566", s2.Registry.Accounts[1].Calendars.Single().Color);
        Assert.Empty(s2.Registry.Choices.KeptAccounts(Array.Empty<string>(), s2.Ctx.Now));   // seeding registers no ticks
        Assert.False(File.Exists(Path.Combine(s2.Home, "calendars.json")));

        st2.Apply(Read(s2, Failing(new HttpRequestException("down"))), s2.Ctx.Now.AddMinutes(1));
        Assert.True(st2.Offline);
        Assert.Equal(onlineRows, Rows(s2, st2));
        var lines = MenuLines(s2, st2);
        Assert.Contains("Offline · updated 09:00", lines);

        // seeding is not a read: the next live read still sets the accounts, and a second seed changes nothing
        s2.Registry.SeedFromSaved(new[] { AccEv(s2.Ctx, "z", "Other", 9, "third@example.net", "x", "X", "#000000") });
        Assert.Equal(2, s2.Registry.Accounts.Count);
        s2.Registry.SetAccounts(new() { new AccountInfo("first@example.com", new() { new("w1", "Work", "#112233", true) }) });
        Assert.Equal(new[] { "first@example.com" }, s2.Registry.Accounts.Select(a => a.Address));
        s2.Dispose();
    }

    [Fact]
    public void SeedingDoesNotTouchTheTicks()
    {
        using var s = new Scenario();
        var reg = new CalendarRegistry(s.Ctx);
        reg.SeedFromSaved(new[] { AccEv(s.Ctx, "a", "Standup", 10, "first@example.com", "w1#holiday@group.v.calendar.google.com", "Holidays", "#112233") }, new[] { "first@example.com" });
        Assert.Single(reg.Accounts);
        Assert.False(File.Exists(Path.Combine(s.Home, "calendars.json")));   // nothing registered, nothing written
        Assert.Empty(reg.Choices.KeptAccounts(Array.Empty<string>(), s.Ctx.Now));
        Assert.False(reg.Choices.IsTicked("first@example.com", "w1#holiday@group.v.calendar.google.com"));   // the default for a holiday calendar, not a seeded tick
    }

    [Fact]
    public void SavedFileIsWrittenAtomicallyAndPrivate()
    {
        using var s = new Scenario();
        var dir = Path.Combine(s.Home, "sub"); var path = Path.Combine(dir, "file.json");
        PrivateFile.Write(s.Ctx, path, "{\"one\":1}");
        Assert.Equal("{\"one\":1}", File.ReadAllText(path));
        if (!OperatingSystem.IsWindows()) Assert.Equal(UnixFileMode.UserRead | UnixFileMode.UserWrite, File.GetUnixFileMode(path));
        Assert.Equal(new[] { path }, Directory.GetFileSystemEntries(dir));
        PrivateFile.Write(s.Ctx, path, "{\"two\":2}");
        Assert.Equal("{\"two\":2}", File.ReadAllText(path));
        if (!OperatingSystem.IsWindows()) Assert.Equal(UnixFileMode.UserRead | UnixFileMode.UserWrite, File.GetUnixFileMode(path));
        Assert.Equal(new[] { path }, Directory.GetFileSystemEntries(dir));

        var st = new MeetingState(s.Ctx);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "b", "Review", 11))), s.Ctx.Now);
        Assert.Equal(new[] { Path.Combine(s.Home, SavedMeetings.FileName) }, Directory.GetFiles(s.Home).Where(f => !f.EndsWith("calendars.json")));
        Assert.Equal(new[] { "b" }, SavedMeetings.Load(s.Ctx)!.Events.Select(e => e.Uid));
    }
}

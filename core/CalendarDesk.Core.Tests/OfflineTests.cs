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
        st.Apply(Read(s, Good(s, Ev(s.Ctx, "a", "Standup", 10))), s.Ctx.Now);
        var text = File.ReadAllText(Path.Combine(s.Home, SavedMeetings.FileName));
        Assert.DoesNotContain("SAPISID", text); Assert.DoesNotContain("webcal", text);
    }
}

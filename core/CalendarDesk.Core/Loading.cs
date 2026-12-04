using System.Net.Http;

namespace CalendarDesk.Core;

public enum LiveErrorKind { NotSignedIn, LoginUnreadable, Offline, Http, Changed }

/// <summary>A failure of live mode (reading Google with the Calendar window's session).</summary>
public sealed class LiveException : Exception
{
    public LiveErrorKind Kind { get; }
    public int Status { get; }
    public LiveException(LiveErrorKind kind, int status = 0, string detail = "") : base(detail) { Kind = kind; Status = status; }
}

/// <summary>Every status sentence of the menu: one plain sentence, never a raw error, never a path. Technical detail goes to the log.</summary>
public static class Plain
{
    // Each sentence fits the 400 pt menu without being cut: at most 44 characters.
    public const string PausedWithAddress = "Live updates paused. Using private address.";
    public static string PausedUntil(string time) => $"Live updates paused until {time}.";
    public const string PausedPrefix = "Live updates paused";
    public const string LiveFailedWithAddress = "Live updates down. Using private address.";
    public const string DownPrefix = "Live updates down";
    public const string SignedOut = "Signed out of Google.";
    public const string GoogleRefused = "Google refused. Try signing in again.";
    public const string GoogleOffline = "Can't reach Google right now.";
    public const string SlowDown = "Google asked Calendar Desk to slow down.";
    public const string LiveOther = "Couldn't read your calendar right now.";
    public const string AddressUnreadable = "Couldn't read your private address.";
    public const string AddressOffline = "Can't reach your private address.";
    public const string LiveOff = "Live updates are off.";
    public const string NoSource = "No calendar yet.";
    public static string UpToDate(string time) => $"Up to date · Updated {time}";
    public static string OfflineUpdated(string time) => $"Offline · updated {time}";
    public static string OfflineUpdatedOn(string day, string time) => $"Offline · updated {day} {time}";
    /// <summary>The status row of a menu that still shows a saved list while the network is down (stamp: a time, or a day and a time).</summary>
    public static string OfflineSince(string stamp) => $"Offline · updated {stamp}";
    public const int MaxLength = 44;

    public const string SignInItem = "Sign In Again…", TurnOnLiveItem = "Turn On Live Updates", SetUpItem = "Set Up Calendar Desk…";
    public enum Action { SignIn, TurnOnLive, SetUp }

    public static Action? ActionFor(string line) =>
        line is SignedOut or GoogleRefused ? Action.SignIn : line == LiveOff ? Action.TurnOnLive : line == NoSource ? Action.SetUp : null;

    public static List<string> All => new()
    {
        PausedWithAddress, PausedUntil("12:30 PM"), LiveFailedWithAddress, SignedOut, GoogleRefused, GoogleOffline, SlowDown, LiveOther,
        AddressUnreadable, AddressOffline, LiveOff, NoSource, UpToDate("12:30 PM"), OfflineUpdated("12:30 PM"), OfflineUpdatedOn("Tue", "12:30 PM"),
    };

    public static string Live(Exception e)
    {
        if (e is not LiveException le) return LiveOther;
        return le.Kind switch
        {
            LiveErrorKind.NotSignedIn or LiveErrorKind.LoginUnreadable => SignedOut,
            LiveErrorKind.Offline => GoogleOffline,
            LiveErrorKind.Http => le.Status == 401 ? SignedOut : le.Status == 403 ? GoogleRefused : le.Status == 429 ? SlowDown : LiveOther,
            _ => LiveOther,
        };
    }

    public static string Address(Exception e) => e is LiveException { Kind: LiveErrorKind.Offline } or HttpRequestException ? AddressOffline : AddressUnreadable;
}

public interface IEventProvider
{
    string Name { get; }
    /// <summary>Blocking; called off the UI thread.</summary>
    List<Event> Fetch(CoreContext ctx, DateTimeOffset from, DateTimeOffset to);
}

/// <summary>A private calendar address (https://, webcal://) or a local .ics file.</summary>
public sealed class IcsProvider : IEventProvider
{
    public string Name => "ics";
    public string Source { get; }
    public IcsProvider(string source) { Source = source; }
    public bool IsRemote => Source.StartsWith("http", StringComparison.OrdinalIgnoreCase) || Source.StartsWith("webcal", StringComparison.OrdinalIgnoreCase);

    static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(20) };

    public List<Event> Fetch(CoreContext ctx, DateTimeOffset from, DateTimeOffset to)
    {
        string text;
        if (IsRemote)
        {
            var url = Source.Replace("webcal://", "https://", StringComparison.OrdinalIgnoreCase);
            if (Url.Parse(url) == null) throw new InvalidDataException("Invalid ICS URL");
            using var req = new HttpRequestMessage(HttpMethod.Get, url);
            req.Headers.CacheControl = new System.Net.Http.Headers.CacheControlHeaderValue { NoCache = true };
            using var resp = Http.Send(req);
            if ((int)resp.StatusCode != 200) throw new InvalidDataException($"ICS download failed (HTTP {(int)resp.StatusCode})");
            text = resp.Content.ReadAsStringAsync().GetAwaiter().GetResult();
        }
        else
        {
            var path = Source.StartsWith("file://") ? new Uri(Source).LocalPath : Source;
            text = File.ReadAllText(path);
        }
        if (!text.Contains("BEGIN:VCALENDAR")) throw new InvalidDataException("not a calendar file");
        return EventBuilder.Build(ctx, Ics.Parse(text), from, to, Name);
    }
}

/// <summary>NEXTCAL_ICS_FILES-style fake accounts: each file is one calendar of an account.</summary>
public sealed class FakeIcsFilesProvider : IEventProvider
{
    readonly CalendarRegistry _registry;
    public string Name => "ics-files";
    public FakeIcsFilesProvider(CalendarRegistry registry) { _registry = registry; }

    public List<Event> Fetch(CoreContext ctx, DateTimeOffset from, DateTimeOffset to)
    {
        var cals = _registry.Fake ?? new();
        _registry.SetAccounts(FakeAccounts.Accounts(cals));
        var o = new List<Event>();
        foreach (var c in cals.Where(c => _registry.Choices.IsTicked(c.Address, c.Id)))   // an unticked calendar is not read
        {
            var text = File.ReadAllText(c.Path);
            if (!text.Contains("BEGIN:VCALENDAR")) throw new InvalidDataException("not a calendar file");
            o.AddRange(EventBuilder.Build(ctx, Ics.Parse(text), from, to, Name, new EventOrigin { CalendarId = c.Id, CalendarName = c.Name, CalendarColor = c.Color, Account = c.Address }));
        }
        return o;
    }
}

/// <summary>What a read brought. <c>Errors</c> and <c>Problem</c> are plain sentences; <c>Raw</c> is what was read (declined copies and every
/// ticked calendar), so a tick change can filter again without a read.</summary>
public sealed record LoadResult(List<Event>? Events, string? Source, List<string> Errors, string? Problem = null, List<Event>? Raw = null)
{
    /// <summary>Nothing was read and every failure of this read was a network failure (the list that is shown stays, marked offline).</summary>
    public bool Offline { get; init; }
    /// <summary>Nothing was read and live mode found no Google sign-in (a real sign-out, not a refusal).</summary>
    public bool SignedOut { get; init; }
}

/// <summary>Collects the failures of one read and says what kind of read it was.</summary>
public sealed class FailureKinds
{
    int _count, _network; bool _signedOut;
    public void Add(Exception e)
    {
        _count++;
        if (Loader.IsNetworkFailure(e)) _network++;
        if (e is LiveException { Kind: LiveErrorKind.NotSignedIn }) _signedOut = true;
    }
    public bool Offline => _count > 0 && _count == _network;
    public bool SignedOut => _signedOut;
    public LoadResult Failed(List<string> errors, string problem) => new(null, null, errors, problem) { Offline = Offline, SignedOut = SignedOut };
}

/// <summary>While offline the next read comes after 30 seconds, then every 55 seconds (with the 5 second check the menu is right within a minute after the
/// network is back even when no network event comes). Any read that is not offline starts again at 30.</summary>
public static class OfflineBackoff
{
    public static readonly TimeSpan First = TimeSpan.FromSeconds(30), Steady = TimeSpan.FromSeconds(55);
    /// <summary>The wait after <paramref name="offlineReads"/> offline reads in a row (1: 30 s, 2 and more: 55 s).</summary>
    public static TimeSpan Delay(int offlineReads) => offlineReads <= 1 ? First : Steady;
}

/// <summary>One read at a time (Windows and Linux). A retry or network-back read that comes while a read runs is not lost: it asks for one more read
/// right after the running one ends (like the Mac's ReadSlot).</summary>
public sealed class ReadSlot
{
    readonly object _lock = new();
    bool _running, _again;
    public bool Running { get { lock (_lock) return _running; } }
    /// <summary>True: the read may start. False: one is running; <paramref name="askAgain"/> queues one more read after it.</summary>
    public bool TryBegin(bool askAgain = false)
    {
        lock (_lock) { if (_running) { if (askAgain) _again = true; return false; } _running = true; return true; }
    }
    /// <summary>The read is done: true when one more read was asked for meanwhile.</summary>
    public bool Finish() { lock (_lock) { _running = false; var a = _again; _again = false; return a; } }
}

public static class Loader
{
    /// <summary>Providers in priority order: the first that succeeds wins. <paramref name="live"/> (the Calendar window's Google session) goes first when given.</summary>
    public static LoadResult Load(CoreContext ctx, CalendarRegistry registry, IEnumerable<IEventProvider> providers, DateTimeOffset from, DateTimeOffset to, bool liveOn = true, Action<string>? log = null)
    {
        var list = providers.ToList();
        var errors = new List<string>(); var kinds = new FailureKinds();
        foreach (var p in list)
        {
            try
            {
                var raw = p.Fetch(ctx, from, to);
                var events = registry.ApplyCalendarChoices(raw);
                return new LoadResult(events, p.Name, errors, null, raw);
            }
            catch (Exception e)
            {
                kinds.Add(e);
                var detail = $"{p.Name}: {SafeErrorText(e, (p as IcsProvider)?.Source)}";
                if (p is IcsProvider { IsRemote: false } local) detail += $" [{local.Source}]";   // a local file may be named; a private web address never is
                log?.Invoke(detail);
                errors.Add(p is IcsProvider || p is FakeIcsFilesProvider ? Plain.Address(e) : Plain.Live(e));
            }
        }
        return kinds.Failed(errors, errors.LastOrDefault() ?? (liveOn ? Plain.NoSource : Plain.LiveOff));
    }

    /// <summary>The network is down or unreachable (also a dead proxy, a timeout, a socket error): the opposite of Google or the address answering with a refusal.</summary>
    public static bool IsNetworkFailure(Exception e) => e switch
    {
        LiveException le => le.Kind == LiveErrorKind.Offline,
        AggregateException ag => ag.InnerExceptions.Count > 0 && ag.InnerExceptions.All(IsNetworkFailure),
        HttpRequestException h => h.StatusCode == null,
        TaskCanceledException or TimeoutException or System.Net.Sockets.SocketException => true,
        IOException io => io.InnerException != null && HasSocketError(io.InnerException),
        _ => false,
    };

    static bool HasSocketError(Exception e)
    {
        for (var x = e; x != null; x = x.InnerException) if (x is System.Net.Sockets.SocketException) return true;
        return false;
    }

    /// <summary>The three days from the start of today.</summary>
    public static (DateTimeOffset From, DateTimeOffset To) Window(CoreContext ctx)
    {
        var start = ctx.StartOfDay(ctx.Now);
        return (start, ctx.FromLocal(ctx.ToLocal(start).AddDays(3)));
    }

    /// <summary>What may be written to the log about an error. Never the full text: a network error carries the address it failed on, and the
    /// private calendar address is a secret. Only the type and the system's sentence are kept, with the address and its parts cut out.</summary>
    public static string SafeErrorText(Exception e, string? secret = null)
    {
        if (e is LiveException le) return $"live {le.Kind} {le.Status} {le.Message}";
        var text = $"{e.GetType().Name}: {e.Message}";
        var secrets = new List<string>();
        if (secret != null && (secret.StartsWith("http", StringComparison.OrdinalIgnoreCase) || secret.StartsWith("webcal", StringComparison.OrdinalIgnoreCase)))
        {
            secrets.Add(secret);
            if (Url.Parse(secret.Replace("webcal://", "https://", StringComparison.OrdinalIgnoreCase)) is { } u)
            {
                if (u.Host != null) secrets.Add(u.Host);
                secrets.AddRange(u.RawPath.Split('/', StringSplitOptions.RemoveEmptyEntries).Where(s => s.Length > 3));
            }
        }
        foreach (var s in secrets) text = text.Replace(s, "[address]", StringComparison.OrdinalIgnoreCase);
        return text;
    }
}

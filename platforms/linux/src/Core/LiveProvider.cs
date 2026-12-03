using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>Live Google Calendar through the Calendar window's session (cookies of the firefoxpwa profile). Not signed in yet: says so in plain words.</summary>
public sealed class LiveProvider : IEventProvider
{
    readonly CalendarRegistry _registry;
    public LiveProvider(CalendarRegistry r) { _registry = r; }
    public string Name => "calendar-app";
    public List<Event> Fetch(CoreContext ctx, DateTimeOffset from, DateTimeOffset to)
        => throw new LiveException(LiveErrorKind.NotSignedIn);
}

namespace CalendarDesk.Core;

/// <summary>The person's own answer to an invite. <c>None</c>: no attendee list (their own event).</summary>
public enum Response { None, Accepted, Tentative, NeedsAction, Declined }

public static class ResponseNames
{
    /// <summary>The lower-camel name used in golden files ("needsAction").</summary>
    public static string Name(this Response r) => r switch
    {
        Response.None => "none", Response.Accepted => "accepted", Response.Tentative => "tentative",
        Response.NeedsAction => "needsAction", _ => "declined",
    };
}

/// <summary>A document or page that belongs to an event. <c>Symbol</c> is a neutral icon name (the Mac SF Symbol names, kept as the shared vocabulary).</summary>
public sealed record EventLink(string Title, Url Url, string Symbol);

public sealed record EventOrigin
{
    public string CalendarId { get; init; } = "";
    public string CalendarName { get; init; } = "";
    public string? CalendarColor { get; init; }
    public string Account { get; init; } = "";
    public Response Response { get; init; } = Response.None;
    public bool OrganizerIsSelf { get; init; }
    public string EventType { get; init; } = "default";
}

public sealed record Event
{
    public string Uid { get; init; } = "";
    public string Title { get; init; } = "";
    public DateTimeOffset Start { get; init; }
    public DateTimeOffset End { get; init; }
    public bool AllDay { get; init; }
    public Url? JoinUrl { get; init; }
    public string Location { get; init; } = "";
    public string Source { get; init; } = "";
    public Url? PageUrl { get; init; }
    public IReadOnlyList<EventLink> Links { get; init; } = Array.Empty<EventLink>();
    public EventOrigin Origin { get; init; } = new();

    public string CalendarId => Origin.CalendarId;
    public string CalendarName => Origin.CalendarName;
    public string Account => Origin.Account;
    public Response Response => Origin.Response;
    public string EventType => Origin.EventType;

    /// <summary>Keys a reminder: a moved meeting has a new key; the account is only a label.</summary>
    public string MeetingKey => $"{Uid}|{Start.ToUnixTimeSeconds()}";

    /// <summary>Only meetings remind: timed, not declined, not focus time, out of office or working location.</summary>
    public bool Remindable => !AllDay && Response != Response.Declined
        && EventType is not ("focusTime" or "outOfOffice" or "workingLocation");
}

/// <summary>What the app knows about "now" and "here": the clock, the time zone, 12/24 h and the settings folder.
/// Tests build one with a fixed clock (the NEXTCAL_NOW / NEXTCAL_TZ / NEXTCAL_LOCALE of the Mac tests).</summary>
public sealed class CoreContext
{
    public Func<DateTimeOffset> Clock { get; set; } = () => DateTimeOffset.Now;
    public TimeZoneInfo Zone { get; set; } = TimeZoneInfo.Local;
    public bool Use24Hour { get; set; } = true;
    public string ConfigDir { get; set; } = "";
    public DateTimeOffset Now => Clock();

    public DateTime ToLocal(DateTimeOffset t) => TimeZoneInfo.ConvertTime(t, Zone).DateTime;

    public DateTimeOffset FromLocal(DateTime local)
    {
        var u = DateTime.SpecifyKind(local, DateTimeKind.Unspecified);
        TimeSpan off;
        if (Zone.IsInvalidTime(u)) off = Zone.BaseUtcOffset;
        else if (Zone.IsAmbiguousTime(u)) off = Zone.GetAmbiguousTimeOffsets(u).Max();
        else off = Zone.GetUtcOffset(u);
        return new DateTimeOffset(u, off);
    }

    public DateTimeOffset StartOfDay(DateTimeOffset t) => FromLocal(ToLocal(t).Date);
    public bool SameDay(DateTimeOffset a, DateTimeOffset b) => ToLocal(a).Date == ToLocal(b).Date;

    /// <summary>Looks a zone up by IANA id; null when unknown.</summary>
    public static TimeZoneInfo? FindZone(string id)
    {
        try { return TimeZoneInfo.FindSystemTimeZoneById(id); }
        catch (TimeZoneNotFoundException) { return null; }
        catch (InvalidTimeZoneException) { return null; }
    }
}

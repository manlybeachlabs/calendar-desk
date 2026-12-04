using System.Text.Json;
using System.Text.Json.Nodes;

namespace CalendarDesk.Core;

/// <summary>The last good list of meetings, kept on disk so a restart without a network still has something to show. One file in the settings
/// folder, written privately: {version, savedAt, source, accounts: {address: [events]}}. It holds the raw list (before the calendar ticks);
/// never the private calendar address and never a cookie.</summary>
public static class SavedMeetings
{
    public const string FileName = "saved-meetings.json";
    public sealed record Saved(DateTimeOffset SavedAt, string? Source, List<Event> Events, List<string>? AccountOrder = null);

    static string PathOf(CoreContext ctx) => Path.Combine(ctx.ConfigDir, FileName);

    public static void Save(CoreContext ctx, DateTimeOffset now, string? source, IEnumerable<Event> raw)
    {
        try
        {
            var accounts = new JsonObject();
            foreach (var g in raw.GroupBy(e => e.Account))
                accounts[g.Key] = new JsonArray(g.Select(e => (JsonNode?)ToJson(e)).ToArray());
            var o = new JsonObject { ["version"] = 1, ["savedAt"] = now.ToString("o"), ["source"] = source, ["accounts"] = accounts };
            PrivateFile.Write(ctx, PathOf(ctx), o.ToJsonString());
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }

    /// <summary>Null when there is no file, it is unreadable, or its version is not 1. Meetings that ended before the start of today are dropped.</summary>
    public static Saved? Load(CoreContext ctx)
    {
        try
        {
            if (JsonNode.Parse(File.ReadAllText(PathOf(ctx))) is not JsonObject o || (int?)o["version"] != 1) return null;
            var at = DateTimeOffset.Parse((string)o["savedAt"]!, System.Globalization.CultureInfo.InvariantCulture);
            var start = ctx.StartOfDay(ctx.Now);
            var events = new List<Event>();
            var order = new List<string>();
            foreach (var (addr, arr) in (JsonObject)o["accounts"]!)
            {
                order.Add(addr);
                foreach (var n in (JsonArray)arr!)
                    if (FromJson((JsonObject)n!) is { } e && e.End > start) events.Add(e);
            }
            return new Saved(at, (string?)o["source"], events.OrderBy(e => e.Start).ToList(), order);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidCastException or NullReferenceException or FormatException or InvalidOperationException) { return null; }
    }

    public static void ClearAll(CoreContext ctx)
    {
        try { File.Delete(PathOf(ctx)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }

    static JsonObject ToJson(Event e) => new()
    {
        ["uid"] = e.Uid, ["title"] = e.Title, ["start"] = e.Start.ToString("o"), ["end"] = e.End.ToString("o"), ["allDay"] = e.AllDay,
        ["joinUrl"] = e.JoinUrl?.AbsoluteString, ["location"] = e.Location, ["source"] = e.Source, ["pageUrl"] = e.PageUrl?.AbsoluteString,
        ["links"] = new JsonArray(e.Links.Select(l => (JsonNode?)new JsonObject { ["title"] = l.Title, ["url"] = l.Url.AbsoluteString, ["symbol"] = l.Symbol }).ToArray()),
        ["origin"] = new JsonObject
        {
            ["calendarId"] = e.Origin.CalendarId, ["calendarName"] = e.Origin.CalendarName, ["calendarColor"] = e.Origin.CalendarColor, ["account"] = e.Origin.Account,
            ["response"] = e.Origin.Response.Name(), ["organizerIsSelf"] = e.Origin.OrganizerIsSelf, ["eventType"] = e.Origin.EventType,
        },
    };

    static Event? FromJson(JsonObject j)
    {
        var inv = System.Globalization.CultureInfo.InvariantCulture;
        var og = (JsonObject)j["origin"]!;
        var links = new List<EventLink>();
        foreach (var n in (JsonArray)j["links"]!)
            if (Url.Parse((string?)n!["url"]) is { } u) links.Add(new EventLink((string)n["title"]!, u, (string)n["symbol"]!));
        var resp = ((string?)og["response"]) switch
        {
            "accepted" => Response.Accepted, "tentative" => Response.Tentative, "needsAction" => Response.NeedsAction, "declined" => Response.Declined, _ => Response.None,
        };
        return new Event
        {
            Uid = (string)j["uid"]!, Title = (string)j["title"]!, Start = DateTimeOffset.Parse((string)j["start"]!, inv), End = DateTimeOffset.Parse((string)j["end"]!, inv),
            AllDay = (bool)j["allDay"]!, JoinUrl = Url.Parse((string?)j["joinUrl"]), Location = (string?)j["location"] ?? "", Source = (string?)j["source"] ?? "",
            PageUrl = Url.Parse((string?)j["pageUrl"]), Links = links,
            Origin = new EventOrigin
            {
                CalendarId = (string?)og["calendarId"] ?? "", CalendarName = (string?)og["calendarName"] ?? "", CalendarColor = (string?)og["calendarColor"],
                Account = (string?)og["account"] ?? "", Response = resp, OrganizerIsSelf = (bool?)og["organizerIsSelf"] ?? false, EventType = (string?)og["eventType"] ?? "default",
            },
        };
    }
}

/// <summary>What both apps hold between reads: the raw list, when it was read, and how the last read went. Pure apart from the saved file.</summary>
public sealed class MeetingState
{
    readonly CoreContext _ctx;
    public MeetingState(CoreContext ctx) { _ctx = ctx; }

    public List<Event> Raw { get; private set; } = new();
    public DateTimeOffset? LastUpdated { get; private set; }
    public string? Source { get; private set; }
    public string? LastError { get; set; }
    public bool Offline { get; private set; }
    /// <summary>How many reads in a row found no network (0 after any other result), and when the last read ended.</summary>
    public int OfflineReads { get; private set; }
    public DateTimeOffset? LastReadAt { get; private set; }

    /// <summary>Offline and the wait of <see cref="OfflineBackoff"/> since the last read is over: time for the next try.</summary>
    public bool RetryDue(DateTimeOffset now) => Offline && (LastReadAt == null || now - LastReadAt.Value >= OfflineBackoff.Delay(OfflineReads));

    /// <summary>At start: the list of the last good read (null: nothing saved). It shows with the time it was read. With
    /// <paramref name="registry"/> (when it knows no accounts yet) the accounts of the list are seeded from it for the menu's dots and labels.</summary>
    public void Restore(SavedMeetings.Saved? saved, CalendarRegistry? registry = null)
    {
        if (saved == null) return;
        registry?.SeedFromSaved(saved.Events, saved.AccountOrder);
        Raw = saved.Events; LastUpdated = saved.SavedAt; Source = saved.Source; LastError = null; Offline = false;
    }

    public void Apply(LoadResult r, DateTimeOffset now)
    {
        ApplyResult(r, now);
        LastReadAt = now;
        OfflineReads = Offline ? OfflineReads + 1 : 0;
    }

    void ApplyResult(LoadResult r, DateTimeOffset now)
    {
        if (r.Events != null)
        {
            Raw = r.Raw ?? r.Events; LastUpdated = now; Source = r.Source; LastError = r.Problem; Offline = false;
            SavedMeetings.Save(_ctx, now, Source, Raw);
        }
        else if (r.SignedOut || r.Errors.Count == 0)   // a real sign-out, or no source at all (live off, no address): nothing to keep
        {
            Raw = new(); LastUpdated = null; Source = null; LastError = r.Problem; Offline = false;
            SavedMeetings.ClearAll(_ctx);
        }
        else
        {
            Offline = r.Offline; LastError = r.Problem;   // the list, its time and its source stay
        }
    }

    /// <summary>An empty list shown as read at <paramref name="now"/> (Linux with live updates off).</summary>
    public void ShowEmpty(DateTimeOffset now, string? problem)
    {
        Raw = new(); LastUpdated = now; Source = null; LastError = problem; Offline = false; OfflineReads = 0; LastReadAt = now;
        SavedMeetings.ClearAll(_ctx);
    }
}

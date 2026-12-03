namespace CalendarDesk.Linux;

public sealed record DocLink(string Title, string Url);

/// <summary>One meeting as the UI sees it. The shared core (platforms/dotnet-core) fills this through <see cref="IAgenda"/>.</summary>
public sealed record Meeting(string Uid, string Title, DateTime Start, DateTime End, bool AllDay, string Location,
                             string? JoinUrl, IReadOnlyList<DocLink> Links, string Account, string CalendarName, string Color, string? PageUrl);

public sealed record AgendaResult(IReadOnlyList<Meeting>? Meetings, string? Problem, string Source);

/// <summary>What the UI needs from the core. Fake data now; the real CalendarDesk.Core adapter later.</summary>
public interface IAgenda
{
    AgendaResult Load(DateTime from, DateTime to);
    /// <summary>Time source (tests move it with CALDESK_NOW_OFFSET_MIN).</summary>
    DateTime Now { get; }
}

/// <summary>Made-up meetings placed around "now" so every reminder state can be reached.</summary>
public sealed class FakeAgenda : IAgenda
{
    readonly TimeSpan _offset;
    public FakeAgenda() { _offset = TimeSpan.FromMinutes(double.TryParse(Environment.GetEnvironmentVariable("CALDESK_NOW_OFFSET_MIN"), out var m) ? m : 0); }
    public DateTime Now => DateTime.Now + _offset;
    public AgendaResult Load(DateTime from, DateTime to)
    {
        var d = DateTime.Today;
        var n = Now;
        DateTime At(int h, int m) => d.AddHours(h).AddMinutes(m);
        var t = new List<Meeting>
        {
            new("f1", "Standup", n.AddMinutes(-10), n.AddMinutes(5), false, "", "https://meet.google.com/abc-defg-hij", new List<DocLink>(), "me@example.com", "Work", "#4285f4", null),
            new("f2", "Design review", n.AddMinutes(3), n.AddMinutes(48), false, "", "https://zoom.us/j/123456789", new List<DocLink> { new("Spec: reminders", "https://docs.google.com/document/d/abc"), new("Mockups", "https://www.figma.com/file/xyz") }, "me@example.com", "Work", "#4285f4", null),
            new("f3", "Customer call", n.AddHours(3), n.AddHours(4), false, "", "https://teams.microsoft.com/l/meetup-join/19%3ameeting", new List<DocLink>(), "me@example.com", "Work", "#4285f4", null),
            new("f4", "Team offsite (all day)", d, d.AddDays(1), true, "Bondi", null, new List<DocLink>(), "me@example.com", "Work", "#4285f4", null),
            new("f5", "Planning", d.AddDays(1).AddHours(10), d.AddDays(1).AddHours(11), false, "", "https://meet.google.com/xyz-abcd-efg", new List<DocLink> { new("Agenda", "https://docs.google.com/document/d/def") }, "me@example.com", "Work", "#4285f4", null),
            new("f6", "Lunch with Sam", d.AddDays(1).AddHours(12), d.AddDays(1).AddHours(13), false, "Cafe", null, new List<DocLink>(), "me@example.com", "Personal", "#33b679", null),
        };
        return new AgendaResult(t, null, "fake");
    }
}

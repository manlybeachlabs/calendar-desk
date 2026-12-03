using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>Odd calendar text must never take the whole feed down: the one bad event is skipped, the others still show (found by the independent review).</summary>
public class OddInputTests
{
    static List<Event> Build(string body)
    {
        using var s = new Scenario();
        var text = "BEGIN:VCALENDAR\nVERSION:2.0\n" + body + "END:VCALENDAR\n";
        var (from, to) = s.Window;
        return EventBuilder.Build(s.Ctx, Ics.Parse(text), from, to, "test");
    }

    const string Good = "BEGIN:VEVENT\nUID:good@t\nDTSTART;TZID=Asia/Ho_Chi_Minh:20261201T100000\nDTEND;TZID=Asia/Ho_Chi_Minh:20261201T110000\nSUMMARY:Good one\nEND:VEVENT\n";

    [Theory]
    [InlineData("DTSTART;TZID=Asia/Tokyo:00010101T000000")]
    [InlineData("DTSTART;TZID=America/Los_Angeles:99991231T235959")]
    [InlineData("DTSTART;TZID=Asia/Ho_Chi_Minh:20261201T100000\nRRULE:FREQ=DAILY;INTERVAL=5000000")]
    [InlineData("DTSTART;TZID=Asia/Ho_Chi_Minh:20261201T100000\nRRULE:FREQ=WEEKLY;INTERVAL=2000000000")]
    [InlineData("DTSTART;TZID=Asia/Ho_Chi_Minh:20261201T100000\nRRULE:FREQ=MONTHLY;INTERVAL=2147483647")]
    public void OneBadEventIsSkippedAndTheOthersStay(string dtstart)
    {
        var events = Build($"BEGIN:VEVENT\nUID:bad@t\n{dtstart}\nSUMMARY:Bad\nEND:VEVENT\n" + Good);
        Assert.Contains(events, e => e.Title == "Good one");
    }
}

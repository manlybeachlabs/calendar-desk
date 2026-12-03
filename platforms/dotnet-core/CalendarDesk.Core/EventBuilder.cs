namespace CalendarDesk.Core;

public static class EventBuilder
{
    static string Prop(RawEvent r, string name) => r.First(name)?.Value ?? "";

    /// <summary>Turns parsed VEVENTs into events between <paramref name="from"/> and <paramref name="to"/>. <paramref name="origin"/> carries the
    /// calendar and the account the file stands for; with an account address the person's answer is the PARTSTAT of the ATTENDEE with that
    /// mailto: address, ORGANIZER with it means OrganizerIsSelf. Google's event type comes from X-GOOGLE-EVENT-TYPE (test files may use X-TEST-EVENT-TYPE).</summary>
    public static List<Event> Build(CoreContext ctx, IEnumerable<RawEvent> raws, DateTimeOffset from, DateTimeOffset to, string source, EventOrigin? origin = null)
    {
        var baseOrigin = origin ?? new EventOrigin();
        var rawList = raws.ToList();
        var overridden = new Dictionary<string, HashSet<long>>();
        foreach (var r in rawList)
            if (r.First("UID") is { } uid && r.First("RECURRENCE-ID") is { } rid && Ics.ParseDate(rid, ctx) is { } d)
            {
                if (!overridden.TryGetValue(uid.Value, out var set)) overridden[uid.Value] = set = new HashSet<long>();
                set.Add(d.Date.ToUnixTimeSeconds());
            }

        var outList = new List<Event>();
        foreach (var r in rawList)
        {
            try { BuildOne(ctx, r, rawList, overridden, baseOrigin, from, to, source, outList); }
            catch (ArgumentOutOfRangeException) { }   // one odd event (a date outside the calendar, a huge interval) is skipped, the rest still show
        }
        return outList;
    }

    static void BuildOne(CoreContext ctx, RawEvent r, List<RawEvent> rawList, Dictionary<string, HashSet<long>> overridden, EventOrigin baseOrigin, DateTimeOffset from, DateTimeOffset to, string source, List<Event> outList)
    {
        {
            if (r.First("STATUS")?.Value.ToUpperInvariant() == "CANCELLED") return;
            if (r.First("DTSTART") is not { } sp || Ics.ParseDate(sp, ctx) is not { } s) return;
            var uid = r.First("UID")?.Value ?? Guid.NewGuid().ToString();
            var title = Ics.Unescape(r.First("SUMMARY")?.Value ?? "(No title)");
            var loc = Ics.Unescape(Prop(r, "LOCATION"));
            var blob = string.Join("\n", new[] { "X-GOOGLE-CONFERENCE", "LOCATION", "URL", "DESCRIPTION" }
                .Select(k => r.First(k)?.Value).Where(v => v != null).Select(v => Ics.Unescape(v!)));
            var join = Links.FindJoinUrl(blob);
            var linkText = string.Join("\n", new[] { "DESCRIPTION", "URL" }.Select(k => r.First(k)?.Value).Where(v => v != null).Select(v => Ics.Unescape(v!)));
            var attach = r.TryGetValue("ATTACH", out var al) ? al.Select(a => (a.Params.TryGetValue("FILENAME", out var fn) ? fn : "", a.Value)).ToList() : new();
            var links = Links.Extract(linkText, loc, attach);

            var o = baseOrigin;
            var t = (r.First("X-GOOGLE-EVENT-TYPE") ?? r.First("X-TEST-EVENT-TYPE"))?.Value;
            if (!string.IsNullOrEmpty(t)) o = o with { EventType = t };
            if (baseOrigin.Account.Length > 0)
            {
                var me = baseOrigin.Account.ToLowerInvariant();
                static string Address(Prop p) { var v = p.Value.ToLowerInvariant(); return v.StartsWith("mailto:") ? v[7..] : v; }
                if (r.TryGetValue("ATTENDEE", out var atts) && atts.FirstOrDefault(a => Address(a) == me) is { } att)
                {
                    var ps = (att.Params.TryGetValue("PARTSTAT", out var p) ? p : "").ToUpperInvariant();
                    o = o with { Response = ps switch { "ACCEPTED" => Response.Accepted, "TENTATIVE" => Response.Tentative, "DECLINED" => Response.Declined, _ => Response.NeedsAction } };
                }
                if (r.First("ORGANIZER") is { } org && Address(org) == me) o = o with { OrganizerIsSelf = true };
            }

            var end = s.AllDay ? s.Date.AddSeconds(86400) : s.Date;
            if (r.First("DTEND") is { } ep && Ics.ParseDate(ep, ctx) is { } e) end = e.Date;
            var duration = end - s.Date;
            var oFinal = o;
            Event Make(DateTimeOffset st) => new()
            {
                Uid = uid, Title = title, Start = st, End = st + duration, AllDay = s.AllDay, JoinUrl = join, Location = loc,
                Source = source, Links = links, Origin = oFinal,
            };

            if (r.First("RRULE") is { } rr && !r.ContainsKey("RECURRENCE-ID"))
            {
                var rule = Recurrence.ParseRRule(rr.Value, sp.Params, ctx);
                var ex = new HashSet<long>();
                if (r.TryGetValue("EXDATE", out var exs))
                    foreach (var e0 in exs)
                        foreach (var v in e0.Value.Split(','))
                            if (Ics.ParseDate(e0 with { Value = v }, ctx) is { } d) ex.Add(d.Date.ToUnixTimeSeconds());
                var skip = overridden.TryGetValue(uid, out var sk) ? sk : new HashSet<long>();
                foreach (var st in Recurrence.Expand(s.Date, s.Zone, rule, to))
                {
                    if (st + duration <= from) continue;
                    var sec = st.ToUnixTimeSeconds();
                    if (ex.Contains(sec) || skip.Contains(sec)) continue;
                    outList.Add(Make(st));
                }
            }
            else if (s.Date < to && end > from) outList.Add(Make(s.Date));
        }
    }

    /// <summary>Merges lists in priority order: the earlier list wins on duplicates; sorted by start.</summary>
    public static List<Event> Merge(IEnumerable<IEnumerable<Event>> lists)
    {
        var seen = new HashSet<string>(); var outList = new List<Event>();
        foreach (var l in lists) foreach (var e in l) if (seen.Add(e.MeetingKey)) outList.Add(e);
        return outList.OrderBy(e => e.Start).ToList();
    }
}

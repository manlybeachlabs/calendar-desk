using System.Text.RegularExpressions;

namespace CalendarDesk.Core;

/// <summary>Where a link from an event goes.</summary>
public enum LinkRoute { CalendarApp, Browser, Refuse }

/// <summary>A call provider: the hosts its meeting links live on and, where the same host also serves other pages, the path a
/// meeting link must have. <c>Name</c> is what the Join button says ("Join Zoom").</summary>
public sealed record CallProvider(string Name, string[] Hosts, Func<string, bool>? Path = null);

public static partial class Links
{
    public const int LongestLink = 4096;

    static string[] Segments(string path) => path.Split('/', StringSplitOptions.RemoveEmptyEntries);
    static bool IsDigits(string s) => s.Length > 0 && s.All(char.IsDigit);

    /// <summary>Every call link that gets a Join button. A document link (Docs, Figma, Notion, Slack canvases, ...) is never on this list.</summary>
    public static readonly CallProvider[] CallProviders =
    {
        new("Google Meet", new[] { "meet.google.com" }),
        new("Zoom", new[] { "zoom.us", "zoomgov.com" }, p =>
        {
            var s = Segments(p); if (s.Length == 0) return false; var a = s[0];
            return a is "j" or "w" or "my" or "s" or "wc" || (a is "meeting" or "webinar" && s.Length > 1 && s[1] == "register");
        }),
        new("Zoom", new[] { "events.zoom.us" }, p => Segments(p).Length > 0),
        new("Microsoft Teams", new[] { "teams.microsoft.com", "teams.live.com", "teams.microsoft.us", "teams.cloud.microsoft" }, p =>
        {
            var s = Segments(p); if (s.Length == 0) return false; var a = s[0];
            var notCalls = new HashSet<string> { "file", "channel", "message", "chat", "team", "entity", "app", "task" };
            return (a == "l" && !notCalls.Contains(s.Length > 1 ? s[1] : "file")) || a is "meet" or "meeting" or "_" or "dl";
        }),
        new("Webex", new[] { "webex.com" }, p => Segments(p).Length > 0),
        new("Whereby", new[] { "whereby.com" }),
        new("GoTo Meeting", new[] { "meet.goto.com", "gotomeet.me" }, p => Segments(p).Length > 0),
        new("GoTo Meeting", new[] { "gotomeeting.com" }, p => Segments(p).FirstOrDefault() == "join"),
        new("GoTo Meeting", new[] { "app.goto.com" }, p => Segments(p).FirstOrDefault() is "meeting" or "join"),
        new("Slack Huddle", new[] { "app.slack.com" }, p => Segments(p).FirstOrDefault() == "huddle"),
        new("Jitsi Meet", new[] { "meet.jit.si" }, p => Segments(p).Length > 0),
        new("Amazon Chime", new[] { "chime.aws" }, p => Segments(p).FirstOrDefault() is { } f && IsDigits(f)),
        new("RingCentral", new[] { "meetings.ringcentral.com", "v.ringcentral.com" }, p => Segments(p).Length > 0),
        new("BlueJeans", new[] { "bluejeans.com" }, p => Segments(p).FirstOrDefault() is { } f && IsDigits(f)),
        new("Discord", new[] { "discord.gg" }, p => Segments(p).Length > 0),
        new("Discord", new[] { "discord.com" }, p => Segments(p).FirstOrDefault() == "invite"),
        new("Skype", new[] { "join.skype.com" }, p => Segments(p).Length > 0),
        new("FaceTime", new[] { "facetime.apple.com" }, p => Segments(p).FirstOrDefault() == "join"),
    };

    public static CallProvider? CallProviderFor(Url url)
    {
        var scheme = url.Scheme?.ToLowerInvariant();
        if (scheme is not ("https" or "http") || url.Host is not { } h0) return null;
        var host = h0.ToLowerInvariant();
        // Webex's own site, not a meeting
        if (host == "webex.com" || new[] { "www", "help", "blog", "developer", "community", "status", "apphub", "pricing", "settings" }.Any(x => host == x + ".webex.com")) return null;
        // Teams /v2/ is the new client: a call only with meetingjoin in the address
        if ((host is "teams.microsoft.com" or "teams.live.com" or "teams.cloud.microsoft" or "teams.microsoft.us" || host.EndsWith(".teams.microsoft.us"))
            && Segments(url.Path).FirstOrDefault() == "v2")
            return (url.Query ?? "").ToLowerInvariant().Contains("meetingjoin") ? CallProviders.First(p => p.Name == "Microsoft Teams") : null;
        return CallProviders.FirstOrDefault(p => p.Hosts.Any(h => host == h || host.EndsWith("." + h)) && (p.Path?.Invoke(url.Path) ?? true));
    }

    /// <summary>A Zoom page that is neither a call nor worth keeping as a link: the local dial-in numbers page (/u/...).</summary>
    public static bool IsZoomNonCall(Url url)
    {
        var host = (url.Host ?? "").ToLowerInvariant();
        if (!new[] { "zoom.us", "zoomgov.com" }.Any(h => host == h || host.EndsWith("." + h))) return false;
        return Segments(url.Path).FirstOrDefault() == "u";
    }

    public static bool IsJoinUrl(Url url) => CallProviderFor(url) != null;

    /// <summary>"Google Meet", "Zoom"... for the Join button.</summary>
    public static string CallServiceName(Url url) => CallProviderFor(url)?.Name ?? (url.Host ?? "").ToLowerInvariant();

    /// <summary>Google-owned pages open in the Calendar window (same sign-in); everything else goes to the default browser.</summary>
    public static bool IsGoogleHost(string host) =>
        host == "google.com" || host.EndsWith(".google.com") || host == "g.co" || host.EndsWith(".googleusercontent.com");

    /// <summary>Only http and https pages with a host are ever opened (never javascript:, file:, data:, custom schemes, empty or huge text).</summary>
    public static LinkRoute Route(Url url)
    {
        var scheme = url.Scheme?.ToLowerInvariant();
        if (scheme is not ("http" or "https") || string.IsNullOrEmpty(url.Host) || url.AbsoluteString.Length > LongestLink) return LinkRoute.Refuse;
        return IsGoogleHost(url.Host.ToLowerInvariant()) ? LinkRoute.CalendarApp : LinkRoute.Browser;
    }

    public static string RouteName(LinkRoute r) => r switch { LinkRoute.CalendarApp => "calendarApp", LinkRoute.Browser => "browser", _ => "refuse" };

    [GeneratedRegex(@"https?://[^\s<>""\\]+")] private static partial Regex JoinCandidate();
    [GeneratedRegex(@"https?://[^\s<>""'\\]+")] private static partial Regex BareUrl();
    [GeneratedRegex(@"<a\s[^>]*?href\s*=\s*[""']([^""']+)[""'][^>]*>(.*?)</a>", RegexOptions.IgnoreCase | RegexOptions.Singleline)] private static partial Regex Anchor();
    [GeneratedRegex("<[^>]+>")] private static partial Regex Tags();

    public static Url? FindJoinUrl(string text)
    {
        foreach (Match m in JoinCandidate().Matches(text))
            if (CleanedUrl(m.Value) is { } u && IsJoinUrl(u)) return u;
        return null;
    }

    /// <summary>Decodes entities, trims trailing punctuation and unwraps Google's redirect links (google.com/url?q=...).</summary>
    public static Url? CleanedUrl(string raw)
    {
        var s = DecodeEntities(raw).Trim();
        while (s.Length > 0 && ".,)>;:]".Contains(s[^1])) s = s[..^1];
        var url = Url.Parse(s);
        if (url?.Scheme?.ToLowerInvariant() is not ("http" or "https")) return null;
        if (url.Host?.ToLowerInvariant() == "www.google.com" && url.Path == "/url")
        {
            var items = url.QueryItems();
            var target = items.Where(i => i.Name == "q").Select(i => i.Value).FirstOrDefault()
                ?? items.Where(i => i.Name == "url").Select(i => i.Value).FirstOrDefault();
            if (target != null && Url.Parse(target) is { } inner && inner.Scheme?.StartsWith("http") == true) url = inner;
        }
        return url;
    }

    public static string DecodeEntities(string s)
    {
        foreach (var (k, v) in new[] { ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&nbsp;", " ") })
            s = s.Replace(k, v);
        return s;
    }

    /// <summary>Text of an HTML fragment: tags removed, entities decoded, whitespace collapsed.</summary>
    public static string PlainText(string html) =>
        string.Join(" ", DecodeEntities(Tags().Replace(html, " ")).Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));

    /// <summary>Everything worth opening quickly from an event, in order: attachments first, then links in the description and location.
    /// Call links and calendar pages are left out: those have their own buttons.</summary>
    public static List<EventLink> Extract(string description, string location, IEnumerable<(string Title, string Url)>? attachments = null)
    {
        var outList = new List<EventLink>();
        var seen = new HashSet<string>();

        void Add(string raw, string? title)
        {
            if (CleanedUrl(raw) is not { } url || url.Host is not { Length: > 0 } h0) return;
            var host = h0.ToLowerInvariant();
            if (IsJoinUrl(url) || IsZoomNonCall(url) || host is "calendar.google.com" or "accounts.google.com" or "support.google.com") return;
            var key = host + url.Path.Trim('/') + (url.Query != null ? "?" + url.Query : "");
            if (!seen.Add(key)) return;
            var label = title?.Trim() ?? "";
            outList.Add(new EventLink(label.Length == 0 || label.StartsWith("http") ? DefaultTitle(url) : label, url, SymbolName(url)));
        }

        if (attachments != null) foreach (var a in attachments) Add(a.Url, a.Title);
        var text = description + "\n" + location;
        foreach (Match m in Anchor().Matches(text)) Add(m.Groups[1].Value, PlainText(m.Groups[2].Value));
        text = Anchor().Replace(text, " ");
        foreach (Match m in BareUrl().Matches(text)) Add(m.Value, null);
        return outList;
    }

    public static string DefaultTitle(Url url)
    {
        var host = (url.Host ?? "").ToLowerInvariant();
        var path = url.Path;
        if (host == "docs.google.com")
        {
            if (path.StartsWith("/document")) return "Google Doc";
            if (path.StartsWith("/spreadsheets")) return "Google Sheet";
            if (path.StartsWith("/presentation")) return "Google Slides";
            if (path.StartsWith("/forms")) return "Google Form";
        }
        if (host == "drive.google.com") return path.Contains("/folders") ? "Drive folder" : "Drive file";
        if (host.EndsWith("notion.so") || host.EndsWith("notion.site")) return "Notion page";
        if (host is "github.com" or "www.github.com")
        {
            var parts = path.Split('/', StringSplitOptions.RemoveEmptyEntries).Take(2).ToArray();
            if (parts.Length > 0) return string.Join("/", parts);
        }
        if (host.EndsWith("figma.com")) return "Figma file";
        if (host.EndsWith("linear.app")) return "Linear issue";
        var bare = host.StartsWith("www.") ? host[4..] : host;
        var tail = path is "/" or "" ? "" : path;
        var full = bare + tail;
        var runes = full.EnumerateRunes().ToList();
        return runes.Count > 40 ? string.Concat(runes.Take(39).Select(r => r.ToString())) + "…" : full;
    }

    public static string SymbolName(Url url)
    {
        var host = (url.Host ?? "").ToLowerInvariant();
        var path = url.Path;
        if (host == "docs.google.com")
        {
            if (path.StartsWith("/spreadsheets")) return "tablecells";
            if (path.StartsWith("/presentation")) return "play.rectangle";
            if (path.StartsWith("/forms")) return "checklist";
            return "doc.text";
        }
        if (host == "drive.google.com") return path.Contains("/folders") ? "folder" : "doc";
        if (host == "github.com") return "chevron.left.forwardslash.chevron.right";
        if (host.EndsWith("notion.so") || host.EndsWith("notion.site")) return "doc.text";
        return "link";
    }

    // ---- Pages inside the Calendar window ----

    /// <summary>Week view on the event's day; with <paramref name="eid"/> the event is pre-selected.</summary>
    public static Url? WeekViewUrl(CoreContext ctx, string? eid, DateTimeOffset start)
    {
        var d = ctx.ToLocal(start);
        return Url.Parse($"https://calendar.google.com/calendar/u/0/r/week/{d.Year}/{d.Month}/{d.Day}" + (eid != null ? "?eid=" + Url.PctEncode(eid) : ""));
    }

    /// <summary>The page of one event inside the Calendar window, from the htmlLink Google returns. Null when the link has no eid.</summary>
    public static Url? EventPageUrl(CoreContext ctx, string? htmlLink, DateTimeOffset start)
    {
        var eid = Url.Parse(htmlLink)?.QueryItems().FirstOrDefault(i => i.Name == "eid").Value;
        return string.IsNullOrEmpty(eid) ? null : WeekViewUrl(ctx, eid, start);
    }
}

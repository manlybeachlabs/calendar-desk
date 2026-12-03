using System.Text;

namespace CalendarDesk.Core;

/// <summary>Every link to Manly Beach Labs, to this project and to its sibling apps is built by <see cref="Utm"/>, so the tag
/// convention lives in one place: utm_source always "calendar-desk"; medium app|github|release; campaign settings|first_run|menu|readme|release_notes|reminder.</summary>
public static class Brand
{
    public const string Name = "Manly Beach Labs";
    public const string Website = "https://manlybeachlabs.com";
    public const string X = "https://x.com/manlybeachlabs";
    public const string Repo = "https://github.com/manlybeachlabs/calendar-desk";
    public const string License = "MIT";
    /// <summary>Accent of Calendar Desk's own windows: purple (light, dark) and the lighter purple used for link text on dark.</summary>
    public const string AccentLight = "#6450D5", AccentDark = "#7961E3", AccentTextDark = "#A898F0";
}

public static class Utm
{
    public const string Source = "calendar-desk";
    public static readonly HashSet<string> Mediums = new() { "app", "github", "release" };
    public static readonly HashSet<string> Campaigns = new() { "settings", "first_run", "menu", "readme", "release_notes", "reminder" };
    public static readonly HashSet<string> Contents = new() { "website", "x", "github", "whats_new", "apps", "download" };

    /// <summary>The base plus the four utm_ tags (existing query items are kept). A bare host gets the path "/".</summary>
    public static Url Make(string baseUrl, string medium, string campaign, string content)
    {
        var u = Url.Parse(baseUrl)!;
        var sb = new StringBuilder($"{u.Scheme}://{u.Host}");
        sb.Append(u.RawPath.Length == 0 ? "/" : u.RawPath);
        sb.Append('?');
        if (!string.IsNullOrEmpty(u.Query)) sb.Append(u.Query).Append('&');
        sb.Append($"utm_source={Source}&utm_medium={medium}&utm_campaign={campaign}&utm_content={content}");
        if (u.Fragment != null) sb.Append('#').Append(u.Fragment);
        return Url.Parse(sb.ToString())!;
    }

    /// <summary>Host and path only, no query (the utm_ tags are not for people to read).</summary>
    public static string LinkTooltip(Url url) => (url.Host ?? "") + url.RawPath;
}

public sealed record BrandLink(string Id, Url Url)
{
    public bool FollowsConvention
    {
        get
        {
            var q = Url.QueryItems().GroupBy(i => i.Name).ToDictionary(g => g.Key, g => g.First().Value);
            string G(string k) => q.TryGetValue(k, out var v) ? v : "";
            return G("utm_source") == Utm.Source && Utm.Mediums.Contains(G("utm_medium")) && Utm.Campaigns.Contains(G("utm_campaign")) && Utm.Contents.Contains(G("utm_content"));
        }
    }
}

public static class BrandLinks
{
    static Url Make(string b, string campaign, string content) => Utm.Make(b, "app", campaign, content);
    public static Url SettingsWebsite => Make(Brand.Website, "settings", "website");
    public static Url SettingsX => Make(Brand.X, "settings", "x");
    public static Url SettingsGitHub => Make(Brand.Repo, "settings", "github");
    public static Url SettingsWhatsNew => Make(Brand.Repo + "/releases", "settings", "whats_new");
    public static Url MenuWebsite => Make(Brand.Website, "menu", "website");
    public static Url MenuX => Make(Brand.X, "menu", "x");
    public static Url MenuGitHub => Make(Brand.Repo, "menu", "github");
    public static Url ReminderWebsite => Make(Brand.Website, "reminder", "website");
    public static Url ReminderX => Make(Brand.X, "reminder", "x");
    public static Url ReminderGitHub => Make(Brand.Repo, "reminder", "github");
    public static Url FirstRunWebsite => Make(Brand.Website, "first_run", "website");

    /// <summary>Every brand link of the app, in a stable order (compared with the golden file).</summary>
    public static IReadOnlyList<BrandLink> All => new BrandLink[]
    {
        new("settings.website", SettingsWebsite), new("settings.x", SettingsX), new("settings.github", SettingsGitHub),
        new("settings.whats-new", SettingsWhatsNew), new("first_run.website", FirstRunWebsite),
        new("menu.website", MenuWebsite), new("menu.x", MenuX), new("menu.github", MenuGitHub),
        new("reminder.website", ReminderWebsite), new("reminder.x", ReminderX), new("reminder.github", ReminderGitHub),
    };
}

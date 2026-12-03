namespace CalendarDesk.Linux;

/// <summary>Links to Manly Beach Labs, tagged like the Mac app (utm_source=calendar-desk, medium, campaign, content).</summary>
public static class Brand
{
    public const string Name = "Manly Beach Labs";
    public const string Website = "https://manlybeachlabs.com", X = "https://x.com/manlybeachlabs", Repo = "https://github.com/manlybeachlabs/calendar-desk";
    public static string Utm(string baseUrl, string campaign, string content, bool tags = true)
    {
        var u = new Uri(baseUrl);
        if (!tags) return u.AbsoluteUri;
        var q = $"utm_source=calendar-desk&utm_medium=app&utm_campaign={campaign}&utm_content={content}";
        return $"{u.GetLeftPart(UriPartial.Path)}{(u.Query.Length > 1 ? u.Query + "&" : "?")}{q}";
    }
}

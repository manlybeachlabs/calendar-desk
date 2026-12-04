using System.Text;
using System.Text.RegularExpressions;

namespace CalendarDesk.Core;

/// <summary>What a scrub removed, per kind (the six counts of the report contract).</summary>
public readonly record struct Removed(int Emails = 0, int Names = 0, int Paths = 0, int Links = 0, int Tokens = 0, int Titles = 0)
{
    public static Removed operator +(Removed a, Removed b) => new(a.Emails + b.Emails, a.Names + b.Names, a.Paths + b.Paths, a.Links + b.Links, a.Tokens + b.Tokens, a.Titles + b.Titles);
    public bool IsNone => Emails + Names + Paths + Links + Tokens + Titles == 0;
    public Removed Plus(string category, int n) => category switch
    {
        "emails" => this with { Emails = Emails + n }, "names" => this with { Names = Names + n }, "paths" => this with { Paths = Paths + n },
        "links" => this with { Links = Links + n }, "tokens" => this with { Tokens = Tokens + n }, "titles" => this with { Titles = Titles + n },
        _ => throw new ArgumentException("unknown category " + category),
    };
}

/// <summary>What cannot be found by pattern: the meeting titles the app holds, the person's full name, the computer name and the account name (docs/spec-report-form.md section 1).</summary>
public sealed record ScrubLiterals(IReadOnlyList<string>? Titles = null, string? FullName = null, string? Host = null, string? User = null)
{
    public static readonly ScrubLiterals None = new();
}

/// <summary>The scrubber: one pure function, <see cref="Scrub"/>, for every log line written to disk and every file of a report. Must equal shared/tests/report_reference.py.</summary>
public static class Scrubber
{
    public const string Version = "2";

    public sealed record Rule(string Id, string Category, string Pattern, string Flags, string Replacement);

    /// <summary>The table of shared/tests/report-contract/rules.json (version 2); a test compares the two.</summary>
    public static readonly IReadOnlyList<Rule> Rules = new Rule[]
    {
        new("marked-title", "titles", "\\[\\[title:[^\\]\\n]*\\]\\]", "", "[title]"),
        new("private-key", "tokens", "-----BEGIN [A-Z ]{0,40}PRIVATE KEY-----[\\s\\S]{0,16384}?-----END [A-Z ]{0,40}PRIVATE KEY-----", "", "[private key]"),
        new("meeting-link", "links", "\\b(?:https?://)?(?:meet\\.google\\.com|(?:[a-z0-9-]{1,63}\\.)?zoom\\.us|teams\\.microsoft\\.com|teams\\.live\\.com|[a-z0-9-]{1,63}\\.webex\\.com|whereby\\.com|meet\\.jit\\.si|calendar\\.google\\.com/calendar/ical)/[^\\s\\\"'<>)\\]]{0,2048}", "i", "[meeting link]"),
        new("url-query", "links", "\\b((?:https?|ftp)://[^\\s\\\"'<>?#)\\]]{1,2048})[?#][^\\s\\\"'<>)\\]\\[][^\\s\\\"'<>)\\]]{0,2048}", "i", "$1?[removed]"),
        new("cookie-header", "tokens", "^([ \\t]*(?:set-)?cookie[ \\t]*:)[ \\t]*[^\\s\\[].*$", "im", "$1 [token]"),
        new("authorization", "tokens", "\\b(bearer|basic)[ \\t]+[A-Za-z0-9._~+/=-]{8,4096}", "i", "$1 [token]"),
        new("jwt", "tokens", "\\beyJ[A-Za-z0-9_-]{5,4096}\\.[A-Za-z0-9_-]{5,4096}\\.[A-Za-z0-9_-]{5,4096}", "", "[token]"),
        new("known-key", "tokens", "\\b(?:ghp_[A-Za-z0-9]{20,512}|github_pat_[A-Za-z0-9_]{20,512}|sk-[A-Za-z0-9_-]{20,512}|xox[abprs]-[A-Za-z0-9-]{10,512}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|ya29\\.[0-9A-Za-z_-]{20,512})", "", "[token]"),
        new("secret-value", "tokens", "\\b((?:access_token|refresh_token|id_token|auth_token|token|api[_-]?key|secret|client_secret|password|passwd|pwd|session|session_?id|sid|ssid|hsid|apisid|sapisid|__Secure-[A-Za-z0-9-]+)\"?[ \\t]*[:=][ \\t]*\"?)[^\\s\"&;,\\[][^\\s\"&;,]{3,4096}", "i", "$1[token]"),
        new("email", "emails", "[A-Za-z0-9._%+-]{1,64}@[A-Za-z0-9-]{1,63}(?:\\.[A-Za-z0-9-]{1,63}){0,8}\\.[A-Za-z]{2,24}", "", "[email]"),
        new("email-encoded", "emails", "[A-Za-z0-9._+-]{1,64}%40[A-Za-z0-9-]{1,63}(?:\\.[A-Za-z0-9-]{1,63}){0,8}\\.[A-Za-z]{2,24}", "", "[email]"),
        new("windows-home", "names", "\\b[A-Za-z]:[\\\\/]+Users[\\\\/]+[^\\\\/\\r\\n\\t\"\\':]+", "i", "~"),
        new("mac-home", "names", "/Users/[^/\\s\"':]+", "", "~"),
        new("linux-home", "names", "/home/[^/\\s\"':]+", "", "~"),
        new("linux-media", "names", "/(media|run/media)/[^/\\s\"\\':\\[][^/\\s\"\\':]*", "", "/$1/[user]"),
        new("host-name", "names", "\\b[A-Za-z0-9][A-Za-z0-9'\u2019-]{0,62}\\.local\\b", "", "[host].local"),
        new("mac-address", "names", "\\b(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\\b", "", "[mac]"),
        new("ipv4", "names", "\\b(?:[0-9]{1,3}\\.){3}[0-9]{1,3}\\b", "", "[ip]"),
        new("mac-temp", "paths", "/(?:private/)?var/folders/[A-Za-z0-9_+-]+/[A-Za-z0-9_+-]+", "", "/var/folders/[temp]"),
        new("volume-name", "paths", "/Volumes/[^/\\r\\n\\t\"\\[][^/\\r\\n\\t\"]*", "", "/Volumes/[disk]"),
    };

    static readonly (Rule Rule, Regex Regex)[] Compiled = Rules.Select(r => (r, new Regex(r.Pattern,
        RegexOptions.CultureInvariant | (r.Flags.Contains('i') ? RegexOptions.IgnoreCase : 0) | (r.Flags.Contains('m') ? RegexOptions.Multiline : 0)))).ToArray();

    /// <summary>Step 0: line endings become \n and the characters the service refuses are dropped.</summary>
    public static string Clean(string text)
    {
        if (text.Length == 0) return text;
        text = text.Replace("\r\n", "\n").Replace('\r', '\n');
        StringBuilder? sb = null;
        for (int i = 0; i < text.Length; i++)
        {
            if (Refused(text[i])) { sb ??= new StringBuilder(text, 0, i, text.Length); }
            else sb?.Append(text[i]);
        }
        return sb?.ToString() ?? text;
    }

    static bool Refused(char c) =>
        c <= '\u0008' || c is '\u000B' or '\u000C' || (c >= '\u000E' && c <= '\u001F') || c == '\u007F' || c == '\u00AD' || c == '\u061C'
        || (c >= '\u200B' && c <= '\u200F') || (c >= '\u2028' && c <= '\u202E') || (c >= '\u2060' && c <= '\u2069') || c == '\uFEFF';

    static readonly string[] Placeholders = { "email", "name", "user", "host", "title", "token", "ip", "mac", "removed", "temp", "disk", "meeting link", "private key", "local" };

    const RegexOptions LiteralOptions = RegexOptions.CultureInvariant | RegexOptions.IgnoreCase;

    /// <summary>The computer name in the forms the spec lists, longest first, each once.</summary>
    public static IReadOnlyList<string> HostForms(string host)
    {
        var forms = new List<string> { host, host.Replace(' ', '-'), host.Replace("'", "").Replace("\u2019", "").Replace(' ', '-') };
        return forms.Where(f => f.Length >= 3).Distinct(StringComparer.Ordinal).OrderByDescending(f => f.Length).ToList();
    }

    /// <summary>Cleans, replaces the literals, applies the rules; returns the text and what was removed.</summary>
    public static (string Text, Removed Removed) Scrub(string text, ScrubLiterals? literals = null)
    {
        text = Clean(text);
        var removed = new Removed();
        foreach (var (rule, regex) in Compiled)
        {
            int n = 0;
            text = regex.Replace(text, m => { n++; return rule.Replacement.Contains("$1") ? rule.Replacement.Replace("$1", m.Groups[1].Value) : rule.Replacement; });
            if (n > 0) removed = removed.Plus(rule.Category, n);
        }
        literals ??= ScrubLiterals.None;
        string Lit(string t, string lit, string repl, string cat, bool word)
        {
            if (lit.Length < 3 || Placeholders.Any(w => w.Contains(lit.ToLowerInvariant(), StringComparison.Ordinal))) return t;
            int n = 0;
            var p = Regex.Escape(lit);
            if (word) p = "(?<!\\w)" + p + "(?!\\w)";
            var r = Regex.Replace(t, p, _ => { n++; return repl; }, LiteralOptions);
            removed = removed.Plus(cat, n);
            return r;
        }
        foreach (var title in literals.Titles ?? Array.Empty<string>()) if (!string.IsNullOrEmpty(title)) text = Lit(text, title, "[title]", "titles", false);
        if (!string.IsNullOrEmpty(literals.FullName)) text = Lit(text, literals.FullName, "[name]", "names", false);
        if (!string.IsNullOrEmpty(literals.Host)) foreach (var f in HostForms(literals.Host)) text = Lit(text, f, "[host]", "names", false);
        if (!string.IsNullOrEmpty(literals.User)) text = Lit(text, literals.User, "[user]", "names", true);
        return (text, removed);
    }

    /// <summary>The scrubbed text only (a log line).</summary>
    public static string Text(string text, ScrubLiterals? literals = null) => Scrub(text, literals).Text;
}

using System.Text;
using System.Text.RegularExpressions;

namespace CalendarDesk.Core;

/// <summary>A small, predictable URL (the Mac code leans on Foundation's URL; this is the part the rules need).
/// <c>Path</c> is percent-decoded like Swift's <c>URL.path</c>; <c>AbsoluteString</c> is the text as given.</summary>
public sealed partial class Url : IEquatable<Url>
{
    public string AbsoluteString { get; }
    public string? Scheme { get; }
    public string? Host { get; }
    public string Path { get; }
    public string RawPath { get; }
    public string? Query { get; }
    public string? Fragment { get; }

    private Url(string s, string? scheme, string? host, string rawPath, string? query, string? fragment)
    {
        AbsoluteString = s; Scheme = scheme; Host = host; RawPath = rawPath; Query = query; Fragment = fragment;
        Path = Decode(rawPath);
    }

    [GeneratedRegex(@"^(?:([A-Za-z][A-Za-z0-9+.\-]*):)?(?://([^/?#]*))?([^?#]*)(?:\?([^#]*))?(?:#(.*))?$", RegexOptions.Singleline)]
    private static partial Regex Shape();

    /// <summary>Null for an empty or unparseable string (like <c>URL(string:)</c> returning nil).</summary>
    public static Url? Parse(string? s)
    {
        if (string.IsNullOrEmpty(s)) return null;
        foreach (var c in s)
            if (c is ' ' or '\n' or '\r' or '\t' or '"' or '<' or '>' or '\\' or '^' or '`' or '{' or '|' or '}') return null;
        var m = Shape().Match(s);
        if (!m.Success) return null;
        string? scheme = m.Groups[1].Success ? m.Groups[1].Value : null;
        string? host = null;
        if (m.Groups[2].Success)
        {
            var auth = m.Groups[2].Value;
            var at = auth.LastIndexOf('@'); if (at >= 0) auth = auth[(at + 1)..];
            if (!auth.StartsWith('[')) { var colon = auth.LastIndexOf(':'); if (colon >= 0) auth = auth[..colon]; }
            host = auth;
        }
        return new Url(s, scheme, host, m.Groups[3].Value, m.Groups[4].Success ? m.Groups[4].Value : null, m.Groups[5].Success ? m.Groups[5].Value : null);
    }

    public static string Decode(string s)
    {
        if (!s.Contains('%')) return s;
        var bytes = new List<byte>();
        for (int i = 0; i < s.Length; i++)
        {
            if (s[i] == '%' && i + 2 < s.Length &&Uri.IsHexDigit(s[i + 1]) && Uri.IsHexDigit(s[i + 2]))
            { bytes.Add(Convert.ToByte(s.Substring(i + 1, 2), 16)); i += 2; }
            else bytes.AddRange(Encoding.UTF8.GetBytes(s[i].ToString()));
        }
        return Encoding.UTF8.GetString(bytes.ToArray());
    }

    /// <summary>Percent-encodes everything but letters, digits and -._~ (the Mac app's <c>pctEncode</c>).</summary>
    public static string PctEncode(string s)
    {
        var sb = new StringBuilder();
        foreach (var b in Encoding.UTF8.GetBytes(s))
        {
            char c = (char)b;
            if (b < 128 && (char.IsAsciiLetterOrDigit(c) || c is '-' or '.' or '_' or '~')) sb.Append(c);
            else sb.Append('%').Append(b.ToString("X2"));
        }
        return sb.ToString();
    }

    /// <summary>Query items with names and values percent-decoded ('+' is kept).</summary>
    public IReadOnlyList<(string Name, string Value)> QueryItems()
    {
        var o = new List<(string, string)>();
        if (string.IsNullOrEmpty(Query)) return o;
        foreach (var part in Query.Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var i = part.IndexOf('=');
            o.Add(i < 0 ? (Decode(part), "") : (Decode(part[..i]), Decode(part[(i + 1)..])));
        }
        return o;
    }

    public bool Equals(Url? other) => other is not null && other.AbsoluteString == AbsoluteString;
    public override bool Equals(object? obj) => obj is Url u && Equals(u);
    public override int GetHashCode() => AbsoluteString.GetHashCode();
    public override string ToString() => AbsoluteString;
}

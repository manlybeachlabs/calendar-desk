import Foundation

/// A document or web page that belongs to an event: Drive attachments and links found in the description or location.
struct EventLink {
    var title: String
    var url: URL
    var symbol: String          // SF Symbol name for the menu
}

let joinHosts = ["meet.google.com", "zoom.us", "teams.microsoft.com", "teams.live.com", "webex.com", "whereby.com", "gotomeet.me"]

func isJoinHost(_ host: String) -> Bool {
    joinHosts.contains { host == $0 || host.hasSuffix("." + $0) }
}

/// Google-owned pages open in the Calendar app (same sign-in); everything else goes to the default browser.
func isGoogleHost(_ host: String) -> Bool {
    host == "google.com" || host.hasSuffix(".google.com") || host == "g.co" || host.hasSuffix(".googleusercontent.com")
}

/// Everything worth opening quickly from an event, in order: attachments first, then links in the description and location.
/// Call links (Meet, Zoom, ...) and calendar pages are left out: those have their own buttons.
func extractLinks(description: String, location: String, attachments: [(title: String, url: String)] = []) -> [EventLink] {
    var out: [EventLink] = []
    var seen = Set<String>()

    func add(_ raw: String, title: String?) {
        guard let url = cleanedURL(raw), let host = url.host?.lowercased() else { return }
        if isJoinHost(host) || host == "calendar.google.com" || host == "accounts.google.com" || host == "support.google.com" { return }
        let key = host + url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + (url.query.map { "?" + $0 } ?? "")
        guard seen.insert(key).inserted else { return }
        let label = title.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        out.append(EventLink(title: label.isEmpty || label.hasPrefix("http") ? defaultTitle(for: url) : label,
                             url: url, symbol: symbolName(for: url)))
    }

    for a in attachments { add(a.url, title: a.title) }

    var text = description + "\n" + location
    // <a href="...">label</a>  (descriptions coming from the Google API are HTML)
    if let anchor = try? NSRegularExpression(pattern: "<a\\s[^>]*?href\\s*=\\s*[\"']([^\"']+)[\"'][^>]*>(.*?)</a>",
                                             options: [.caseInsensitive, .dotMatchesLineSeparators]) {
        let ns = text as NSString
        for m in anchor.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            add(ns.substring(with: m.range(at: 1)), title: plainText(ns.substring(with: m.range(at: 2))))
        }
        text = anchor.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length), withTemplate: " ")
    }
    // bare URLs
    if let bare = try? NSRegularExpression(pattern: "https?://[^\\s<>\"'\\\\]+") {
        let ns = text as NSString
        for m in bare.matches(in: text, range: NSRange(location: 0, length: ns.length)) { add(ns.substring(with: m.range), title: nil) }
    }
    return out
}

/// Decodes entities, trims trailing punctuation and unwraps Google's redirect links (google.com/url?q=...).
func cleanedURL(_ raw: String) -> URL? {
    var s = decodeEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
    while let l = s.last, ".,)>;:]".contains(l) { s.removeLast() }
    guard var url = URL(string: s), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
    if url.host?.lowercased() == "www.google.com", url.path == "/url",
       let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
       let target = (items.first { $0.name == "q" } ?? items.first { $0.name == "url" })?.value,
       let inner = URL(string: target), inner.scheme?.hasPrefix("http") == true {
        url = inner
    }
    return url
}

func decodeEntities(_ s: String) -> String {
    var r = s
    for (k, v) in ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&#x27;": "'", "&nbsp;": " "] {
        r = r.replacingOccurrences(of: k, with: v)
    }
    return r
}

/// Text of an HTML fragment: tags removed, entities decoded, whitespace collapsed.
func plainText(_ html: String) -> String {
    let noTags = html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
    return decodeEntities(noTags).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

func defaultTitle(for url: URL) -> String {
    let host = (url.host ?? "").lowercased()
    let path = url.path
    if host == "docs.google.com" {
        if path.hasPrefix("/document") { return "Google Doc" }
        if path.hasPrefix("/spreadsheets") { return "Google Sheet" }
        if path.hasPrefix("/presentation") { return "Google Slides" }
        if path.hasPrefix("/forms") { return "Google Form" }
    }
    if host == "drive.google.com" { return path.contains("/folders") ? "Drive folder" : "Drive file" }
    if host.hasSuffix("notion.so") || host.hasSuffix("notion.site") { return "Notion page" }
    if host == "github.com" || host == "www.github.com" {
        let parts = path.split(separator: "/").prefix(2)
        if !parts.isEmpty { return parts.joined(separator: "/") }
    }
    if host.hasSuffix("figma.com") { return "Figma file" }
    if host.hasSuffix("linear.app") { return "Linear issue" }
    let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    let tail = path == "/" || path.isEmpty ? "" : path
    let full = bare + tail
    return full.count > 40 ? String(full.prefix(39)) + "…" : full
}

func symbolName(for url: URL) -> String {
    let host = (url.host ?? "").lowercased()
    let path = url.path
    if host == "docs.google.com" {
        if path.hasPrefix("/spreadsheets") { return "tablecells" }
        if path.hasPrefix("/presentation") { return "play.rectangle" }
        if path.hasPrefix("/forms") { return "checklist" }
        return "doc.text"
    }
    if host == "drive.google.com" { return path.contains("/folders") ? "folder" : "doc" }
    if host == "github.com" { return "chevron.left.forwardslash.chevron.right" }
    if host.hasSuffix("notion.so") || host.hasSuffix("notion.site") { return "doc.text" }
    return "link"
}

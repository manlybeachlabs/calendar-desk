import Foundation

/// A document or web page that belongs to an event: Drive attachments and links found in the description or location.
struct EventLink {
    var title: String
    var url: URL
    var symbol: String          // SF Symbol name for the menu
}

/// A call provider: the hosts its meeting links live on and, where the same host also serves other pages (the Slack app, GoTo's
/// web app, BlueJeans's own site), the path a meeting link must have. The name is what the Join button says ("Join Zoom").
struct CallProvider {
    var name: String
    var hosts: [String]                  // the host itself or any subdomain of it ("acme.webex.com" is webex.com)
    var path: ((String) -> Bool)? = nil  // nil: every path of the host is a call
}

private func segments(_ path: String) -> [String] { path.split(separator: "/").map(String.init) }
private func isDigits(_ s: String) -> Bool { !s.isEmpty && s.allSatisfy(\.isNumber) }

/// Every call link that gets a Join button (address shapes from the providers' own help pages, docs/research/call-links.md).
/// A document link (Docs, Figma, Notion, Slack canvases, ...) is never on this list, so it is never taken for a call.
let callProviders: [CallProvider] = [
    CallProvider(name: "Google Meet", hosts: ["meet.google.com"]),
    // Zoom: meetings, personal rooms, webinars and their registration pages; events.zoom.us is Zoom Events. Other zoom.us pages (local
    // dial-in numbers /u/..., recordings /rec/..., Zoom Docs) are not calls; extractLinks drops only the dial-in page.
    CallProvider(name: "Zoom", hosts: ["zoom.us", "zoomgov.com"], path: { p in
        let s = segments(p); guard let a = s.first else { return false }
        return ["j", "w", "my", "s", "wc"].contains(a) || (["meeting", "webinar"].contains(a) && s.dropFirst().first == "register") }),
    CallProvider(name: "Zoom", hosts: ["events.zoom.us"], path: { !segments($0).isEmpty }),
    // Teams: meeting links (/l/meetup-join/..., /meet/..., /meeting/..., /v2/?meetingjoin=true...), never files, channels, chats or apps (/l/file/...)
    CallProvider(name: "Microsoft Teams", hosts: ["teams.microsoft.com", "teams.live.com", "teams.microsoft.us", "teams.cloud.microsoft"], path: { p in
        let s = segments(p); guard let a = s.first else { return false }
        let notCalls: Set<String> = ["file", "channel", "message", "chat", "team", "entity", "app", "task"]
        // "_" is the browser address bar shape (/_#/l/meetup-join/...), "dl" the launcher (/dl/launcher/launcher.html?url=...meetup-join...)
        return (a == "l" && !notCalls.contains(s.dropFirst().first ?? "file")) || ["meet", "meeting", "_", "dl"].contains(a) }),
    // Webex: a site's meeting pages (acme.webex.com/meet/..., /join/..., /acme/j.php?MTID=...); help and the company's own site are not calls
    CallProvider(name: "Webex", hosts: ["webex.com"], path: { p in !segments(p).isEmpty }),
    CallProvider(name: "Whereby", hosts: ["whereby.com"]),
    // GoTo Meeting: meet.goto.com/<id>, global.gotomeeting.com/join/<id>, app.goto.com/meeting/<id>, gotomeet.me/<name>
    CallProvider(name: "GoTo Meeting", hosts: ["meet.goto.com", "gotomeet.me"], path: { !segments($0).isEmpty }),
    CallProvider(name: "GoTo Meeting", hosts: ["gotomeeting.com"], path: { segments($0).first == "join" }),
    CallProvider(name: "GoTo Meeting", hosts: ["app.goto.com"], path: { ["meeting", "join"].contains(segments($0).first ?? "") }),
    CallProvider(name: "Slack Huddle", hosts: ["app.slack.com"], path: { segments($0).first == "huddle" }),
    CallProvider(name: "Jitsi Meet", hosts: ["meet.jit.si"], path: { !segments($0).isEmpty }),
    CallProvider(name: "Amazon Chime", hosts: ["chime.aws"], path: { segments($0).first.map(isDigits) ?? false }),
    CallProvider(name: "RingCentral", hosts: ["meetings.ringcentral.com", "v.ringcentral.com"], path: { !segments($0).isEmpty }),
    // BlueJeans: bluejeans.com/<meeting id>[/<passcode>]; the rest of bluejeans.com is the company's own site
    CallProvider(name: "BlueJeans", hosts: ["bluejeans.com"], path: { segments($0).first.map(isDigits) ?? false }),
    CallProvider(name: "Discord", hosts: ["discord.gg"], path: { !segments($0).isEmpty }),
    CallProvider(name: "Discord", hosts: ["discord.com"], path: { segments($0).first == "invite" }),
    CallProvider(name: "Skype", hosts: ["join.skype.com"], path: { !segments($0).isEmpty }),
    CallProvider(name: "FaceTime", hosts: ["facetime.apple.com"], path: { segments($0).first == "join" }),
]

func callProvider(for url: URL) -> CallProvider? {
    guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", let host = url.host?.lowercased() else { return nil }
    // Webex's own site, not a meeting
    if host == "webex.com" || ["www", "help", "blog", "developer", "community", "status", "apphub", "pricing", "settings"].contains(where: { host == $0 + ".webex.com" }) { return nil }
    // Teams /v2/ is the new client: a call only with meetingjoin in the address
    if ["teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft"].contains(host) || host.hasSuffix(".teams.microsoft.us") || host == "teams.microsoft.us",
       segments(url.path).first == "v2" { return (url.query ?? "").lowercased().contains("meetingjoin") ? callProviders.first { $0.name == "Microsoft Teams" } : nil }
    return callProviders.first { p in
        p.hosts.contains { host == $0 || host.hasSuffix("." + $0) } && (p.path?(url.path) ?? true)
    }
}

/// A Zoom page that is neither a call nor worth keeping as a link: the local dial-in numbers page (/u/...) every invite carries.
/// Recordings, Zoom Docs and Clips stay as document links.
func isZoomNonCall(_ url: URL) -> Bool {
    let host = (url.host ?? "").lowercased()
    guard ["zoom.us", "zoomgov.com"].contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { return false }
    return segments(url.path).first == "u"
}

/// True for a call link: it gets a Join button and is left out of the event's document links.
func isJoinURL(_ url: URL) -> Bool { callProvider(for: url) != nil }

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
        if isJoinURL(url) || isZoomNonCall(url) || host == "calendar.google.com" || host == "accounts.google.com" || host == "support.google.com" { return }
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

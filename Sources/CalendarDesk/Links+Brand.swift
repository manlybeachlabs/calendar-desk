import Foundation

// MARK: - Brand links
// Every link to Manly Beach Labs, to this project and to its sibling apps is built by `utmURL` below, so the tag
// convention lives in exactly one place. The same convention is written down in docs/marketing.md.
//
//   utm_source   always "calendar-desk"
//   utm_medium   app | github | release
//   utm_campaign settings | first_run | menu | readme | release_notes | reminder
//   utm_content  website | x | github | whats_new | apps | download
//
// The tags only travel inside a link the user clicks. The app sends nothing by itself.

enum Brand {
    static let name = "Manly Beach Labs"
    static let website = "https://manlybeachlabs.com"
    static let x = "https://x.com/manlybeachlabs"
    static let repo = "https://github.com/manlybeachlabs/calendar-desk"
    static let license = "MIT"
}

enum UTM {
    static let source = "calendar-desk"
    static let mediums: Set<String> = ["app", "github", "release"]
    static let campaigns: Set<String> = ["settings", "first_run", "menu", "readme", "release_notes", "reminder"]
    static let contents: Set<String> = ["website", "x", "github", "whats_new", "apps", "download"]
}

/// `base` plus the four utm_ tags of the convention (existing query items are kept). A bare host gets the path "/".
func utmURL(_ base: String, medium: String, campaign: String, content: String) -> URL {
    guard var c = URLComponents(string: base) else { return URL(string: base) ?? URL(string: Brand.website)! }
    if c.path.isEmpty { c.path = "/" }
    c.queryItems = (c.queryItems ?? []) + [
        URLQueryItem(name: "utm_source", value: UTM.source),
        URLQueryItem(name: "utm_medium", value: medium),
        URLQueryItem(name: "utm_campaign", value: campaign),
        URLQueryItem(name: "utm_content", value: content),
    ]
    return c.url ?? URL(string: base)!
}

/// Tooltip text for a link: host and path only, no query (the utm_ tags are not for people to read).
func linkTooltip(_ url: URL) -> String {
    guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
    c.query = nil; c.fragment = nil
    return (c.host ?? "") + c.path
}

/// A link the app shows, with the placement that identifies it in docs/marketing.md.
struct BrandLink {
    let id: String
    let url: URL
    /// True when the tags are exactly the convention above.
    var followsConvention: Bool {
        let q = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        return q["utm_source"] == UTM.source && UTM.mediums.contains(q["utm_medium"] ?? "")
            && UTM.campaigns.contains(q["utm_campaign"] ?? "") && UTM.contents.contains(q["utm_content"] ?? "")
    }
}

enum BrandLinks {
    static func settings(_ base: String, content: String) -> URL { utmURL(base, medium: "app", campaign: "settings", content: content) }
    static var settingsWebsite: URL { settings(Brand.website, content: "website") }
    static var settingsX: URL { settings(Brand.x, content: "x") }
    static var settingsGitHub: URL { settings(Brand.repo, content: "github") }
    static var settingsWhatsNew: URL { settings(Brand.repo + "/releases", content: "whats_new") }
    static func menu(_ base: String, content: String) -> URL { utmURL(base, medium: "app", campaign: "menu", content: content) }
    static var menuWebsite: URL { menu(Brand.website, content: "website") }
    static var menuX: URL { menu(Brand.x, content: "x") }
    static var menuGitHub: URL { menu(Brand.repo, content: "github") }
    static func reminder(_ base: String, content: String) -> URL { utmURL(base, medium: "app", campaign: "reminder", content: content) }
    static var reminderWebsite: URL { reminder(Brand.website, content: "website") }
    static var reminderX: URL { reminder(Brand.x, content: "x") }
    static var reminderGitHub: URL { reminder(Brand.repo, content: "github") }
    static var firstRunWebsite: URL { utmURL(Brand.website, medium: "app", campaign: "first_run", content: "website") }

    /// Every brand link of the app, in a stable order (printed by `--brand-links`, compared with a golden file in the tests).
    static var all: [BrandLink] { [
        BrandLink(id: "settings.website", url: settingsWebsite),
        BrandLink(id: "settings.x", url: settingsX),
        BrandLink(id: "settings.github", url: settingsGitHub),
        BrandLink(id: "settings.whats-new", url: settingsWhatsNew),
        BrandLink(id: "first_run.website", url: firstRunWebsite),
        BrandLink(id: "menu.website", url: menuWebsite),
        BrandLink(id: "menu.x", url: menuX),
        BrandLink(id: "menu.github", url: menuGitHub),
        BrandLink(id: "reminder.website", url: reminderWebsite),
        BrandLink(id: "reminder.x", url: reminderX),
        BrandLink(id: "reminder.github", url: reminderGitHub),
    ] }
}

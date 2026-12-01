import Foundation

// MARK: - Clock

let nowOverride: Date? = {
    guard let s = ProcessInfo.processInfo.environment["NEXTCAL_NOW"] else { return nil }
    return ISO8601DateFormatter().date(from: s)
}()
func now() -> Date { nowOverride ?? Date() }

// MARK: - Model

struct Event {
    var uid: String
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var joinURL: URL?
    var location: String
    var source: String
    var pageURL: URL? = nil      // this event's page inside Google Calendar (opened in the Calendar app)
    var links: [EventLink] = []  // documents and links attached to the event
}


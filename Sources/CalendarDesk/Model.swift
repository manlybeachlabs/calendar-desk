import Foundation

// MARK: - Clock

let nowOverride: Date? = {
    guard let s = ProcessInfo.processInfo.environment["NEXTCAL_NOW"] else { return nil }
    return ISO8601DateFormatter().date(from: s)
}()
/// Seconds the clock has been moved forward by `--live-sim` (tests only).
var simClockOffset: TimeInterval = 0
func now() -> Date { (nowOverride ?? Date()).addingTimeInterval(simClockOffset) }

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
    var origin = EventOrigin()   // calendar, account, the person's answer, Google's event type
    var calendarID: String { origin.calendarID }
    var calendarName: String { origin.calendarName }
    var account: String { origin.account }
    var response: Response { origin.response }
    var eventType: String { origin.eventType }
}


// MARK: - Calendars, accounts and reminders (spec: docs/spec-reminders-accounts.md)

/// The person's own answer to an invite (their attendee entry). `.none`: no attendee list (their own event).
enum Response: String { case none, accepted, tentative, needsAction, declined }

extension Event {
    /// Keys a reminder: a moved meeting has a new key; the account is only a label (REQ-ACC-09, REQ-REM-06).
    var meetingKey: String { "\(uid)|\(Int(start.timeIntervalSince1970))" }
    /// Only meetings remind: timed, not declined, not focus time, out of office or working location (spec "Words used here").
    var remindable: Bool {
        !allDay && response != .declined && !["focusTime", "outOfOffice", "workingLocation"].contains(eventType)
    }
}

/// Fields added for calendars and accounts. Kept in a side struct with defaults so every existing `Event(...)` call still compiles.
struct EventOrigin {
    var calendarID: String = ""       // Google calendar id, or the fake calendar name of NEXTCAL_ICS_FILES
    var calendarName: String = ""
    var calendarColor: String? = nil  // "#rrggbb"
    var account: String = ""          // the account's address; "" when unknown (single ICS feed)
    var response: Response = .none
    var organizerIsSelf: Bool = false
    var eventType: String = "default" // Google's eventType: default, focusTime, outOfOffice, workingLocation
}

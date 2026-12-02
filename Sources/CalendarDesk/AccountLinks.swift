import Foundation

// Contract between the reminders and the accounts work (spec docs/spec-reminders-accounts.md).
// The accounts work fills these in; the reminders work only calls them.

/// The Join address of a meeting; for Google Meet with `authuser=<address>` of the meeting's account (REQ-ACC-08).
func accountJoinURL(_ e: Event) -> URL? { e.joinURL }
/// The event page in the Calendar window, with the meeting's account (REQ-ACC-08).
func accountPageURL(_ e: Event) -> URL? { e.pageURL }
/// Keeps only meetings of ticked calendars and merges the same meeting seen on two accounts (REQ-ACC-05, REQ-ACC-09).
func applyCalendarChoices(_ events: [Event]) -> [Event] { events }

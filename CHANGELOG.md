# Changelog

## 0.1.0

First release.

- Menu bar item with the next meeting and a countdown (`▸` while a meeting is running, "No more meetings" when the day is done).
- Today and tomorrow in the menu, upcoming events only. Click an event to open it in the Calendar app (week view, event selected).
- Separate **Join** button for Google Meet, Zoom, Teams, Webex and Whereby links; the call opens in the Calendar app.
- Documents and links of each event (Drive attachments, links in the description) listed under the event.
- Calendar data from the Calendar app's own Google sign-in (no Google Cloud project, no OAuth). Secret iCal address as a fallback.
- `scripts/setup-calendar-app.sh`: calendar.google.com as its own Mac app with tabs, via Firefox PWA.
- `scripts/date-icon.sh`: the app icon shows today's weekday and date.

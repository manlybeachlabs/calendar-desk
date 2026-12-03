# Raw notes: reminders and multi-account pains (Calendar Desk)

<!-- claims:off --> <!-- raw research notes: quotes and links about other apps, not claims about Calendar Desk -->

Date: 2026-12-02. Method: WebSearch plus page reads. Quotes are as returned by the fetch tool (short, under 25 words). Labels: [Source] = evidence with link and quote; [Hypothesis] = my inference.

Access limits (honest notes):
- Reddit is blocked for the search tool (domain not accessible). No Reddit threads were read. Reddit pain is NOT represented here.
- discussions.apple.com threads redirected to support.apple.com; thread bodies were not read. Only search-result summaries exist for them, so they are listed under "Not verified" and not counted.
- discussions-jp-prz.apple.com/thread/256030429 returned HTTP 502.
- Google support community thread 133933539: body not rendered, only the title.
- Many "reviews" are vendor pages (maker text). These are labelled "vendor" so they are not mistaken for independent user voices.

## 1. Why people miss meetings with Google Calendar on a Mac

1. [Source] Google's own troubleshooting page says notifications need the Calendar tab open. Quote: "To display notifications, open Google Calendar." https://support.google.com/calendar/answer/12200012?hl=en
2. [Source] Same page: browser permission is a required step. Quote: "Confirm that calendar.google.com has permissions for notifications." https://support.google.com/calendar/answer/12200012?hl=en
3. [Source] Same page: Mac display mirroring or sharing blocks notifications. Quote: "By default, Mac OS doesn’t allow notifications when mirroring the screen or sharing the display." https://support.google.com/calendar/answer/12200012?hl=en
4. [Source] Same page: stacked notifications hide each other on Mac. Quote: "If notifications are stacked, only the top one displays." https://support.google.com/calendar/answer/12200012?hl=en
5. [Source] A university IT article says OS or Chrome updates can silently remove Chrome's notification permission (paraphrase of the search summary; page itself not opened). https://teamdynamix.umich.edu/TDClient/30/Portal/KB/Article/7209/Notifications-Not-Working-in-Chrome-Other-Programs-on-MacOS
6. [Source] TidBITS on Apple Calendar banners. Quote: "Banner notifications show only briefly before disappearing." (fetch tool's rendering of the article) https://tidbits.com/2024/06/26/in-your-face-provides-persistent-notifications-for-events-and-tasks/
7. [Source] Apple on Focus. Quote: "To display notifications from Calendar when a Focus is on, you must allow the notifications to appear." https://support.apple.com/guide/calendar/icl624fd1912/mac
8. [Source] Apple: Calendar only breaks through a Focus if time-sensitive is allowed (search-result summary of Apple's Mac help; not opened). https://support.apple.com/guide/mac-help/mchl613dc43f/
9. [Source] In Your Face founder story: a person who tunes alerts out. Quote: "No matter how many notifications popped up, he'd keep coding right through them." https://setapp.com/tech-talks/in-your-face-founder-story
10. [Source] Chime (Product Hunt, maker, vendor). Quote: "polite notifications just don't work for my brain." https://www.producthunt.com/posts/chime-10
11. [Source] Chime commenter. Quote: "those tiny banners never work when you’re deep in focus." https://www.producthunt.com/posts/chime-10
12. [Source] Calerto maker (vendor): "ordinary calendar notifications are surprisingly easy to miss". https://www.producthunt.com/posts/calerto-for-mac
13. [Source] Meety maker (vendor): "I kept missing meetings during deep work." https://www.producthunt.com/p/meety-2/meety-2-0
14. [Source] MeetingWarning (vendor): targets people who "miss calls because a notification slid by while they were focused". https://alternativeto.net/software/meetingwarning/about/
15. [Source] iMore on forgetting (journalist, not a user quote). Quote: "distracted by something else and turn up late". https://www.imore.com/apps/you-need-this-mac-app-if-youre-always-forgetting-about-meetings
16. [Source] Second screen / full-screen: HN commenter on a menu bar calendar. Quote: "I spend my time in fullscreen apps. The menubar is never visible." https://news.ycombinator.com/item?id=26425318
17. [Source] Multi-monitor: In Your Face developer says the alert shows on "the screen with the currently active window" (search summary of the App Store reply). https://apps.apple.com/us/app/meeting-reminder-in-your-face/id1476964367
18. [Source] MeetingBar #1041: full-screen alert broken when monitors change. Quote: "Fullscreen notification should adapt its layout when switching monitors." https://github.com/leits/MeetingBar/issues/1041
19. [Source] MeetingBar #97 (2020): MeetingBar notifications were banners that vanish. Quote: "I had to manually change from banner to alert". https://github.com/leits/MeetingBar/issues/97
20. [Source] MeetingBar #744: events vanish from the menu bar with Google API. Quote: "Upcoming events have shown and disappeared before the meeting occurred." https://github.com/leits/MeetingBar/issues/744
21. [Source] Same issue: a user needed to sign in again each morning (fetch summary, not verbatim): Google Calendar "doesn't bring any events". https://github.com/leits/MeetingBar/issues/744
22. [Source] Apple Calendar defaults can mean no alert at all. Quote: "By default, events you create don't have alerts associated with them." https://support.apple.com/guide/calendar/icl624fd1912/mac
23. [Source] Google Calendar default lead time too short for one writer. Quote: "Unless you change it, Google Calendar sends you a reminder for an event 30 minutes before it starts." https://www.androidauthority.com/fixed-four-biggest-google-calendar-annoyances-how-3708184/
24. [Source] Sleep/wake: no source found. MeetingBar #836 "Events disappearing and need to refresh the calendar or close and open the app" is the nearest (title only, closed). https://github.com/leits/MeetingBar/issues/836
25. [Hypothesis] Missing causes cluster in 3 layers: (a) Google web needs open tab plus permission, (b) macOS Focus and banners, (c) attention (deep work). Calendar Desk, as a real app in the menu bar, removes (a); it still needs to handle (b) and (c).
26. [Hypothesis] A custom full-screen reminder can be hit by screen-share and mirroring; Calerto's own commenter worries about this (see 33).

## 2. Existing tools

### Google Calendar web
27. [Source] Types are email, desktop notification, in-window alert. Quote: "If you have many notification times for the same event, the Snooze option shows only on the last one." https://support.google.com/calendar/answer/37242
28. [Source] Per-calendar defaults, separate all-day section. Quote: "Your calendar-level settings determine your notifications for new events." https://support.google.com/calendar/answer/37242
29. [Source] Alerts set in Apple Calendar do not sync to Google (2019 thread, user report in search summary). https://support.google.com/calendar/thread/13679079/alerts-notifications-not-syncing-between-google-calendar-and-mac-calendar?hl=en

### Notion Calendar
30. [Source] Quote: "Choose how early you want to be notified about a meeting" and a sound choice. https://www.notion.com/help/notion-calendar-settings
31. [Source] Menu bar. Quote: "see your upcoming events and take quick actions like joining a meeting". https://www.notion.com/help/notion-calendar-settings
32. [Source] Per-calendar link between menu bar and notice. Quote: "This will also turn off upcoming meeting notifications for this calendar." https://www.notion.com/help/notion-calendar-settings
33. [Source] A reviewer says Notion Calendar has "handy conference-call notifications" but development "seems to have stalled" (search summary of a personal blog). https://alxhslm.github.io/posts/calendar_apps
34. [Source] Full-screen option in Notion Calendar: none found in the help page. Absence only, not proof.

### MeetingBar
35. [Source] Multiple events at once. Quote: "I often have 2 simultaneous meetings in my calendar. I only get a notification banner for one of them." https://github.com/leits/MeetingBar/issues/662
36. [Source] Overlap in the full-screen alert. Quote: "When two meetings overlap, each one opens its own fullscreen alert." https://github.com/leits/MeetingBar/issues/1075
37. [Source] Wish for one list. Quote: "One alert that lists every overlapping meeting, each with its own Join button, plus one Dismiss." https://github.com/leits/MeetingBar/issues/1075
38. [Source] Back-to-back short events. Quote: "I do not receive a fullscreen notification for the first meeting" https://github.com/leits/MeetingBar/issues/769
39. [Source] Personal block notifies. #1055: v5 sends start notifications for events shown as inactive, e.g. a personal "Lunch" block. https://github.com/leits/MeetingBar/issues/1055
40. [Source] Full-screen added in 4.8.0 as separate setting. Quote: "Show a fullscreen notification" is now available for all as a separate feature in 4.8.0. https://github.com/leits/MeetingBar/issues/674
41. [Source] Users wanted keyboard control of the full-screen alert (fetch summary: keyboard focus on the buttons). https://github.com/leits/MeetingBar/issues/674
42. [Source] Open issue: "Bug: Clicking a meeting notification opens the main MeetingBar settings window as well as the meeting" (#1047, title). https://github.com/leits/MeetingBar/issues/1047
43. [Source] HN on MeetingBar: a commenter said it "sends notifications, is lightweight, and is scriptable" (search summary, not verbatim). https://news.ycombinator.com/item?id=23991111

### In Your Face
44. [Source] Style. Quote: "a themed full-screen alert that takes over the entire screen." Click OK to dismiss. https://tidbits.com/2024/06/26/in-your-face-provides-persistent-notifications-for-events-and-tasks/
45. [Source] Lead time and sequences. Quote: "Full-screen alerts at the right moment, 1 minute before by default". Also "Set up a sequence of multiple alerts per event". https://apps.apple.com/us/app/meeting-reminder-in-your-face/id1476964367
46. [Source] Users on the Mac app: sync lag. Quote: "won't actually get new events (is stuck with an old copy of the events". https://apps.apple.com/us/app/meeting-reminder-in-your-face/id1476964367
47. [Source] Screen sharing: developer says it is technically not possible to detect (search summary of App Store reply). https://apps.apple.com/us/app/meeting-reminder-in-your-face/id1476964367
48. [Source] Neurodivergent users. Quote: "I'm really happy that my app is appreciated by the neurodivergent community, especially by folks with ADHD." https://setapp.com/tech-talks/in-your-face-founder-story

### Fantastical, Dato, Apple Calendar
49. [Source] Fantastical duplicate alerts: turn off Apple's and keep Fantastical's (search summary of Flexibits help). https://flexibits.com/fantastical/help/notifications
50. [Source] Fantastical per-calendar mute. Quote: "Ignore alerts" box in Settings > Calendars & Lists. https://flexibits.com/fantastical/help/notifications
51. [Source] Dato full-screen. Quote: "When a meeting starts, Dato can show a fullscreen notification instead, for the calendars you choose." https://sindresorhus.com/dato
52. [Source] Dato does not use Google directly. Quote: "To use these calendars, add them to the built-in Calendar app, and then enable them in the Dato settings." https://sindresorhus.com/dato
53. [Source] Dato reviewer: "the settings menu runs deep!" https://apps.apple.com/us/app/dato/id1470584107
54. [Source] Dato menu bar icon can vanish when the bar is full (FAQ via App Store page). https://apps.apple.com/us/app/dato/id1470584107

## 3. Several accounts and calendars

55. [Source] Duplicate birthdays across accounts. Quote: "it shows multiple entries for the same birthday, leaving my calendar cluttered." https://www.androidauthority.com/fixed-four-biggest-google-calendar-annoyances-how-3708184/
56. [Source] BusyCal help: Google copies read-only birthdays to the primary calendar, which can repeat with several calendars (search summary). https://www.busymac.com/docs/busycal/70599-birthdays-and-anniversaries
57. [Source] Apple: hide Holidays and Birthdays via the calendar list (search summary of Apple page). https://support.apple.com/en-ge/102180
58. [Source] Shared-calendar alerts that "Ignore alerts" does not stop (users, search summary only; body not read). https://discussions.apple.com/thread/254620157
59. [Source] Dato deduplicates. Quote: "Deduplicates identical events from different calendars." https://apps.apple.com/us/app/dato/id1470584107
60. [Source] Notion Calendar menu bar can leave out a calendar and all-day events (fetch summary of the help page). https://www.notion.com/help/notion-calendar-settings
61. [Source] Notion Calendar can show or hide declined events. Quote: "Choose to display weekends, declined events, or week numbers in your calendar." https://www.notion.com/help/notion-calendar-settings
62. [Source] MeetingBar filters. Quote: "Filter all-day, declined, tentative, pending, or linkless events." https://raw.githubusercontent.com/leits/MeetingBar/master/README.md
63. [Source] MeetingBar #391: user did not want to decline recurring company events one by one. Quote: "We have the "pending events" option" (maintainer). https://github.com/leits/MeetingBar/issues/391
64. [Source] MeetingBar: all-day edge cases in the tracker (titles): #487 "24 hour event isn't treated as an all-day event"; #253 "Handle events that last more then 23 hours also all day events". https://github.com/leits/MeetingBar/issues/487
65. [Source] MeetingWarning reads Google directly: "sign in to Google Calendar directly (read-only, several accounts, Google Workspace too)". https://alternativeto.net/software/meetingwarning/about/
66. [Source] MeetingWarning skips noise. Quote: filters "focus time and out-of-office blocks". https://alternativeto.net/software/meetingwarning/about/
67. [Source] In Your Face lets you connect Google accounts. Quote: "Connect your Google and Microsoft (365, Hotmail, Live, MSN) accounts directly in In Your Face." https://apps.apple.com/us/app/meeting-reminder-in-your-face/id1476964367
68. [Source] In Your Face reviewer wants focus blocks quiet. Quote: "make sure my "focus time" calendar blocks don't trigger alerts" https://apps.apple.com/us/app/meeting-reminder-in-your-face/id1476964367
69. [Source] Meety: per-calendar levels. Quote: "Reminder rules per calendar: Off / Soft / Balanced / Hard" https://www.producthunt.com/p/meety-2/meety-2-0
70. [Source] Google-side: second address may be a different account with its own calendar; check "Other notifications" per calendar (search summary of a support thread). https://support.google.com/calendar/thread/133933539/getting-multiple-emails-to-work-with-the-google-calendar?hl=en
71. [Source] Apple Calendar multiple pop-ups for one shared event (search-result summary; body not read). https://discussions.apple.com/thread/253161386
72. [Source] MeetingBar #744: workaround of switching from Google API to the macOS Calendar source (fetch summary). https://github.com/leits/MeetingBar/issues/744
73. [Source] HN, positive for built-in app. Quote: "I'm using multiple Google Calendar accounts just fine with the built-in Calendar app." https://news.ycombinator.com/item?id=26425318
74. [Hypothesis] The "same event on two calendars" case (work invite on a personal calendar, or one person invited with two addresses) is mostly covered by Dato's dedupe. I found no first-hand report of two reminders for one meeting from two Google accounts; this needs a user interview.
75. [Hypothesis] "Declined still notifies" is only evidenced in other clients (eM Client forum, search summary: https://forum.emclient.com/t/calendar-issues-with-google/41050) and MeetingBar #1055 (inactive, not declined). Treat as an edge case to test, not a proven pain.

## 4. Notification UX details

76. [Source] Lead times offered. Quote: "Set alerts 1, 5, 10, 15, 30, 60 minutes — or a custom time — before a meeting" (Calerto maker). https://www.producthunt.com/posts/calerto-for-mac
77. [Source] 1 minute default (In Your Face), and a user snoozes it. Quote: "I frequently hit 'snooze' on the one minute warning for meetings". https://apps.apple.com/us/app/meeting-reminder-in-your-face/id1476964367
78. [Source] Snooze choices. Quote: snooze "for prespecified amounts of time or until the event starts" (TidBITS, via fetch). https://tidbits.com/2024/06/26/in-your-face-provides-persistent-notifications-for-events-and-tasks/
79. [Source] Join button on full-screen. Quote: "full-screen, impossible-to-miss alert with a big Join button + snooze." (Meety maker) https://www.producthunt.com/p/meety-2/meety-2-0
80. [Source] Fantastical: only the upcoming call gets Join. Quote: "The Join Call button will only appear for your next, upcoming call." (search summary) https://flexibits.com/fantastical/help/notifications
81. [Source] Sound helps. Quote: custom sounds help "cutting down the chance your brain just tunes the alarm out." https://setapp.com/tech-talks/in-your-face-founder-story
82. [Source] Dato reviewer likes the pop-up. Quote: "popup that reminds me to log on to video calls!" https://apps.apple.com/us/app/dato/id1470584107
83. [Source] Screen-share worry. Quote: "The full screen alert is the part I would worry about while screen sharing" https://www.producthunt.com/posts/calerto-for-mac
84. [Source] MeetingBar #674: users upset when the full-screen change altered auto-join. Quote: "could this feature be made configurable?" https://github.com/leits/MeetingBar/issues/674
85. [Source] Menu bar width and icon issues for Dato (search summary of reviews). https://apps.apple.com/us/app/dato/id1470584107
86. [Source] HN: simple desktop notice is enough for some. Quote: "Set your calendar to notify you 15 min before the meeting starts." https://news.ycombinator.com/item?id=26425318
87. [Source] Notion Calendar menu bar has its own lead time. Quote: "Choose how much in advance you want the menu bar to tell you about an upcoming event." https://www.notion.com/help/notion-calendar-settings
88. [Hypothesis] Full-screen is loved by "can't miss" users (ADHD, deep work) but is a hazard in screen share; a per-event "skip when sharing" is not technically possible per In Your Face's developer, so an off-by-default full-screen mode with a quick "not now" is safer.
89. [Hypothesis] Overlapping meetings need one combined notice (MeetingBar #662, #1075).

## Competitor feature table

Cell format: value (source). "unknown" means I did not find it.

| Product | Pre-meeting notice style | Lead time options | Full-screen option | Menu bar signal | Join button | Multi-account | Per-calendar notify choice |
|---|---|---|---|---|---|---|---|
| Google Calendar web | Browser desktop notification, or in-page alert, or email; needs tab open (https://support.google.com/calendar/answer/12200012?hl=en) | Several per event or calendar, user chosen (https://support.google.com/calendar/answer/37242) | no (unknown, none found) | no (unknown) | unknown | yes, per Google account switching (https://support.google.com/calendar/answer/13322290) | yes, per calendar defaults (https://support.google.com/calendar/answer/37242) |
| Notion Calendar | Desktop notification with chosen sound (https://www.notion.com/help/notion-calendar-settings) | yes, user chosen; options list not seen (same page) | unknown, none found in help | yes, upcoming events, own lead time (same page) | yes, in menu bar (same page) | yes, "Add calendar account" (same page) | yes, menu bar toggle also turns off notices (same page) |
| MeetingBar | macOS notification; optional full-screen (https://raw.githubusercontent.com/leits/MeetingBar/master/README.md) | unknown (not in README) | yes, since 4.8.0 (https://github.com/leits/MeetingBar/issues/674) | yes, next meeting (README) | yes, "Join the current or next online meeting with one click" (README) | yes, via macOS Calendar or direct Google (README) | unknown; has event filters (README) |
| In Your Face | Full-screen takeover; click OK (https://tidbits.com/2024/06/26/in-your-face-provides-persistent-notifications-for-events-and-tasks/) | 1 min default, multiple alerts per event (https://apps.apple.com/us/app/meeting-reminder-in-your-face/id1476964367) | yes, it is the product (TidBITS) | unknown | yes, "Join calls with one tap" (App Store) | yes, Google and Microsoft direct, plus Apple Calendar (App Store) | yes, "Choose which calendars trigger alerts" (App Store) |
| Fantastical | System notification, snooze menu, optional time-to-leave (https://flexibits.com/fantastical/help/notifications) | unknown (not in notifications page) | unknown, none found | yes, next event and Join icon (search summary of Flexibits help) | yes, upcoming call only (Flexibits, search summary) | yes (https://apps.apple.com/cl/app/id975937182, not opened; treat as unknown) | yes, "Ignore alerts" per calendar (Flexibits) |
| Dato | Notification with join button; optional fullscreen (https://apps.apple.com/us/app/dato/id1470584107) | unknown | yes, for chosen calendars (https://sindresorhus.com/dato) | yes, date, time, next event (sindresorhus.com/dato) | yes, notification, shortcut, event details (App Store) | yes, via macOS Calendar accounts (sindresorhus.com/dato) | yes, enable calendars in Dato (sindresorhus.com/dato) |
| Apple Calendar | System banner or alert; alerts per event, none by default (https://support.apple.com/guide/calendar/icl624fd1912/mac) | user chosen per event or default alerts (Apple page) | no (unknown, none found) | no (unknown) | unknown | yes, accounts via System Settings (Dato page implies) | yes, "Ignore alerts" per calendar (search summary of Apple page: https://support.apple.com/guide/calendar/icl624fd1912/mac) |

## Public screenshots

Notion Calendar meeting notice: I did NOT find a verified public screenshot of the notice. Closest: Notion's help center https://www.notion.com/help/notion-calendar-settings (page images not inspected) and the Arc integration page https://arc.net/integrations/notion-calendar (describes a Join button in a hover preview; not the app's notice). To be captured by hand.

In Your Face full-screen reminder:
- https://setapp.com/cdn-cgi/image/quality=75,format=auto/https://cdn.setapp.com/blog/images/IYF-mac-01.webp (source page: https://setapp.com/tech-talks/in-your-face-founder-story; content not viewed by me)
- https://setapp.com/cdn-cgi/image/quality=75,format=auto/https://cdn.setapp.com/blog/images/IYF-mac-03.webp (same source page; content not viewed)
- https://cdn.mos.cms.futurecdn.net/CqrEZWuPRHw3iUCH9E9dJ4.jpg (source page: https://www.imore.com/apps/you-need-this-mac-app-if-youre-always-forgetting-about-meetings; the fetch tool said it is the app on a MacBook, not necessarily the alert)
- App Store screenshots: https://apps.apple.com/us/app/meeting-reminder-in-your-face/id1476964367

## Not verified (search summaries only, do not rely)
- Apple Discussions: https://discussions-cn-prz.apple.com/thread/256030429 and https://origin-discussions2-us-dr-prz.apple.com/thread/256022558 (Sequoia calendar alerts stopped; titles only).
- Techlicious Nov 2026 claim that notifications work with Chrome closed: https://www.techlicious.com/how-to/fix-google-calendar-desktop-notifications/ (contradicts Google's page; not opened).

<!-- claims:on -->
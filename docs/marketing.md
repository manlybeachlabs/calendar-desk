# Marketing

Positioning, the voice, and the rules for links. Words for readers are in [messaging.md](messaging.md); the drafts of posts (not posted) are in [launch-drafts.md](launch-drafts.md).

## Positioning on one page

**Calendar Desk is Google Calendar on your desk: a free Mac app for people who live in Google Calendar.** It has two halves. Your calendar gets its own window, with today's date on its Dock icon. Your next meeting sits in the menu bar with a countdown and a one-click Join, and the documents of the event are one click away.

**Who it is for**

- People who live in Google Calendar on a Mac and like the idea of a calm menu bar that shows what is next, as some calendar apps do.
- Remote workers with back-to-back calls, who want to join without hunting for the tab.
- People who do not want another account, another calendar to keep in sync, or a subscription.

**The job to be done:** know what is next, and join in one click.

**Why choose it**

1. Your calendar has its own window and a Dock icon with today's date. The next meeting is always in the menu bar, with the minutes left (`▸` while it runs).
2. A Join button on every row that has a call link (Google Meet, Zoom, Teams, Webex, Whereby, GoTo).
3. The documents and links of the meeting are one click away, under the meeting.
4. Meetings open in the Calendar Desk window, not a browser tab (needs the free tools for live updates; without them it opens your default browser).
5. Free and open source (MIT). No account of ours, no subscription, no server, no analytics in the app.
6. When your day is done the text goes away and a small beach umbrella (a moon at night) takes its place.

**Honest limits (say them every time)**

- Mac only, macOS 13 or later.
- Live mode needs free tools that a welcome window installs on your click (Homebrew, Apple's developer tools, Firefox PWA, the Firefox engine, whichever are missing). Without them, Calendar Desk cannot show your calendar.
- Live mode is **unofficial**: it uses Google's web endpoint with your own sign-in, may conflict with Google's API terms, may stop working at any time, and is used at your own risk.
- It shows today and tomorrow, and it does not create or edit events.
- Early release: expect rough edges. Not notarized by Apple yet unless a release says so.

**Alternatives, named fairly.** We have not compared them in detail recently; check their own pages for what they do today. Their names belong to their owners.

| Alternative | A good choice when | What Calendar Desk does differently |
|---|---|---|
| Notion Calendar | You want a full calendar app, with its own windows, to plan and edit your days. | It is not a calendar app. It adds a menu bar to the Google Calendar you already use, and it has no account of ours. |
| Fantastical | You want a full-featured calendar app for many calendars and for adding events. | It does one small thing (what is next, Join, documents) and is free and open source. It does not add or edit events. |
| Menu bar apps that read the macOS Calendar (such as Itsycal) | You already add your Google account to macOS Calendar and want a light menu bar over it. | It reads Google Calendar through its own Calendar Desk window, so you do not add your Google account to macOS. In exchange it needs the extra tools above and uses an unofficial endpoint. |

We do not say any of these is worse. If their trade-offs suit you better, use them.

## Voice

Relaxed, beach-side, warm. Short sentences. A little humour, never salesy. Say what it does, then what it costs you (the limits). Manly Beach Labs is "the maker", not a corporation: "made by Manly Beach Labs". No hype words, no number we have not measured, no "best", no attack on other apps. Never use "Google" as part of the product name or as a claim of approval: write "for Google Calendar users" and keep the "not affiliated with Google" line.

**Taglines** (8 options, at most 8 words each; every one passed the claims check in [messaging.md](messaging.md))

1. Google Calendar on your desk. (primary)
2. Your next meeting, in your menu bar. Join in one click. (fallback)
3. Next meeting up top. Join in one click.
4. Know what's next without hunting for the tab.
5. Join the call in one click.
6. A calmer menu bar for busy calendars.
7. Your day, one glance away.
8. Free Mac app and menu bar for Google Calendar users.

*Primary:* option 1 says the whole product in five plain words, and it is on the social image and at the top of the README. *Fallback:* option 2 leads with the action (Join) when the first one feels too general, for example in a reply or a small ad space.

**Search phrases** people use, worked into the README, the repository description and the posts without stuffing: google calendar menu bar mac; next meeting menu bar; join meeting from menu bar; google calendar menu bar app; mac menu bar calendar; see next meeting on mac menu bar; google meet join from menu bar mac; menu bar countdown next meeting; free calendar menu bar app mac; open source menu bar calendar macos; google calendar app for mac; menu bar meeting countdown mac; google calendar menu bar join button; zoom link from calendar menu bar; calendar menu bar app no subscription.

**Page title** (README, link previews): `Calendar Desk: Google Calendar on your desk (a Mac app for Google Calendar users)`
**Meta description** (any page that has one, at most 155 characters): `Free, open source Mac app: Google Calendar in its own window, your next meeting in the menu bar, one-click Join. Early release. Not affiliated with Google.`

## Links and the UTM convention

Every link from Calendar Desk to Manly Beach Labs and to its X account carries a small tag, so Manly Beach Labs can see that Calendar Desk helped. The tag only travels when a person clicks a link. The app sends nothing by itself (see [privacy.md](privacy.md)).

## The convention

One function builds every link in the app: `utmURL(_ base: String, medium: String, campaign: String, content: String) -> URL` in `Sources/CalendarDesk/Links+Brand.swift`. This page is the single written source for its values. `scripts/check-repo.sh` checks that every tagged link in the repo follows it.

| Parameter | Allowed values | Meaning |
|---|---|---|
| `utm_source` | `calendar-desk` | always this |
| `utm_medium` | `app`, `github`, `release`, `social`, `community`, `newsletter` | where the link lives: inside the app, on GitHub (README, docs), in release notes, in a post on X or LinkedIn (`social`), in a post on a forum such as Hacker News, Reddit or Product Hunt (`community`), in an email (`newsletter`) |
| `utm_campaign` | `settings`, `first_run`, `menu`, `readme`, `release_notes`, `reminder`, `launch` | which place: the Settings & More page, the welcome window, the menu bar menu, the foot of the full-screen reminder, README and docs, release notes, the launch posts (drafts in [launch-drafts.md](launch-drafts.md)) |
| `utm_content` | `website`, `x`, `github`, `whats_new`, `apps`, `download` | which link: Manly Beach Labs site, X account, the Calendar Desk GitHub repo, the "What's new" link (the repo's releases page), "more free apps" (the Manly Beach Labs site), a download link |

Rules:

- All four parameters, in this order, lower case, no others.
- Links the app opens to Manly Beach Labs, to X and to the Calendar Desk GitHub repository carry a tag. Links in this repo's markdown files to manlybeachlabs.com and x.com/manlybeachlabs carry a tag too. Links to other sites are plain, and so are links to GitHub inside GitHub pages (README, docs).
- `download` is for a link that sends someone to the download (the releases page). The launch posts use it.
- `social`, `community`, `newsletter` and `launch` are for links written in posts, never built by the app. The in-app function `utmURL` keeps its shorter list.
- Change values here first, then in the code, then in the tests (`CalendarDesk --brand-links` prints every link; the golden file shows the diff).

Example:

```
https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=app&utm_campaign=settings&utm_content=website
```

## Every tagged link

"In the app" links are built at run time by `utmURL`. The list below is what `CalendarDesk --brand-links` prints, and the golden test keeps it in sync.

| Placement | medium | campaign | content | Link |
|---|---|---|---|---|
| Settings & More, Website button | `app` | `settings` | `website` | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=app&utm_campaign=settings&utm_content=website` |
| Settings & More, Follow on X button | `app` | `settings` | `x` | `https://x.com/manlybeachlabs?utm_source=calendar-desk&utm_medium=app&utm_campaign=settings&utm_content=x` |
| Settings & More, GitHub button | `app` | `settings` | `github` | `https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=app&utm_campaign=settings&utm_content=github` |
| Settings & More, What's new link | `app` | `settings` | `whats_new` | `https://github.com/manlybeachlabs/calendar-desk/releases?utm_source=calendar-desk&utm_medium=app&utm_campaign=settings&utm_content=whats_new` |
| Welcome window, "Made by Manly Beach Labs" line | `app` | `first_run` | `website` | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=app&utm_campaign=first_run&utm_content=website` |
| Menu bar menu, Visit Manly Beach Labs | `app` | `menu` | `website` | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=app&utm_campaign=menu&utm_content=website` |
| Menu bar menu, Follow Manly Beach Labs on X | `app` | `menu` | `x` | `https://x.com/manlybeachlabs?utm_source=calendar-desk&utm_medium=app&utm_campaign=menu&utm_content=x` |
| Menu bar menu, View Calendar Desk on GitHub | `app` | `menu` | `github` | `https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=app&utm_campaign=menu&utm_content=github` |
| Full-screen reminder, Powered by line, Website | `app` | `reminder` | `website` | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=app&utm_campaign=reminder&utm_content=website` |
| Full-screen reminder, Powered by line, X | `app` | `reminder` | `x` | `https://x.com/manlybeachlabs?utm_source=calendar-desk&utm_medium=app&utm_campaign=reminder&utm_content=x` |
| Full-screen reminder, Powered by line, GitHub | `app` | `reminder` | `github` | `https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=app&utm_campaign=reminder&utm_content=github` |
| README, "Made by" (site) | `github` | `readme` | `website` | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website` |
| README, "Made by" (X) | `github` | `readme` | `x` | `https://x.com/manlybeachlabs?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=x` |
| README, "More free tools" (site) | `github` | `readme` | `apps` | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=apps` |
| Repository website field, Code of Conduct contact | `github` | `readme` | `website` | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website` |
| Release notes, site | `release` | `release_notes` | `website` | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=release&utm_campaign=release_notes&utm_content=website` |
| Release notes, X | `release` | `release_notes` | `x` | `https://x.com/manlybeachlabs?utm_source=calendar-desk&utm_medium=release&utm_campaign=release_notes&utm_content=x` |

## Reading the results

The launch posts tell channels apart by `utm_medium` (`social` for X and LinkedIn, `community` for Hacker News, Reddit and Product Hunt, `newsletter` for email) and by the post's own link, so keep one link per post.

On manlybeachlabs.com, filter visits by `utm_source=calendar-desk`. `utm_medium` says whether the click came from the app, GitHub or a release page; `utm_campaign` says from which window or page; `utm_content` says which link.

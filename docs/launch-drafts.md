# Launch drafts

**All of these are drafts, not posted.** Nothing in this repo posts anything; the maker decides what goes out and when. Before a post goes out, check it against "What NOT to claim" in [messaging.md](messaging.md). Links follow the tag convention in [marketing.md](marketing.md) (`utm_campaign=launch`; `utm_medium` says the channel type). The repository does not exist publicly until Manly Beach Labs publishes it, so the links work only after that.

Short names used below:

- `REPO_X` = `https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=social&utm_campaign=launch&utm_content=github`
- `RELEASES_X` = `https://github.com/manlybeachlabs/calendar-desk/releases?utm_source=calendar-desk&utm_medium=social&utm_campaign=launch&utm_content=download`

(The full address is written out in each draft so a check can read it.) Images: `docs/images/hero.png`, `menu-docs.png`, `idle-beach.png`, `idle-moon.png`.

## X posts (draft, not posted)

X counts any link as 23 characters. The counts below are the text without the link; each post is under 270 characters with the link included.

**Variant A** (text 247 characters or less)

> Google Calendar on your desk. Calendar Desk is a free, open source Mac app for Google Calendar users: a countdown, a one-click Join, the docs of the meeting one click away. Early release; live mode is unofficial, read the note first.
>
> https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=social&utm_campaign=launch&utm_content=github

**Variant B** (with a screenshot: attach `docs/images/hero.png`)

> Back-to-back calls? Calendar Desk keeps your next meeting and the minutes left in the Mac menu bar. Click Join, you're in. Free, open source, no subscription. Early release; live mode is unofficial (the README says how).
>
> [attach hero.png]
> https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=social&utm_campaign=launch&utm_content=github

**Variant C**

> When your last meeting ends, the text leaves the menu bar and a little beach umbrella shows up (a moon at night). Calendar Desk: free and open source, for Google Calendar users on a Mac. Early release; live mode is unofficial.
>
> https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=social&utm_campaign=launch&utm_content=github

## Launch thread, 5 posts (draft, not posted)

**1.** Google Calendar on your desk. We made Calendar Desk for ourselves, then put it on GitHub: a free Mac app for Google Calendar users. Early release. A thread on what it does and what it does not. [attach hero.png]

**2.** What it does: shows your next meeting and the minutes left, gives every call a Join button, and lists the documents and links of the meeting under it. One click each. [attach menu-docs.png]

**3.** The honest part. Live mode is unofficial: it asks the web endpoint that calendar.google.com uses, with your own sign-in. It may conflict with Google's API terms, may stop any day, and is at your own risk. The private iCal address is the alternative.

**4.** Nothing left today? The text goes away and a beach umbrella takes its place (a moon at night). It is free, MIT, with no subscription, no server of ours and no analytics. Mac only, macOS 13+. [attach idle-beach.png]

**5.** It is made by Manly Beach Labs and it is an early release, so rough edges are likely. Bug reports, ideas and pull requests are welcome. Not affiliated with Google. Code and download: https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=social&utm_campaign=launch&utm_content=github

## Hacker News (draft, not posted)

**Title** (under 80 characters):

> Show HN: Calendar Desk, Google Calendar on your desk for the Mac (Swift, MIT)

**URL:** `https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=community&utm_campaign=launch&utm_content=github`

**First comment** (by the maker):

> Hi HN, I'm the maker. Calendar Desk is a small Mac app for people who live in Google Calendar: Google Calendar on your desk. It gives the calendar its own window, with today's date on the Dock icon, and shows your next meeting in the menu bar with a countdown, a Join button and the docs and links of the meeting. Free, MIT, no account of ours, no analytics, no server.
>
> The honest part first: live mode is unofficial. It does not use Google's Calendar API the way Google documents it. It copies the cookie store of a Firefox PWA that runs calendar.google.com on your Mac, signs read-only requests the way the calendar web page does, and calls the same web endpoint with that page's public key. That may conflict with Google's API terms, it can break whenever Google changes something, and you use it at your own risk. It polls at most every 5 minutes and pauses for an hour after three refusals in a row. The alternative Google provides is your calendar's private iCal address, which the app also supports (slower, nothing to install). There is a switch to turn live mode off.
>
> Why do it this way? No Google Cloud project or OAuth setup for you to create, and expanded repeating events come for free. If this early release works out, I would like to look at an extension mode that reads the calendar page you already have open, so no private requests are needed. That is a plan, not started, with no date.
>
> How it is built: Swift and AppKit, no dependencies. A built-in iCal and repeat-rule parser for the fallback. Golden-file tests with a fake clock and time zone, so no network and no Google account are needed to run them. The live calls and the windows are checked by hand. Install is a DMG, ad-hoc signed and not notarized yet, so macOS asks you to confirm the first open. Live mode needs Homebrew, Firefox PWA and the Firefox engine; a welcome window installs what is missing in a Terminal window you can watch, after you click.
>
> What I would like feedback on: is the unofficial route acceptable to you, and what would you do instead? Does it work with your Workspace account? What breaks on your Mac? Code and notes on how it works: the repo, docs/how-it-works.md.

## Product Hunt (draft, not posted)

**Tagline** (60 characters or less): Google Calendar on your desk

**Description** (260 characters or less):

> A free, open source Mac app for Google Calendar users. Your next meeting and the minutes left sit in the menu bar. Join a call in one click and open its documents. Early release; live mode is unofficial.

**Maker comment:**

> Hi, I'm the maker. I wanted to see what is next, and to join, without hunting for the right browser tab. So Calendar Desk keeps the next meeting in the menu bar, gives every call a Join button and lists the documents under the meeting. When the day is done, a little beach umbrella replaces the text (a moon at night).
>
> It is free and open source (MIT), with no subscription and no analytics. It is an early release, Mac only. One thing to know: live mode is unofficial. It uses Google's web endpoint with your own sign-in, may stop working at any time and is used at your own risk; the private calendar address is the alternative. I would love to hear what breaks and what you miss.
>
> https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=community&utm_campaign=launch&utm_content=github

## Reddit, a Mac subreddit such as r/macapps (draft, not posted)

Check the subreddit's rules on self-promotion first, and post only if they allow it (some want a flair or a weekly thread). Say that you are the maker, that it is free and open source, and answer comments.

**Title:** I made a free, open source Mac app that puts Google Calendar on your desk (early release)

**Body:**

> Disclosure: I'm the maker. It is free and open source (MIT), no subscription, no ads.
>
> Calendar Desk shows your next Google Calendar meeting and the minutes left in the menu bar, gives calls a Join button (Meet, Zoom, Teams, Webex and more) and lists the docs and links of the meeting under it. When nothing is left today, a small beach umbrella replaces the text.
>
> Things you should know before you try it:
> - It is an early release. Mac only, macOS 13 or later.
> - Live mode is unofficial. It uses Google's web endpoint with your own sign-in, may break at any time and may conflict with Google's API terms. The alternative is your calendar's private iCal address, which needs no sign-in and nothing to install.
> - Live mode needs a few free tools (Homebrew, Firefox PWA, the Firefox engine). A welcome window shows what is missing and installs it in Terminal after you click.
> - It is not notarized yet, so macOS asks you to confirm the first open.
>
> Code and download: https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=community&utm_campaign=launch&utm_content=github
>
> I would like to hear what breaks, and what you would want next.

## LinkedIn (draft, not posted)

> If your day is back-to-back calls, here is a small thing we made at Manly Beach Labs: Calendar Desk, a free Mac app for Google Calendar users: its own window, and your next meeting in the menu bar. It shows your next meeting and the minutes left, gives every call a Join button and puts the meeting's documents one click away. Open source (MIT), no subscription.
>
> It is an early release, and live mode is unofficial: it uses Google's web endpoint with your own sign-in and may stop working. A private calendar address is the alternative. Feedback is very welcome.
>
> https://github.com/manlybeachlabs/calendar-desk?utm_source=calendar-desk&utm_medium=social&utm_campaign=launch&utm_content=github

## Newsletter blurb (draft, not sent)

> **Calendar Desk: Google Calendar on your desk.** A free, open source Mac app from Manly Beach Labs for Google Calendar users. It shows what is next and the minutes left, gives calls a Join button and lists the documents of the meeting. Early release; live mode is unofficial and may stop working, and a private calendar address is the alternative. [Get it on GitHub](https://github.com/manlybeachlabs/calendar-desk/releases?utm_source=calendar-desk&utm_medium=newsletter&utm_campaign=launch&utm_content=download).

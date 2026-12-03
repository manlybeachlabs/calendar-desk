# What's next for Calendar Desk

Calendar Desk is an early release. Version 0.2.0 brought the first two directions of this list: reminders before a meeting and several calendars and accounts. Here is where we would like to take it next. These are plans, never promises: there are no dates, the order can change, and an idea can be dropped if it does not work out. What the app does today is in the [README](../README.md) and the [CHANGELOG](../CHANGELOG.md).

## Profiles and AI agents

- **Profiles, like Slack workspaces.** One profile per Google account. With one profile, a small button to add another stays out of the way. With two or more, a narrow bar on the left lists them, each with a keyboard shortcut to switch. Each profile takes its picture and name from the Google account it is signed in to.
- **Your calendar, with an AI agent.** An optional AI agent section in the app. When you switch it on, Calendar Desk installs agent-browser, a browser tool for AI agents such as Claude, with a short guide so the agent can work with your Calendar Desk profiles.
- **A `cdesk` command line tool.** A small command to pick a profile and work with your calendar from the Terminal or from an agent, with clear help so an agent understands it the first time. The plan is to test that guidance with real agents first.

## Also on the list

- An idea: an extension mode that reads the calendar page you already have open, so no private API requests are needed (not started, no date).
- A Homebrew cask, so one `brew install` line installs it.
- Releases notarized by Apple, so the first open needs no extra clicks (in progress, no date; releases so far are not notarized).
- A choice of engine for the Calendar Desk window, other than Firefox PWA.

## Ask for something

Something you need that is not here, or a vote for one of the above?

1. Look through the [open issues](https://github.com/manlybeachlabs/calendar-desk/issues) first. If your idea is there, add a 👍 or a comment with how you would use it.
2. If not, open a [feature request](https://github.com/manlybeachlabs/calendar-desk/issues/new/choose). Tell us what you want to get done, not only the button you imagine: that helps us find the simplest way.

Calendar Desk stays small and private: it runs on your Mac and sends nothing to us. Ideas that keep it that way are the most likely to land. If you want to build one of these yourself, say so in the issue first, and read [CONTRIBUTING.md](../CONTRIBUTING.md).

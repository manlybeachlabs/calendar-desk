# Security

## Report a vulnerability

Please do not open a public issue for a security problem.

Use GitHub's private reporting: open the **Security** tab of this repository and choose **Report a vulnerability**. If you cannot, use the contact on the [Manly Beach Labs support page](https://manlybeachlabs.com/support?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website) and say it is a security report. Send only what is needed to understand the problem. Never send your real cookies, keys or private calendar address.

We will reply as soon as we can, tell you what we plan to do, and credit you in the release notes if you want.

## What matters here

Calendar Desk reads a Google sign-in and a calendar. The things we care most about:

- the Calendar app's cookies being read, copied, logged or sent anywhere other than Google,
- a private calendar address being shown, logged or stored where other users can read it,
- the app opening or running something it was not asked to,
- anything in a release download that does not match its published SHA-256 checksum.

## What is out of scope

- Google changing or blocking its web endpoint (Calendar Desk uses an unofficial endpoint and says so).
- Problems in Firefox PWA (inside the app), Firefox, Homebrew or macOS themselves. Please report those to their own projects.
- Anyone who already has access to your Mac account.

## Supported versions

Only the latest release gets fixes.

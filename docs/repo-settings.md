# GitHub repository settings

To apply on the repository (owner). Description, homepage and topics are applied by `scripts/apply-repo-settings.sh`, which prints the current values and an undo command first (`--dry-run` changes nothing). Nothing else here is applied by code. The commands use the [GitHub CLI](https://cli.github.com/).

## Basics

| Setting | Value |
|---|---|
| Owner and name | `manlybeachlabs/calendar-desk` |
| Visibility | Public |
| Description | The full Google Calendar as a native, local app for Mac, Windows and Linux: its own window and icon, all your Google accounts, your next meeting in the menu bar or tray with one-click Join and reminders. No account, no server of ours. Free and open source. Early release. |
| Website | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website` |
| Default branch | `main` |
| License | MIT (detected from `LICENSE`) |

## Topics

Seventeen topics, for the searches people really make (a menu bar or tray app for Google Calendar and meetings, on Mac, Windows and Linux) and for developers (Swift, .NET):
`google-calendar`, `menu-bar`, `menubar-app`, `macos`, `windows`, `linux`, `cross-platform`, `swift`, `dotnet`, `calendar`, `meetings`, `next-meeting`, `google-meet`, `zoom`, `productivity`, `open-source`, `firefox-pwa`.

```bash
scripts/apply-repo-settings.sh --dry-run   # show the current values, the undo command and what would change
scripts/apply-repo-settings.sh             # apply description, homepage and topics
```

The values live in the script; change them there and here together. For 0.3.0 the description and topics name Windows and Linux too (written 4 Dec 2026, applied by the owner with the release). The description changed on 3 Dec 2026 (README 0.2.0: the full Google Calendar as a Mac app first) and is applied by the owner; the one applied before it was "Google Calendar on your desk: your next meeting in the Mac menu bar with one-click Join, and Google Calendar in its own window. Free and open source. Early release." Before this change the repository had the description "Calendar Desk: Google Calendar as a Mac app", no homepage and no topics.

## Social preview

Upload `docs/images/social-preview.png` (1280 x 640) under **Settings > General > Social preview**. GitHub has no command for it, so it is a manual step.

**Text on the image** (used by `apps/macos/scripts/make-screenshots.sh social`, which draws it next to `hero.png`):

- Headline: Google Calendar on your desk.
- Sub-line: Free for Mac. Open source.
- Signature: Calendar Desk · Manly Beach Labs

If the text changes here, change it in `make_social` and `compose.js` of that script too.

![Social preview image](images/social-preview.png)

## Features

| Feature | Setting | Why |
|---|---|---|
| Issues | On | Bug reports and feature requests use the templates in `.github/ISSUE_TEMPLATE/` |
| Discussions | **Off** at launch | One place to look is easier for a small project. Turn it on if questions pile up in issues |
| Wiki | Off | Docs live in `docs/` and go through pull requests |
| Projects | Off | Not needed yet |
| Private vulnerability reporting | **On** (Settings > Code security) | [SECURITY.md](../SECURITY.md) points people to it |
| Dependabot | Off | The package has no dependencies; the workflow actions can be updated by hand |

## Branch protection (optional, recommended)

On `main`: require a pull request and the `CI` workflow to pass. Allow the owner to bypass for release commits.

## Issue and pull request templates

Already in the repo: `.github/ISSUE_TEMPLATE/bug_report.md`, `.github/ISSUE_TEMPLATE/feature_request.md`, `.github/ISSUE_TEMPLATE/config.yml` (links to troubleshooting, the roadmap and private security reports) and `.github/PULL_REQUEST_TEMPLATE.md`. Check on the repository that **New issue** shows both templates and the three links.

## Releases

See [releasing.md](releasing.md). Early releases are published as pre-releases, so the README's Download link points to the releases page (GitHub's `releases/latest` ignores pre-releases).

While the repository is private, shields.io cannot read its releases, so the README shows a static version badge (`https://img.shields.io/badge/version-<VERSION>-6450D5`, change it with `VERSION`). After the repository is public, the dynamic release badge can come back: `https://img.shields.io/github/v/release/manlybeachlabs/calendar-desk?include_prereleases&label=latest&color=6450D5`.

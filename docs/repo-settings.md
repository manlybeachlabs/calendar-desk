# GitHub repository settings

To apply when the repository is created (owner). Nothing here is applied by code in this repo. The commands use the [GitHub CLI](https://cli.github.com/).

## Basics

| Setting | Value |
|---|---|
| Owner and name | `manlybeachlabs/calendar-desk` |
| Visibility | Public |
| Description | Google Calendar on your desk: a free Mac app with its own window and a menu bar item with one-click Join. Open source (MIT). Early release. |
| Website | `https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website` |
| Default branch | `main` |
| License | MIT (detected from `LICENSE`) |

## Topics

Ten topics: `google-calendar`, `menu-bar`, `macos`, `swift`, `calendar`, `meeting`, `productivity`, `google-meet`, `zoom`, `next-meeting`.

```bash
gh repo edit manlybeachlabs/calendar-desk \
  --description "Google Calendar on your desk: a free Mac app with its own window and a menu bar item with one-click Join. Open source (MIT). Early release." \
  --homepage "https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website" \
  --add-topic google-calendar,menu-bar,macos,swift,calendar,meeting,productivity,google-meet,zoom,next-meeting
```

## Social preview

Upload `docs/images/social-preview.png` (1280 x 640) under **Settings > General > Social preview**. GitHub has no command for it, so it is a manual step.

**Text on the image** (used by `scripts/make-screenshots.sh social`, which draws it next to `hero.png`):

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

Already in the repo: `.github/ISSUE_TEMPLATE/bug_report.md`, `.github/ISSUE_TEMPLATE/feature_request.md` and `.github/PULL_REQUEST_TEMPLATE.md`. Check on the new repository that **New issue** shows both templates.

## Releases

See [releasing.md](releasing.md). Early releases are published as pre-releases, so the README's Download link points to the releases page (GitHub's `releases/latest` ignores pre-releases).

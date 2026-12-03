# Call links that get a Join button

Source of truth in code: `callProviders` in `apps/macos/Sources/CalendarDesk/Links.swift`. Tests: `shared/tests/fixtures/call-providers.ics`
(one made-up meeting per provider, plus documents and other pages on the same hosts), checks `join-providers`,
`join-provider-clicks`, `documents-never-join` in `apps/macos/Tests/run.sh`.

The button says the provider's name: "Join Zoom", "Join Slack Huddle", "Join FaceTime". A link that matches no provider gets no
Join button and stays in the event's document links.

| Provider | Address shape matched | Example | How the shape was checked (3 Dec 2026) |
|---|---|---|---|
| Google Meet | `meet.google.com/…` | `meet.google.com/abc-defg-hij` | already supported |
| Zoom | `*.zoom.us`, `*.zoomgov.com` with `/j/`, `/w/`, `/my/`, `/s/`, `/wc/`, `/meeting/register/`, `/webinar/register/`; `events.zoom.us` | `us02web.zoom.us/j/812…?pwd=…` | already supported; recordings (`/rec/`), Zoom Docs and Clips are document links, the local dial-in page (`/u/…`) is neither |
| Microsoft Teams | `teams.microsoft.com`, `teams.live.com`, `teams.cloud.microsoft`, `*.teams.microsoft.us` (GCC High, DoD: `gov.`, `dod.`) with `/l/…` (meetup-join and other meeting deep links), `/meet/`, `/meeting/`, the address-bar shape `/_#/l/meetup-join/…`, the launcher `/dl/launcher/…`, and `/v2/` only with `meetingjoin` | `gov.teams.microsoft.us/l/meetup-join/…` | same path as commercial Teams; Teams file, channel, message, chat, team, app and task links (`/l/file/…`) are not calls |
| Webex, Whereby | a Webex site (`acme.webex.com/…`; not the bare host or Webex's own `www.`, `help.`, `blog.`, `developer.`, `community.`, `status.` sites), `whereby.com` | | already supported |
| GoTo Meeting | `meet.goto.com/<id or name>`, `gotomeet.me/<name>`, `global.gotomeeting.com/join/<id>` (or `www.`), `app.goto.com/meeting/<id>` (or `/join/`) | `meet.goto.com/123456789` | GoTo's help (support.goto.com, "join a meeting in GoTo") says the invite carries a join link and a 9-digit meeting ID; the help page with the URL shape answered 404 to the fetcher. `app.goto.com` is GoTo's whole web app, so only `/meeting/` and `/join/` count |
| Slack huddle | `app.slack.com/huddle/<team>/<channel>` | `app.slack.com/huddle/T0123ABCD/C0456EFGH` | Slack help "Use huddles in Slack": every huddle has a link (Copy huddle link) meant for calendar invites; the page does not print the address. `app.slack.com/client/…` is the Slack app, never a call |
| Jitsi Meet | `meet.jit.si/<room>` | `meet.jit.si/AcmeRetro` | the bare host (landing page) is not a call |
| Amazon Chime | `chime.aws/<digits>` | `chime.aws/1234567890` | AWS docs "Finding meeting IDs": invites show `https://chime.aws/` + number with the meeting ID under it. Note: AWS ended Chime support on 20 Feb 2026; old invites still carry these links |
| RingCentral | `meetings.ringcentral.com/<path>`, `v.ringcentral.com/<path>` (`/j/<id>`, `/join/<id>`) | `v.ringcentral.com/join/123456789` | RingCentral support "Joining a meeting via web browser": click the meeting link in the invite; the shape itself was not printed |
| BlueJeans | `bluejeans.com/<digits>[/<passcode>]` | `bluejeans.com/123456789/4321` | the rest of bluejeans.com is the company site (`/pricing` never a call) |
| Discord | `discord.gg/<code>`, `discord.com/invite/<code>` | `discord.gg/AbCd1234` | Discord's help page answered 403; `discord.com/channels/…` is the app, never a call |
| Skype | `join.skype.com/<code>` | `join.skype.com/AbCdEfGhIjKl` | Meet Now links; Skype itself was retired in 2025, kept for old invites |
| FaceTime | `facetime.apple.com/join…` (the call data is in the `#` part) | `facetime.apple.com/join#v=1&p=…&k=…` | Apple's FaceTime guide "Start or join a call from a FaceTime link" (shape not printed) |

Never a call: Google Docs, Sheets, Slides, Drive, Figma, Notion, Linear, GitHub, Slack channels, Zoom recordings, GoTo's dashboard,
BlueJeans and Discord's own pages. Shapes marked as not printed on the help page come from real invites as we know them; when a
provider changes its shape, the test fixture and `callProviders` change together.

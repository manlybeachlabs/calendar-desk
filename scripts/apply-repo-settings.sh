#!/bin/bash
# Apply the GitHub description, homepage and topics written in docs/repo-settings.md.
#   scripts/apply-repo-settings.sh             print the current values (for undo), then apply the new ones
#   scripts/apply-repo-settings.sh --dry-run   print the current values and the command, change nothing
# Needs the GitHub CLI (gh), signed in with admin rights on the repository. Bash 3.2 compatible.
# The social preview picture cannot be set from the command line: upload docs/images/social-preview.png by hand
# (Settings > General > Social preview).
set -euo pipefail

REPO="manlybeachlabs/calendar-desk"
DESCRIPTION="The full Google Calendar as a native, local app for Mac, Windows and Linux: its own window and icon, all your Google accounts, your next meeting in the menu bar or tray with one-click Join and reminders. No account, no server of ours. Free and open source. Early release."
HOMEPAGE="https://manlybeachlabs.com/?utm_source=calendar-desk&utm_medium=github&utm_campaign=readme&utm_content=website"
TOPICS="google-calendar,menu-bar,menubar-app,macos,windows,linux,cross-platform,swift,dotnet,calendar,meetings,next-meeting,google-meet,zoom,productivity,open-source,firefox-pwa"

dry=0
[ "${1:-}" = "--dry-run" ] && dry=1

command -v gh >/dev/null || { echo "gh (the GitHub CLI) is not installed" >&2; exit 1; }

echo "== Current values of $REPO (keep these to undo)"
old_desc=$(gh repo view "$REPO" --json description -q .description)
old_home=$(gh repo view "$REPO" --json homepageUrl -q .homepageUrl)
old_topics=$(gh repo view "$REPO" --json repositoryTopics -q '[.repositoryTopics[]?.name] | join(",")')
printf 'description: %s\nhomepage:    %s\ntopics:      %s\n' "$old_desc" "$old_home" "${old_topics:-(none)}"

undo="gh repo edit $REPO --description \"$old_desc\" --homepage \"$old_home\""
[ -n "$TOPICS" ] && undo="$undo --remove-topic $TOPICS"
[ -n "$old_topics" ] && undo="$undo --add-topic $old_topics"
echo
echo "== To undo, run:"
echo "$undo"
echo

cmd=(gh repo edit "$REPO" --description "$DESCRIPTION" --homepage "$HOMEPAGE" --add-topic "$TOPICS")
if [ "$dry" = 1 ]; then
  echo "== Dry run, nothing changed. Would run:"
  printf '%q ' "${cmd[@]}"; echo
  exit 0
fi

# Topics that are set now but not in the new list are removed, so the repository ends up with exactly the list above.
if [ -n "$old_topics" ]; then
  extra=""
  IFS=',' read -r -a olds <<< "$old_topics"
  for t in "${olds[@]}"; do
    case ",$TOPICS," in *",$t,"*) ;; *) extra="${extra:+$extra,}$t" ;; esac
  done
  [ -n "$extra" ] && cmd+=(--remove-topic "$extra")
fi

"${cmd[@]}"
echo "== New values"
gh repo view "$REPO" --json description,homepageUrl,repositoryTopics -q '"description: \(.description)\nhomepage:    \(.homepageUrl)\ntopics:      \([.repositoryTopics[]?.name] | join(","))"'
echo
echo "Left to do by hand: upload docs/images/social-preview.png under Settings > General > Social preview."

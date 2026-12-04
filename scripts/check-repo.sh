#!/bin/bash
# Repo gate: is this tree fit to publish? Fast, no network, no build.
#   scripts/check-repo.sh                      run every check, exit 1 if one fails
#   CHECK_REPO_ALLOW_MISSING_IMAGES=1 ...      treat missing docs/images/*.png as a note (while screenshots are being made)
#   CHECK_REPO_ALLOW_STALE_IMAGES=1 ...        treat docs/images/*.png older than the last change to the windows or icons as a note
#   CHECK_REPO_EXTRA_PATTERNS='regex' ...      extra personal strings to forbid (kept out of the repo: set it in your shell)
#
# Checks: community files, personal data and secrets, internal vocabulary and agent files (in files and in git log),
# placeholders, shell syntax, markdown links and images, utm_ link convention (docs/marketing.md), marketing claims,
# image size, VERSION vs CHANGELOG, .gitignore.
# Bash 3.2 compatible (the macOS default).
set -u
unset -f grep egrep fgrep sed awk find xargs 2>/dev/null   # a shell function must not change what the checks see
cd "$(dirname "$0")/.."

FAILS=0
NOTES=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/check-repo.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

ok()   { printf 'ok    %s\n' "$1"; }
note() { printf 'note  %s\n' "$1"; NOTES=$((NOTES + 1)); }
fail() { printf 'FAIL  [%s] %s\n' "$1" "$2"; FAILS=$((FAILS + 1)); }

# Words that must not appear in a public repo are assembled from pieces, so this file does not contain them either.
W_MISSION="mis""sion"; W_BLITZ="bli""tz"; W_TAILSCALE="tail""scale"; W_CPOOL="c""pool"; W_LEANFLAG="Lean""Flag"
W_CLAUDEPOOL="claude""-pool"; W_CASTLE="cas""tle"; W_LOOP="build""-review""-loop"; W_AGENTS="\\.age""nts"
W_TODO="TO""DO"; W_FIXME="FIX""ME"; W_REPLACE="REPLACE""_ME"; W_LOREM="lorem"" ipsum"; W_ACCOUNT="<acc""ount>"

# ---------------------------------------------------------------- file list
# Tracked files plus new files that are not ignored, so the gate also works before the first commit.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  { git ls-files --cached; git ls-files --others --exclude-standard; } | sort -u > "$TMP/all.raw"
else
  find . -type f -not -path './.git/*' -not -path './.build/*' -not -path './dist/*' | sed 's|^\./||' | sort > "$TMP/all.raw"
fi
: > "$TMP/all.txt"
while IFS= read -r f; do [ -f "$f" ] && printf '%s\n' "$f" >> "$TMP/all.txt"; done < "$TMP/all.raw"
: > "$TMP/text.txt"
while IFS= read -r f; do grep -Iq . "$f" 2>/dev/null && printf '%s\n' "$f" >> "$TMP/text.txt"; done < "$TMP/all.txt"
grep -E '\.md$' "$TMP/text.txt" > "$TMP/md.txt" || true
# Text files that may talk about ignoring things (.gitignore) are left out of the vocabulary scan.
grep -vE '^\.gitignore$' "$TMP/text.txt" > "$TMP/text-vocab.txt" || true

# scan <name> <list-file> <grep -E pattern> [extra grep flags]: fail on every hit
scan() {
  local name=$1 list=$2 pat=$3; shift 3
  local hits; hits="$TMP/hits.$$"
  tr '\n' '\0' < "$list" | xargs -0 -r grep -HnIE "$@" -e "$pat" > "$hits" 2>/dev/null || true
  if [ -s "$hits" ]; then
    while IFS= read -r line; do fail "$name" "$(printf '%s' "$line" | cut -c1-160)"; done < "$hits"
    return 1
  fi
  return 0
}

echo "== files"
n=$(wc -l < "$TMP/all.txt" | tr -d ' ')
echo "   $n files in the tree"

# ---------------------------------------------------------------- community files
before=$FAILS
for f in LICENSE README.md CONTRIBUTING.md CODE_OF_CONDUCT.md SECURITY.md CHANGELOG.md VERSION .editorconfig .gitignore \
         .github/ISSUE_TEMPLATE/bug_report.md .github/ISSUE_TEMPLATE/feature_request.md .github/PULL_REQUEST_TEMPLATE.md .github/workflows/ci.yml \
         docs/install.md docs/troubleshooting.md docs/privacy.md docs/how-it-works.md docs/releasing.md docs/repo-settings.md docs/messaging.md docs/marketing.md; do
  [ -f "$f" ] || fail community "missing file: $f"
done
[ -f LICENSE ] && ! grep -q "MIT License" LICENSE && fail community "LICENSE is not the MIT license"
[ "$FAILS" = "$before" ] && ok "community files present"

# ---------------------------------------------------------------- agent files and internal vocabulary
before=$FAILS
{
  grep -E "(^|/)${W_AGENTS}(/|$)" "$TMP/all.txt"
  grep -E '(^|/)(\.claude|\.cursor|\.codex|\.windsurf)(/|$)|(^|/)(AGENTS|CLAUDE|GEMINI)\.md$|(^|/)\.cursorrules$' "$TMP/all.txt"
  grep -E "(^|/)(${W_MISSION}[^/]*\.ya?ml|contract\.md|lows\.md|brief-[^/]*|notes-[^/]*)$|(^|/)(evidence|loop|plans?|round-[0-9]+)(/|$)|(^|/)(PLAN|NOTES|${W_TODO}|HANDOFF)[^/]*\.md$|\.plan\.md$" "$TMP/all.txt"
} > "$TMP/agentfiles.txt" || true
if [ -s "$TMP/agentfiles.txt" ]; then
  sort -u "$TMP/agentfiles.txt" | while IFS= read -r f; do printf 'FAIL  [agent-file] %s\n' "$f"; done
  FAILS=$((FAILS + $(sort -u "$TMP/agentfiles.txt" | wc -l)))
fi
scan vocabulary "$TMP/text-vocab.txt" "($W_MISSION|$W_BLITZ|$W_TAILSCALE|$W_CPOOL|$W_LEANFLAG|$W_CLAUDEPOOL|$W_LOOP|$W_CASTLE)" -iw
scan vocabulary "$TMP/text-vocab.txt" "${W_AGENTS}(/|\\b)|(AGENTS|CLAUDE)\\.md"
# the working vocabulary of the build process: a letter-and-number worker label, or a numbered build round (the pattern is split so this line does not match)
scan vocabulary "$TMP/text-vocab.txt" '\b([Ww]ork''er|WORK''ER) ([A-Z][0-9]*|[a-z][0-9]+)\b'
# the folders and labels of the build process (split like the others): its loop folder, its notes folder, and finding ids with two numbers
scan vocabulary "$TMP/text-vocab.txt" '(^|[^A-Za-z0-9_])lo''op/|evid''ence folder|\b[RL][0-9]+-[0-9]+\b' -i
scan vocabulary "$TMP/text-vocab.txt" '\b(ro''und[- ][0-9]+)\b' -i
if git rev-parse --is-inside-work-tree >/dev/null 2>&1 && git rev-parse HEAD >/dev/null 2>&1; then
  git log --format='%an%n%ae%n%cn%n%ce%n%s%n%b' > "$TMP/gitlog.txt" 2>/dev/null || true
  # One exception, for exactly one commit: the merge dcc858d3af55e75627372eca4b2b1c4cc7635fa9 (3 Dec 2026, Sparkle updates)
  # has a forbidden word in its message and was already pushed to the public main branch, so it cannot be reworded without
  # rewriting public history. Only this internal-vocabulary scan skips it (the host and agent-folder scan below still reads
  # it), and every other commit is scanned as before (Tests/checks/vocab-exception.sh). Do not add other hashes here.
  VOCAB_PUBLIC_EXCEPTION=dcc858d3af55e75627372eca4b2b1c4cc7635fa9
  git log --format='%x1e%H%n%an%n%ae%n%cn%n%ce%n%s%n%b' 2>/dev/null \
    | awk -v RS=$'\x1e' -v skip="$VOCAB_PUBLIC_EXCEPTION" '{ split($0, l, "\n"); if (l[1] != skip) printf "%s", $0 }' \
    > "$TMP/gitlog-vocab.txt"
  if grep -Eiw -e "($W_MISSION|$W_BLITZ|$W_TAILSCALE|$W_CPOOL|$W_LEANFLAG|$W_CLAUDEPOOL|$W_LOOP|$W_CASTLE)" "$TMP/gitlog-vocab.txt" >/dev/null; then
    fail vocabulary "git log (messages, names or emails) contains internal vocabulary; reword the commits"
  fi
  if grep -Eq "(${W_AGENTS}|\\.local\\b|\\.ts\\.net|localhost)" "$TMP/gitlog.txt"; then
    fail vocabulary "git log mentions a private host name or an agent folder"
  fi
  while IFS= read -r e; do
    case "$e" in *noreply*) ;; *) note "git author email in history: $e (public once pushed; use a noreply address if unsure)" ;; esac
  done < <(git log --format='%ae' | sort -u)
fi
[ "$FAILS" = "$before" ] && ok "no agent files or internal vocabulary"

# ---------------------------------------------------------------- claims we cannot make
# Join never avoids the browser: Meet opens a tab in the Calendar app and Zoom, Teams and others open the default browser (messaging.md, "What NOT to claim").
before=$FAILS
scan claims "$TMP/md.txt" 'with''out (opening|using|a|the) (a )?(browser|tab)|ski''p the (browser|tab)' -i
[ "$FAILS" = "$before" ] && ok "no 'without a browser / tab' claim"

# ---------------------------------------------------------------- personal data and secrets
before=$FAILS
# the problem report's filter is tested on made-up home folders: only its test input and its core tests may hold them
# (also the scrub cases copied from the report service and the report form's scenario fixtures: made-up people and folders on purpose;
# the home-folder scan skips them all; the private-host and secret scans skip only the scrub cases, whose inputs hold made-up
# secrets, addresses and .local names on purpose (the fixtures and the email scan have no exception: they use example.com and the like)
REPORT_TEST_INPUTS='shared/tests/report-contract/scrub-cases/[^/]+/(input|expected)\.txt|shared/tests/fixtures/report-form-[a-z-]+\.json|shared/tests/fixtures/report-scrub-literals\.txt'
grep -vxE "shared/tests/fixtures/report-log\.txt|core/CalendarDesk\.Core\.Tests/ProblemReportTests\.cs|$REPORT_TEST_INPUTS" "$TMP/text.txt" > "$TMP/text-paths.txt" || true
scan personal-data "$TMP/text-paths.txt" '/Users/[A-Za-z0-9._-]+/|/home/[a-z][A-Za-z0-9._-]+/|C:\\Users\\'
# emails (examples and noreply addresses are fine)
tr '\n' '\0' < "$TMP/text.txt" | xargs -0 -r grep -HnIE -e '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' 2>/dev/null \
  | grep -vE '@(example\.(com|org|net)|group\.(v\.)?calendar\.google\.com|users\.noreply\.github\.com)|noreply@' > "$TMP/emails.txt" || true
if [ -s "$TMP/emails.txt" ]; then
  while IFS= read -r line; do fail personal-data "email address: $(printf '%s' "$line" | cut -c1-140)"; done < "$TMP/emails.txt"
fi
grep -vE "^shared/tests/report-contract/scrub-cases/" "$TMP/text-vocab.txt" > "$TMP/text-vocab-nocases.txt" || true
grep -vE "^shared/tests/report-contract/scrub-cases/" "$TMP/text.txt" > "$TMP/text-nocases.txt" || true
scan private-host "$TMP/text-vocab-nocases.txt" '(^|[^0-9])(192\.168\.[0-9]+\.[0-9]+|10\.[0-9]+\.[0-9]+\.[0-9]+|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]+\.[0-9]+)([^0-9]|$)|[A-Za-z0-9-]+\.local\b|\.ts\.net\b'
scan secret "$TMP/text-nocases.txt" '-----BEGIN [A-Z ]*PRIVATE KEY-----|ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|AKIA[0-9A-Z]{16}|xox[abprs]-[A-Za-z0-9-]{10,}|sk-[A-Za-z0-9]{20,}|AIza[0-9A-Za-z_-]{35}|(SAPISID|SSID|HSID|APISID|__Secure-[A-Z0-9]+)=[A-Za-z0-9_/%.-]{12,}|calendar/ical/[^/ ]+/private-[0-9a-f]{12,}|private-[0-9a-f]{24,}'
if [ -n "${CHECK_REPO_EXTRA_PATTERNS:-}" ]; then
  scan personal-data "$TMP/text.txt" "$CHECK_REPO_EXTRA_PATTERNS" -i
fi
[ "$FAILS" = "$before" ] && ok "no personal data, private hosts or secrets"

# ---------------------------------------------------------------- placeholders
before=$FAILS
scan placeholder "$TMP/text.txt" "\\b($W_TODO|$W_FIXME)\\b|<your-[A-Za-z-]+>|$W_ACCOUNT|$W_REPLACE|$W_LOREM|\\bYOUR_[A-Z_]+\\b" -i
[ "$FAILS" = "$before" ] && ok "no placeholders"

# ---------------------------------------------------------------- shell syntax
before=$FAILS
: > "$TMP/sh.txt"
while IFS= read -r f; do
  case "$f" in *.sh) printf '%s\n' "$f" >> "$TMP/sh.txt" ;; *) head -n1 "$f" 2>/dev/null | grep -Eq '^#!.*(bash|/sh)' && printf '%s\n' "$f" >> "$TMP/sh.txt" ;; esac
done < "$TMP/text.txt"
while IFS= read -r f; do
  out=$(bash -n "$f" 2>&1) || fail shell-syntax "$f: $out"
done < "$TMP/sh.txt"
if command -v shellcheck >/dev/null 2>&1; then
  tr '\n' '\0' < "$TMP/sh.txt" | xargs -0 -r shellcheck -S error >/dev/null 2>&1 || note "shellcheck reports errors (run: shellcheck -S error on the scripts of scripts/, apps/ and core/)"
fi
[ "$FAILS" = "$before" ] && ok "shell syntax ($(wc -l < "$TMP/sh.txt" | tr -d ' ') scripts)"

# ---------------------------------------------------------------- markdown links, images and anchors
before=$FAILS
slugify() { # heading text -> GitHub anchor
  printf '%s\n' "$1" | sed -E 's/\[([^]]*)\]\([^)]*\)/\1/g; s/[`*]//g' | tr 'A-Z' 'a-z' | sed -E 's/[^a-z0-9 _-]//g; s/ /-/g'
}
anchors_of() { # file -> one slug per line (headings outside code fences)
  awk '/^```/ {f = !f; next} !f && /^#{1,6} / {sub(/^#{1,6} +/, ""); print}' "$1" | while IFS= read -r h; do slugify "$h"; done
}
missing_images=0
while IFS= read -r md; do
  dir=$(dirname "$md")
  # prose without code fences and inline code
  awk '/^```/ {f = !f; next} !f {print}' "$md" | sed -E 's/`[^`]*`//g' > "$TMP/prose.txt"
  awk '
    function emit(kind, text, target) { printf "%s\037%s\037%s\n", kind, text, target }
    {
      s = $0
      while (match(s, /!?\[[^]]*\]\([^)]*\)/)) {
        m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        kind = (substr(m, 1, 1) == "!") ? "I" : "L"
        sub(/^!?\[/, "", m); i = index(m, "](")
        text = substr(m, 1, i - 1); target = substr(m, i + 2); sub(/\)$/, "", target)
        emit(kind, text, target)
      }
      if (match($0, /^\[[^]]+\]:[ \t]+[^ \t]+/)) {
        m = substr($0, RSTART, RLENGTH); i = index(m, "]:"); t = substr(m, i + 2); gsub(/^[ \t]+/, "", t); emit("R", substr(m, 2, i - 2), t)
      }
      s = $0
      while (match(s, /(src|href)="[^"]+"/)) {
        m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        sub(/^(src|href)="/, "", m); sub(/"$/, "", m); emit("H", "", m)
      }
    }' "$TMP/prose.txt" > "$TMP/links.txt"
  while IFS="$(printf '\037')" read -r bang text target; do
    [ -z "$target" ] && continue
    target=${target%% \"*}                      # drop an optional link title
    target=$(printf '%s' "$target" | sed -E 's/^<//; s/>$//')
    case "$target" in http://*|https://*|mailto:*) continue ;; esac
    if [ "$bang" = "I" ] && [ -z "$(printf '%s' "$text" | tr -d ' ')" ]; then fail links "$md: image without alt text: $target"; fi
    path=${target%%#*}; frag=""; case "$target" in *'#'*) frag=${target#*#} ;; esac
    path=${path%%\?*}
    if [ -z "$path" ]; then file="$md"; else
      case "$path" in /*) file=".$path" ;; *) file="$dir/$path" ;; esac
    fi
    if [ ! -e "$file" ]; then
      case "$file" in
        */docs/images/*.png|./docs/images/*.png|docs/images/*.png)
          if [ "${CHECK_REPO_ALLOW_MISSING_IMAGES:-0}" = 1 ]; then missing_images=$((missing_images + 1)); else fail links "$md: missing image: $target"; fi ;;
        *) fail links "$md: broken link: $target" ;;
      esac
      continue
    fi
    if [ -n "$frag" ]; then
      case "$file" in *.md) anchors_of "$file" | grep -qxF -- "$frag" || fail links "$md: no heading for anchor: $target" ;; esac
    fi
  done < "$TMP/links.txt"
done < "$TMP/md.txt"
[ "$FAILS" = "$before" ] && ok "markdown links, images and anchors resolve"
[ "$missing_images" -gt 0 ] && note "$missing_images image reference(s) in docs/images/ not made yet (allowed by CHECK_REPO_ALLOW_MISSING_IMAGES=1)"

# ---------------------------------------------------------------- images
before=$FAILS
if [ -d docs/images ]; then
  for img in docs/images/*.png; do
    [ -f "$img" ] || continue
    sig=$(head -c 8 "$img" | od -An -tx1 | tr -d ' \n')
    [ "$sig" = "89504e470d0a1a0a" ] || fail images "$img is not a PNG file"
    size=$(wc -c < "$img" | tr -d ' ')
    [ "$size" -lt 614400 ] || fail images "$img is $size bytes (limit: 600 KB = 614400)"
    base=$(basename "$img")
    if ! tr '\n' '\0' < "$TMP/md.txt" | xargs -0 -r grep -lF -e "$base" >/dev/null 2>&1; then fail images "$img is not referenced by any markdown file"; fi
  done
fi
[ "$FAILS" = "$before" ] && ok "images (PNG, under 600 KB, referenced)"

# ---------------------------------------------------------------- screenshots list and retired wording
before=$FAILS
missing_req=0
for name in hero menu-docs idle-beach idle-moon settings first-run dmg social-preview; do
  if [ ! -f "docs/images/$name.png" ]; then
    if [ "${CHECK_REPO_ALLOW_MISSING_IMAGES:-0}" = 1 ]; then missing_req=$((missing_req + 1)); else fail images "docs/images/$name.png is missing"; fi
  fi
done
[ "$missing_req" -gt 0 ] && note "$missing_req required screenshot(s) not made yet (allowed by CHECK_REPO_ALLOW_MISSING_IMAGES=1)"
[ -e docs/images/about.png ] && fail images "docs/images/about.png is retired: the page is Settings & More, image settings.png"
scan retired "$TMP/md.txt" 'images/about\.png|About window|About Calendar Desk|menu (item|footer)[^.]*(Set up…|Uninstall Calendar Desk)|(Set up…|Uninstall Calendar Desk…)\*{0,2} in the (Calendar Desk )?menu|Made by Manly Beach Labs ↗'
scan retired "$TMP/md.txt" 'open at login\*{0,2} (is|gets|was) (switched|turned) on|(switch(es)?|turn(s)?) (on )?\*{0,2}open at login\*{0,2} (on )?(once|automatically|after|by itself)' -i
# macOS 15 and later has no right-click-then-Open route: a line that tells people to right-click and Open fails (unless it says "no longer")
tr '\n' '\0' < "$TMP/md.txt" | xargs -0 -r grep -HnIE -e '[Rr]ight[- ]?click' 2>/dev/null | grep -E '\bOpen\b' | grep -v 'no longer' > "$TMP/rclick.txt" || true
if [ -s "$TMP/rclick.txt" ]; then
  while IFS= read -r line; do fail retired "right-click then Open does not work on macOS 15 and later (use System Settings > Privacy & Security > Open Anyway): $(printf '%s' "$line" | cut -c1-120)"; done < "$TMP/rclick.txt"
fi
# first-run window: tiles instead of a collapsed list, no sizes in the window, no unverified popularity claims
scan retired "$TMP/md.txt" 'What gets installed|collapsed (section|list|control)|disclosure (triangle|control)'
mkdir -p "$TMP/prose"; : > "$TMP/prose.list"
while IFS= read -r md; do
  mkdir -p "$TMP/prose/$(dirname "$md")"
  awk '/^```/ {f = !f; next} !f {print}' "$md" > "$TMP/prose/$md"; printf '%s\n' "$TMP/prose/$md" >> "$TMP/prose.list"
done < "$TMP/md.txt"
scan retired "$TMP/prose.list" '\(about [0-9.]+ ?(GB|MB), a few minutes\)|window (shows|says|lists)[^.]*[0-9] ?(GB|MB)' -i
[ "$FAILS" = "$before" ] && ok "screenshot list uses settings.png; no retired About window, menu items or auto login wording"

# ---------------------------------------------------------------- doc strings (the docs quote only what the app shows)
before=$FAILS
scripts/doc-strings.sh > "$TMP/docstrings.txt" 2>&1 || true
while IFS= read -r line; do [ -n "$line" ] && fail docs "$line (docs may quote only menu items and lines from apps/macos/Sources/CalendarDesk/Strings.swift, MenuBar.swift or shared/tests/expected/hook-menus.txt; see scripts/doc-strings.sh)"; done < "$TMP/docstrings.txt"
[ "$FAILS" = "$before" ] && ok "docs quote only menu items and lines that exist in the app"

# ---------------------------------------------------------------- utm links (convention: docs/marketing.md)
before=$FAILS
UTM_RE='^https?://(manlybeachlabs\.com|x\.com/manlybeachlabs|github\.com/manlybeachlabs/calendar-desk)[^?#]*\?utm_source=calendar-desk&utm_medium=(app|github|release|social|community|newsletter)&utm_campaign=(settings|first_run|menu|readme|release_notes|reminder|launch)&utm_content=(website|x|github|whats_new|apps|download)(#[^ ]*)?$'
tr '\n' '\0' < "$TMP/text.txt" | xargs -0 -r grep -HoIE -e "https?://[^][:space:])\"'<>\`\\\\]*utm_[^][:space:])\"'<>\`\\\\]*" 2>/dev/null > "$TMP/utm.txt" || true
while IFS= read -r line; do
  url=${line#*:}; url=${url#*:}; url=$(printf '%s' "$line" | sed -E 's/^[^:]*:(https?:)/\1/')
  printf '%s' "$url" | grep -Eq "$UTM_RE" || fail utm "not following docs/marketing.md: ${line%%:*}: $url"
done < "$TMP/utm.txt"
# links to the brand in markdown must carry the tag
tr '\n' '\0' < "$TMP/md.txt" | xargs -0 -r grep -HnoIE -e "https?://(www\.)?(manlybeachlabs\.com|x\.com/manlybeachlabs)[^][:space:])\"'<>\`]*" 2>/dev/null > "$TMP/brand.txt" || true
while IFS= read -r line; do
  case "$line" in *utm_*) ;; *) fail utm "brand link without a utm_ tag: $line" ;; esac
done < "$TMP/brand.txt"
# a brand URL written out in the Swift sources must live in the one function file
grep -E '^apps/macos/Sources/.*\.swift$' "$TMP/text.txt" | grep -v 'Links+Brand\.swift$' > "$TMP/swift-other.txt" || true
scan utm "$TMP/swift-other.txt" 'https?://(www\.)?(manlybeachlabs\.com|x\.com/manlybeachlabs)'
[ "$FAILS" = "$before" ] && ok "utm links follow the convention ($(wc -l < "$TMP/utm.txt" | tr -d ' ') tagged links)"

# ---------------------------------------------------------------- marketing claims (markdown only)
# A line ending in <!-- claim-ok --> and text between <!-- claims:off --> and <!-- claims:on --> are skipped:
# that is where docs/messaging.md lists what not to claim.
before=$FAILS
: > "$TMP/claims.txt"
while IFS= read -r md; do
  awk -v F="$md" '/<!-- claims:off -->/ {off = 1; next} /<!-- claims:on -->/ {off = 0; next} !off && !/claim-ok/ {print F ":" NR ":" $0}' "$md" >> "$TMP/claims.txt"
done < "$TMP/md.txt"
grep -v "^CODE_OF_CONDUCT\.md:" "$TMP/claims.txt" > "$TMP/claims2.txt" || true; mv "$TMP/claims2.txt" "$TMP/claims.txt"
claim() { # name, pattern, [-i]
  local hits; hits=$(grep -E ${3:+"$3"} -e "$2" "$TMP/claims.txt" 2>/dev/null || true)
  [ -z "$hits" ] || { printf '%s\n' "$hits" | while IFS= read -r l; do printf 'FAIL  [claims:%s] %s\n' "$1" "$(printf '%s' "$l" | cut -c1-170)"; done; FAILS=$((FAILS + $(printf '%s\n' "$hits" | wc -l))); }
}
# Calendar Desk ships for macOS, Windows and Linux (0.3.0), as downloads only: never claim a phone or tablet version or an app store
claim platform  '\b(Android|iOS|iPadOS|ChromeOS)\b|App Store|Mac App Store|Microsoft Store|Snap Store|Flathub'
claim official  'officially|official (Google|Apple) |Google[- ]approved|Apple[- ]approved|Google partner|certified by' -i
claim numbers   '[0-9][0-9,.]*[kKmM]?\+? +(active +)?(users|downloads|installs|stars|customers)|(under|only|just) [0-9]+ ?(MB|KB|ms|seconds)|uses? [0-9]+ ?MB|[0-9]+ ?(x|times) faster' -i
claim approval 'compliant|complies|complying|safe with Google|safe for Google|approved by (Google|Apple)|Google[- ]safe' -i
claim popular    'most popular|popular (tools|apps)|millions of|used by millions|trusted by' -i
claim hype      'blazing|lightning[- ]fast|revolutionary|game[- ]chang|best[- ]in[- ]class|world[- ]class|cutting[- ]edge|military[- ]grade|seamless|magical|#1\b|number one' -i
claim privacy   '100% *(secure|private|safe)|completely (secure|private|safe)|unhackable|zero[- ]knowledge|bank[- ]grade' -i
# "notarized" only in a sentence that says whether, if, not or only
nota=$(grep -iE 'notariz' "$TMP/claims.txt" | grep -ivE '\b(not|whether|if|only|when|until|unless|says|say|check|verify|passes|owner|submit|staple|step|profile|NO_NOTARIZE|NOTARY)\b' || true)
if [ -n "$nota" ]; then printf '%s\n' "$nota" | while IFS= read -r l; do printf 'FAIL  [claims:notarized] %s\n' "$(printf '%s' "$l" | cut -c1-170)"; done; FAILS=$((FAILS + $(printf '%s\n' "$nota" | wc -l))); fi
[ "$FAILS" = "$before" ] && ok "no forbidden marketing claims"

# ---------------------------------------------------------------- the Download link names this version (owner, 3 Dec)
before=$FAILS
# One link per system: the Mac disk image, the Windows installer, the Linux .deb and .rpm. They name the version in VERSION.
dl_v="$(tr -d '[:space:]' < VERSION)"
if out=$(CHECK_DOWNLOAD_ALSO=auto scripts/check-download-link.sh VERSION README.md docs/install.md docs/install-macos.md docs/install-windows.md docs/install-linux.md 2>&1); then ok "the README's Download links download the $dl_v files for Mac, Windows and Linux directly"
else while IFS= read -r l; do fail download "$l"; done <<< "$out"; fi

# ---------------------------------------------------------------- disclosure and early release
before=$FAILS
need() { # file, regex, what
  [ -f "$1" ] && grep -Eiq -e "$2" "$1" || fail disclosure "$1 must contain: $3"
}
if [ -f README.md ]; then
  rf=$(grep -n '^## Read this first' README.md | head -1 | cut -d: -f1); dl=$(grep -n '^## Download' README.md | head -1 | cut -d: -f1)
  { [ -n "$rf" ] && [ -n "$dl" ] && [ "$rf" -lt "$dl" ]; } || fail disclosure 'README.md needs a "## Read this first" block before "## Download"'
fi
for f in README.md docs/privacy.md docs/install.md docs/how-it-works.md docs/messaging.md CHANGELOG.md; do
  need "$f" 'unofficial' 'the word "unofficial" (live mode disclosure)'
  need "$f" "API terms" 'a mention of Google'"'"'s API terms'
done
for f in README.md docs/messaging.md CHANGELOG.md docs/releasing.md; do need "$f" 'early release' '"early release"'; done
need docs/releasing.md '--prerelease' 'gh release create ... --prerelease'
need docs/messaging.md 'extension mode.*not started, no date' 'the planned extension mode line ("not started, no date")'
need README.md 'extension mode.*not started, no date' 'the planned extension mode line ("not started, no date")'
[ "$FAILS" = "$before" ] && ok "disclosure (unofficial, API terms) and early-release wording present"

# install.md shows the install script: compare it with the app's own output when a built binary exists (note only)
MAC_BIN=apps/macos/.build/release/CalendarDesk   # built by: cd apps/macos && swift build -c release
if [ -x "$MAC_BIN" ] && [ -f docs/install.md ]; then
  mkdir -p "$TMP/h"
  NEXTCAL_HOME="$TMP/h" NEXTCAL_FAKE_DEPS=missing:brew,clt,firefoxpwa,runtime "$MAC_BIN" --print-install-script 2>/dev/null \
    | sed -E -e "s#'[^']*/(CalendarDesk-install\\.[a-z]+|Calendar Desk Setup\\.command)'#'\$HOME/.config/manly-calendar/\\1'#g" -e "s#'[^']*/CalendarDesk' --install-engine#\"/Applications/Calendar Desk.app/Contents/MacOS/CalendarDesk\" --install-engine#" -e "s|'[^']*/Library/Application Support/firefoxpwa/runtime/Firefox.app'|\"\$HOME/Library/Application Support/firefoxpwa/runtime/Firefox.app\"|" > "$TMP/script.app" || true
  awk '/^## What the install script does/ {on = 1} on && /^```bash/ {f = 1; next} f && /^```/ {exit} f {print}' docs/install.md > "$TMP/script.doc"
  if [ -s "$TMP/script.app" ] && ! diff -q "$TMP/script.app" "$TMP/script.doc" >/dev/null 2>&1; then
    note "the install script shown in docs/install.md differs from 'CalendarDesk --print-install-script' (rebuild first if the binary is old)"
  fi
fi

# ---------------------------------------------------------------- version, changelog, gitignore
before=$FAILS
if [ -f VERSION ]; then
  v=$(tr -d '[:space:]' < VERSION)
  printf '%s' "$v" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || fail version "VERSION is not x.y.z: $v"
  grep -qE "^## \[?$v\]?( |$)" CHANGELOG.md 2>/dev/null || fail version "CHANGELOG.md has no section '## $v' for the VERSION file"
fi
for want in 'dist/' '.age''nts/'; do
  grep -qxF "$want" .gitignore 2>/dev/null || fail gitignore ".gitignore does not list $want"
done
[ "$FAILS" = "$before" ] && ok "VERSION matches CHANGELOG; .gitignore covers dist/ and the agent folder"

# ---------------------------------------------------------------- the old name (the app is called Calendar Desk)
# The early build had another name and another GitHub home. They may appear only where the early build is dealt with:
# the one-time migration and its test, one line in the troubleshooting guide, the stored-files table of privacy.md (the marker file name), one in the changelog, the hooks line in
# CONTRIBUTING.md. The NEXT""CAL_* environment hooks of the tests keep their prefix on purpose and are ignored here.
before=$FAILS
W_OLDNAME="next""cal|next ""cal|next-""cal"; W_OLDHOME="letscode""tothebeach"
GOLD_OLD="shared/tests/expected/home-untouched.txt shared/tests/expected/migration-from-next""cal.txt"
OLD_ALLOWED="apps/macos/Sources/CalendarDesk/LegacyMigration.swift apps/macos/Tests/run.sh docs/troubleshooting.md docs/privacy.md CHANGELOG.md CONTRIBUTING.md $GOLD_OLD"
while IFS= read -r f; do
  case " $OLD_ALLOWED " in *" $f "*) continue ;; esac
  hit=$(sed -E 's/NEXT''CAL_[A-Z_]*//g' "$f" | grep -inE "$W_OLDNAME|$W_OLDHOME" | head -1)
  [ -n "$hit" ] && fail oldname "$f: the old name or GitHub home is only allowed in the migration code, its test and the notes about the early build: ${hit%%:*}"
done < "$TMP/text.txt"
# the allowed files may only carry it in their own place
for f in docs/troubleshooting.md CHANGELOG.md CONTRIBUTING.md; do
  n=$(sed -E 's/NEXT''CAL_[A-Z_]*//g' "$f" | grep -ioE "$W_OLDNAME" | wc -l | tr -d ' ')
  [ "$n" -le 3 ] || fail oldname "$f mentions the old name $n times; one short line is enough"
done
[ "$FAILS" = "$before" ] && ok "the old name appears only in the migration code, its test and the early-build notes"

# ---------------------------------------------------------------- the name between the first name and Calendar Desk (never released)
# A working name used for a few days. It must not appear anywhere (the settings folder and the web address keep the lower-case,
# hyphenated form on purpose, which this does not match).
before=$FAILS
W_WORKNAME="Manly ""Calendar|Manly""Calendar"
while IFS= read -r f; do
  [ "$f" = "scripts/check-repo.sh" ] && continue
  hit=$(grep -nE "$W_WORKNAME" "$f" | head -1)
  [ -n "$hit" ] && fail workname "$f: the product is called Calendar Desk; found the working name: ${hit%%:*}"
done < "$TMP/text.txt"
[ "$FAILS" = "$before" ] && ok "the working name Manly Calendar is gone; the product is called Calendar Desk"

# ---------------------------------------------------------------- words the product no longer uses (user-facing docs)
# Calendar Desk has a Dock icon and a Calendar window; the pieces are not "the Calendar app". The words are built from pieces so this file does not match itself.
# (The longer specs and test-case pages are not covered yet; they still use the old wording.)
before=$FAILS
W_NODOCK="no Dock"" icon"; W_CALAPP="Calendar"" app"; W_QUOTE="/Applications/Calendar Desk"".app"
for f in README.md docs/install.md docs/troubleshooting.md; do
  [ -f "$f" ] || continue
  hit=$(grep -nE "$W_NODOCK" "$f" | head -1); [ -n "$hit" ] && fail wording "$f: Calendar Desk has a Dock icon; found: ${hit%%:*}"
  hit=$(grep -nE "$W_CALAPP" "$f" | head -1); [ -n "$hit" ] && fail wording "$f: say Calendar Desk window, not the other name; found: ${hit%%:*}"
  hit=$(grep -nE "(^|[^\"])${W_QUOTE}" "$f" | head -1); [ -n "$hit" ] && fail wording "$f: the path with a space must be in quotes; found: ${hit%%:*}"
done
[ "$FAILS" = "$before" ] && ok "no 'no Dock icon', no old Calendar window name, paths with spaces quoted"

# ---------------------------------------------------------------- old names (T12)
# "Settings & About" is now "Settings & More"; the working names "Manly Calendar" and "manly-calendar" are gone, except for the hidden
# settings folder ~/.config/manly-calendar and the log file manly-calendar.log inside it, and the history in CHANGELOG.md.
# Swift sources and tests keep a few internal identifiers with the hyphenated name (preference keys, error domain, scratch paths): they are not covered.
before=$FAILS
W_SABOUT="Settings & ""About"; W_HYPHEN="manly""-calendar"
while IFS= read -r f; do
  case "$f" in CHANGELOG.md|scripts/check-repo.sh) continue ;; esac
  hit=$(grep -nE "$W_SABOUT|Manly ""Calendar" "$f" | head -1)
  [ -n "$hit" ] && fail oldnames "$f: the page is Settings & More and the product is Calendar Desk; found line ${hit%%:*}"
  case "$f" in apps/macos/Sources/*|apps/macos/Tests/*|shared/tests/*) continue ;; esac
  hit=$(sed -e "s#\.config/$W_HYPHEN##g" -e "s#$W_HYPHEN\.log##g" "$f" | grep -nE "$W_HYPHEN" | head -1)
  [ -n "$hit" ] && fail oldnames "$f: use calendar-desk (only ~/.config/$W_HYPHEN and its log file keep the old name); found line ${hit%%:*}"
done < "$TMP/text.txt"
[ "$FAILS" = "$before" ] && ok "no Settings & About, no Manly Calendar, no old repo name (outside the hidden settings folder and CHANGELOG)"

# ---------------------------------------------------------------- pictures older than the windows they show (T12)
# A picture in docs/images/ must not be older (by git commit time) than the newest commit that touched a file that draws what it shows.
# CHECK_REPO_ALLOW_STALE_IMAGES=1 turns the failure into a note (while the pictures are being retaken).
before=$FAILS
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  MAC=apps/macos   # the Mac app lives here; the pictures show its windows
  # What each picture shows, so it goes stale only when one of those files changes (an unknown picture: every window file).
  sources_for() {
    case "$(basename "$1")" in
      first-run*) echo $MAC/Sources/CalendarDesk/FirstRunWindow.swift $MAC/Sources/CalendarDesk/Brand.swift $MAC/Sources/CalendarDesk/Strings.swift ;;
      settings*) echo $MAC/Sources/CalendarDesk/SettingsWindow.swift $MAC/Sources/CalendarDesk/Brand.swift $MAC/Sources/CalendarDesk/Strings.swift ;;
      hero*|menu-docs*) echo $MAC/Sources/CalendarDesk/MenuBar.swift $MAC/Sources/CalendarDesk/RowViews.swift $MAC/Sources/CalendarDesk/Strings.swift ;;
      idle-*) echo shared/tests/expected/idle-icon.txt ;;   # the idle icon's look is pinned by this golden
      dmg*) echo $MAC/scripts/build-release.sh $MAC/scripts/make-dmg-background.swift $MAC/assets/AppIcon.icns ;;
      social-preview*) echo $MAC/scripts/make-social-preview.swift $MAC/assets/AppIcon.icns ;;
      *) echo $MAC/Sources/CalendarDesk/FirstRunWindow.swift $MAC/Sources/CalendarDesk/SettingsWindow.swift $MAC/Sources/CalendarDesk/Brand.swift $MAC/Sources/CalendarDesk/DateIcon.swift ;;
    esac
  }
  stale=0
  for img in docs/images/*.png; do
    [ -f "$img" ] || continue
    t=$(git log -1 --format=%ct -- "$img" 2>/dev/null); t=${t:-0}
    [ "$t" -eq 0 ] && continue   # not committed yet: its commit will be newer
    # a retake that came out byte for byte the same leaves no commit on the picture: docs/images/retaken.txt names it, and the
    # last commit of that list counts as the picture's date
    if grep -qx "$(basename "$img")" docs/images/retaken.txt 2>/dev/null; then
      tr=$(git log -1 --format=%ct -- docs/images/retaken.txt 2>/dev/null); tr=${tr:-0}; [ "$tr" -gt "$t" ] && t=$tr
    fi
    newest=0; newest_file=""
    for src in $(sources_for "$img"); do
      ts=$(git log -1 --format=%ct -- "$src" 2>/dev/null); ts=${ts:-0}
      [ "$ts" -gt "$newest" ] && { newest=$ts; newest_file=$src; }
    done
    if [ "$t" -lt "$newest" ]; then
      stale=$((stale + 1))
      if [ "${CHECK_REPO_ALLOW_STALE_IMAGES:-0}" = 1 ]; then note "stale picture (allowed by CHECK_REPO_ALLOW_STALE_IMAGES=1): $img is older than the last change to $newest_file"
      else fail images-stale "$img is older than the last change to $newest_file: retake it with apps/macos/scripts/make-screenshots.sh"; fi
    fi
  done
  [ "$stale" -eq 0 ] && ok "no picture in docs/images is older than the windows and icons it shows"
fi

# ---------------------------------------------------------------- result
echo
if [ "$FAILS" -gt 0 ]; then
  echo "check-repo: $FAILS problem(s), $NOTES note(s). Fix the lines marked FAIL."
  exit 1
fi
echo "check-repo: all checks passed ($NOTES note(s))."

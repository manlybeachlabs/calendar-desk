# T12: docs names, disk image and screenshot scripts, the two new repo gates. Sourced by Tests/run.sh; only calls check.
# The gates are shown red on a broken state in a scratch git repo (never in this tree), then green.
t12_scratch() {   # t12_scratch <dir>: a scratch repo holding a copy of the gate, one old picture and a newer source change
  local d=$1; rm -rf "$d"; mkdir -p "$d/scripts" "$d/docs/images" "$d/apps/macos/Sources/CalendarDesk"
  cp "$ROOT/scripts/check-repo.sh" "$d/scripts/"
  ( cd "$d" && git init -q . && git config user.name t && git config "user.email" "t""@""t.invalid"
    printf x > docs/images/a.png; GIT_AUTHOR_DATE="2026-01-01T00:00:00" GIT_COMMITTER_DATE="2026-01-01T00:00:00" git add -A >/dev/null; GIT_AUTHOR_DATE="2026-01-01T00:00:00" GIT_COMMITTER_DATE="2026-01-01T00:00:00" git commit -q -m picture
    echo "// window" > apps/macos/Sources/CalendarDesk/FirstRunWindow.swift; git add -A >/dev/null; GIT_AUTHOR_DATE="2026-02-01T00:00:00" GIT_COMMITTER_DATE="2026-02-01T00:00:00" git commit -q -m window )
}
t12_gates() {
  local d="$SCRATCH/t12repo"; t12_scratch "$d"
  local out
  out=$(cd "$d" && env -u CHECK_REPO_ALLOW_STALE_IMAGES scripts/check-repo.sh 2>&1 || true)
  echo "picture older than FirstRunWindow.swift fails: $(printf '%s\n' "$out" | grep -c 'FAIL  \[images-stale\] docs/images/a.png')"
  out=$(cd "$d" && CHECK_REPO_ALLOW_STALE_IMAGES=1 scripts/check-repo.sh 2>&1 || true)
  echo "same state with CHECK_REPO_ALLOW_STALE_IMAGES=1 only warns: fail=$(printf '%s\n' "$out" | grep -c 'FAIL  \[images-stale\]') note=$(printf '%s\n' "$out" | grep -c 'note  stale picture')"
  ( cd "$d" && printf y > docs/images/a.png && git add -A >/dev/null && GIT_AUTHOR_DATE="2026-03-01T00:00:00" GIT_COMMITTER_DATE="2026-03-01T00:00:00" git commit -q -m retaken )
  out=$(cd "$d" && env -u CHECK_REPO_ALLOW_STALE_IMAGES scripts/check-repo.sh 2>&1 || true)
  echo "picture retaken after the window change passes: $(printf '%s\n' "$out" | grep -c 'FAIL  \[images-stale\]')"
  ( cd "$d" && printf 'The page Settings & %s.\n' About > bad.md && printf 'See manly%scalendar.\n' - > bad2.md && printf 'A folder ~/.config/manly%scalendar and manly%scalendar.log are fine.\n' - - > fine.md )
  out=$(cd "$d" && CHECK_REPO_ALLOW_STALE_IMAGES=1 scripts/check-repo.sh 2>&1 || true)
  echo "old page name fails: $(printf '%s\n' "$out" | grep -c 'FAIL  \[oldnames\] bad.md')"
  echo "old repo name fails: $(printf '%s\n' "$out" | grep -c 'FAIL  \[oldnames\] bad2.md')"
  echo "hidden settings folder and its log file are allowed: $(printf '%s\n' "$out" | grep -c 'FAIL  \[oldnames\] fine.md')"
}
check t12-gates t12_gates

t12_files() {
  grep -q '<key>CFBundleDevelopmentRegion</key><string>en</string>' scripts/build-release.sh && echo "Info.plist has CFBundleDevelopmentRegion en: yes" || echo "Info.plist has CFBundleDevelopmentRegion en: NO"
  for kv in "icon size of opts to 96" "{140, 170}" "{400, 170}" "make-dmg-background" "{200, 120, 740, 502}"; do
    grep -qF "$kv" scripts/build-release.sh && echo "build-release.sh has: $kv" || echo "build-release.sh has: $kv: NO"
  done
  local o="$SCRATCH/t12bg"; rm -rf "$o"; mkdir -p "$o"
  swiftc -O scripts/make-dmg-background.swift -o "$o/mk" 2>/dev/null && "$o/mk" "$o/out" \
    && echo "background.png: $(sips -g pixelWidth -g pixelHeight "$o/out/background.png" | awk '/pixel/ {printf "%s ", $2}')" \
    && echo "background-2x.png: $(sips -g pixelWidth -g pixelHeight "$o/out/background-2x.png" | awk '/pixel/ {printf "%s ", $2}')" \
    && "$o/mk" "$o/again" && echo "drawn the same way twice: $(cmp -s "$o/out/background-2x.png" "$o/again/background-2x.png" && echo yes || echo NO)"
  swiftc -O scripts/make-social-preview.swift -o "$o/mks" 2>/dev/null && "$o/mks" "$ROOT/shared/brand/calendar-desk/png/calendar-desk-light-logo/1024.png" "$o/social.png" \
    && echo "social-preview: $(sips -g pixelWidth -g pixelHeight "$o/social.png" | awk '/pixel/ {printf "%s ", $2}')"
  for w in "Calendar Desk" "Manly Beach Labs" "Google Calendar on your desk."; do
    grep -qF "$w" scripts/make-social-preview.swift && echo "social text has $w: yes" || echo "social text has $w: NO"
  done
  for f in "$ROOT/README.md" "$ROOT/docs/messaging.md"; do
    grep -qF "Google Calendar on your desk." "$f" && echo "${f#"$ROOT"/} leads with the line: yes" || echo "${f#"$ROOT"/} leads with the line: NO"
    grep -q "Dock icon" "$f" && echo "${f#"$ROOT"/} names both halves (Dock icon): yes" || echo "${f#"$ROOT"/} names both halves: NO"
  done
}
check t12-files t12_files

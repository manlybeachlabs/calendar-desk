# On Apple silicon the Calendar window never runs through Rosetta: Calendar Desk starts itself again natively when it runs through
# Rosetta, starts Firefox and firefoxpwa natively, its app file's starter does the same, and an Intel-only engine, firefoxpwa's
# Firefox or Homebrew firefoxpwa is caught (NativeArch.swift).
check native-arch-table     "$BIN" --native-arch-table
# A Calendar app made the 0.2 way by an Intel Homebrew's firefoxpwa (/usr/local, Intel only, newer than ours): Calendar Desk moves it
# to its own firefoxpwa at its start (and so after an update): the app file's starter is written again for ours, by full path, with
# the same site; Homebrew's copy is left in place and the old starter kept aside. The same on an Intel Mac (ours is used everywhere).
moved_starter() {
  local t; t=$(mktemp -d)
  mkdir -p "$t/CD.app/Contents/Helpers" "$t/CD.app/Contents/Resources/firefoxpwa/userchrome/profile/chrome/pwa" "$t/brew/Cellar/firefoxpwa/2.21.0/bin" \
           "$t/pwa/profiles/PROF" "$t/apps/Calendar.app/Contents/MacOS" "$t/engine"
  printf '#!/bin/sh\n' > "$t/CD.app/Contents/Helpers/firefoxpwa"; chmod +x "$t/CD.app/Contents/Helpers/firefoxpwa"
  touch "$t/CD.app/Contents/Resources/firefoxpwa/userchrome/profile/chrome/pwa/chrome.sys.mjs"
  echo "firefoxpwa 2.20.1 (PWAsForFirefox), test" > "$t/CD.app/Contents/Resources/firefoxpwa/SOURCE.txt"
  printf '\xcf\xfa\xed\xfe\x07\x00\x00\x01' > "$t/brew/Cellar/firefoxpwa/2.21.0/bin/firefoxpwa"; chmod +x "$t/brew/Cellar/firefoxpwa/2.21.0/bin/firefoxpwa"   # Intel only
  ln -s Cellar/firefoxpwa/2.21.0/bin/firefoxpwa "$t/brew/firefoxpwa"
  printf '{"sites":{"SITE01":{"profile":"PROF","config":{"name":"Calendar","document_url":"https://calendar.google.com/"}}}}' > "$t/pwa/config.json"
  printf '<plist><dict><key>CFBundleIdentifier</key><string>FFPWA-SITE01</string></dict></plist>' > "$t/apps/Calendar.app/Contents/Info.plist"
  local old="#!/bin/sh"$'\n'"exec '$t/brew/firefoxpwa' site launch --direct-launch 'SITE01' \"\$@\""
  for silicon in 1 0; do
    printf '%s\n' "$old" > "$t/apps/Calendar.app/Contents/MacOS/loader"; chmod +x "$t/apps/Calendar.app/Contents/MacOS/loader"; rm -f "$t/apps/Calendar.app/Contents/MacOS/loader.firefoxpwa"
    echo "== $([ $silicon = 1 ] && echo "Apple silicon" || echo "Intel Mac (the same: ours is used on every Mac)")"
    NEXTCAL_FAKE_APPLE_SILICON=$silicon NEXTCAL_BUNDLE_DIR="$t/CD.app" NEXTCAL_HOMEBREW_FIREFOXPWA="$t/brew/firefoxpwa" NEXTCAL_PWA_DIR="$t/pwa" \
      NEXTCAL_APPS_DIR="$t/apps" NEXTCAL_ENGINE_DIR="$t/engine" "$BIN" --apply-starter | sed "s|$t|T|g"
    sed "s|$t|T|g" "$t/apps/Calendar.app/Contents/MacOS/loader"
    echo "old starter kept aside: $([ -f "$t/apps/Calendar.app/Contents/MacOS/loader.firefoxpwa" ] && echo yes || echo no); Homebrew's copy still there: $([ -x "$t/brew/firefoxpwa" ] && echo yes || echo NO)"
  done
  rm -rf "$t"
}
check rosetta-moved-starter moved_starter

# No start of firefoxpwa relies on PATH: with an Intel-only firefoxpwa first on PATH, the app file's starter and the install script
# name ours by its full path. Lists every line that runs a bare `firefoxpwa` (none is right).
no_path_lookup() {
  local t; t=$(mktemp -d)
  mkdir -p "$t/CD.app/Contents/Helpers" "$t/CD.app/Contents/Resources/firefoxpwa/userchrome/profile/chrome/pwa" "$t/path" "$t/pwa/profiles/PROF" \
           "$t/apps/Calendar.app/Contents/MacOS" "$t/engine"
  printf '#!/bin/sh\n' > "$t/CD.app/Contents/Helpers/firefoxpwa"; chmod +x "$t/CD.app/Contents/Helpers/firefoxpwa"
  touch "$t/CD.app/Contents/Resources/firefoxpwa/userchrome/profile/chrome/pwa/chrome.sys.mjs"
  printf '\xcf\xfa\xed\xfe\x07\x00\x00\x01' > "$t/path/firefoxpwa"; chmod +x "$t/path/firefoxpwa"
  printf '{"sites":{"SITE01":{"profile":"PROF","config":{"name":"Calendar","document_url":"https://calendar.google.com/"}}}}' > "$t/pwa/config.json"
  printf '<plist><dict><key>CFBundleIdentifier</key><string>FFPWA-SITE01</string></dict></plist>' > "$t/apps/Calendar.app/Contents/Info.plist"
  printf '#!/bin/sh\nexec firefoxpwa site launch --direct-launch SITE01 "$@"\n' > "$t/apps/Calendar.app/Contents/MacOS/loader"
  local env=(PATH="$t/path:$PATH" NEXTCAL_FAKE_APPLE_SILICON=1 NEXTCAL_BUNDLE_DIR="$t/CD.app" NEXTCAL_HOMEBREW_FIREFOXPWA="$t/path/firefoxpwa"
             NEXTCAL_PWA_DIR="$t/pwa" NEXTCAL_APPS_DIR="$t/apps" NEXTCAL_ENGINE_DIR="$t/engine" NEXTCAL_FAKE_DEPS=missing:runtime)
  env "${env[@]}" "$BIN" --apply-starter | sed "s|$t|T|g"
  for what in starter install-script; do
    if [ $what = starter ]; then cat "$t/apps/Calendar.app/Contents/MacOS/loader"; else env "${env[@]}" "$BIN" --print-install-script; fi \
      | grep -E '(^|[;&|(!]|then|do|exec|env( [A-Z_]+=[^ ]+)*)[[:space:]]*firefoxpwa[[:space:]]' | grep -v '^[[:space:]]*#' > "$t/bare" || true
    echo "$what: runs ours by full path: $(grep -c "$t/CD.app/Contents/Helpers/firefoxpwa" <(if [ $what = starter ]; then cat "$t/apps/Calendar.app/Contents/MacOS/loader"; else env "${env[@]}" "$BIN" --print-install-script; fi) | sed 's/^0$/NO/;s/^[1-9][0-9]*$/yes/'); lines that run a bare firefoxpwa: $(wc -l < "$t/bare" | tr -d ' ')"
    sed "s|$t|T|g" "$t/bare"
  done
  rm -rf "$t"
}
check rosetta-no-path-lookup no_path_lookup
# firefoxpwa's Firefox built for Intel Macs only, on Apple silicon: listed as missing, and the install script removes it before its
# runtime step (which skips a folder that is there), so it is installed again; on an Intel Mac it is left alone.
intel_runtime() {
  local t; t=$(mktemp -d); mkdir -p "$t/pwa/runtime/Firefox.app/Contents/MacOS" "$t/h"
  printf '\xcf\xfa\xed\xfe\x07\x00\x00\x01' > "$t/pwa/runtime/Firefox.app/Contents/MacOS/firefox"
  for silicon in 1 0; do
    echo "== $([ $silicon = 1 ] && echo "Apple silicon" || echo "Intel Mac")"
    NEXTCAL_HOME="$t/h" NEXTCAL_PWA_DIR="$t/pwa" NEXTCAL_FIREFOXPWA=/test/bin/firefoxpwa NEXTCAL_FAKE_APPLE_SILICON=$silicon "$BIN" --check-requirements || true
    NEXTCAL_HOME="$t/h" NEXTCAL_PWA_DIR="$t/pwa" NEXTCAL_FIREFOXPWA=/test/bin/firefoxpwa NEXTCAL_FAKE_APPLE_SILICON=$silicon "$BIN" --print-install-script | grep -F 'if [ -d "$RUNTIME_APP" ]; then'
  done
  rm -rf "$t"
}
check rosetta-intel-runtime intel_runtime

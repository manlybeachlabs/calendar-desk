# Light install (0.2.1): Calendar Desk carries firefoxpwa, so a new install only downloads Mozilla's Firefox. Sourced by Tests/run.sh;
# only calls check. Fake tools on PATH; the real install is never run, nothing reaches the network.

# what is missing when a firefoxpwa is there: only the engine, never Apple's tools or Homebrew (even with neither on the Mac)
light_requirements() {
  for brew in none /test/bin/brew; do
    echo "firefoxpwa there, Homebrew $([ $brew = none ] && echo absent || echo present), no engine: $(NEXTCAL_FIREFOXPWA=/test/bin/firefoxpwa NEXTCAL_BREW=$brew NEXTCAL_PWA_DIR=/nonexistent-manly-calendar-test/firefoxpwa "$BIN" --check-requirements)"
  done
}
check light-requirements light_requirements

# the variables our firefoxpwa gets (none for a Homebrew one), and the app file's starter with them
check light-bundled-firefoxpwa "$BIN" --bundled-firefoxpwa-table

# the script when only the engine is missing, run as a standard user (not an administrator) on a Mac without Apple's tools or Homebrew
light_script_run() {
  local t; t=$(mktemp -d); mkdir -p "$t/bin" "$t/pwa" "$t/home" "$t/h"
  printf '#!/bin/bash\nif [ "$1 $2" = "runtime install" ]; then mkdir -p "%s/runtime/Firefox.app"; fi\n' "$t/pwa" > "$t/bin/firefoxpwa"
  printf '#!/bin/bash\necho "fake open $*" >> "%s/open.log"\n' "$t" > "$t/bin/open"
  printf '#!/bin/bash\necho staff everyone\n' > "$t/bin/id"                        # not an administrator
  printf '#!/bin/bash\nexit 2\n' > "$t/bin/xcode-select"                           # no Apple tools
  printf '#!/bin/bash\necho "sudo $*" >> "%s/sudo.log"; exit 1\n' "$t" > "$t/bin/sudo"   # must never be called
  printf '#!/bin/bash\nexit 1\n' > "$t/bin/hdiutil"
  cat > "$t/bin/curl" <<'CURL'
#!/bin/bash
case "$*" in
  *url_effective*) printf 'https://example.invalid/firefox.dmg' ;;
  *) case "$1" in
       -sIL) printf 'HTTP/2 200\r\ncontent-length: 1000\r\n\r\n' ;;
       -fsSL) while [ $# -gt 0 ]; do [ "$1" = -o ] && head -c 1000 /dev/zero > "$2"; shift; done ;;
     esac ;;
esac
exit 0
CURL
  chmod +x "$t/bin/"*
  NEXTCAL_HOME="$t/home" NEXTCAL_PWA_DIR="$t/pwa" NEXTCAL_FAKE_DEPS=missing:runtime "$BIN" --print-install-script > "$t/install.command"
  echo "bash -n: $(bash -n "$t/install.command" && echo ok)"
  echo "header lists: $(grep '^#   - ' "$t/install.command" | sed 's/^#   - //')"
  echo "NEED_TOOLS: $(grep -oE '^NEED_TOOLS=[01]' "$t/install.command")"
  HOME="$t/h" PATH="$t/bin:/usr/bin:/bin" bash "$t/install.command" 3>"$t/fd3.log" 2>&1 | grep -E '^(Setting up|Step|All set|That did|This needs|Type your|macOS asks)'
  echo "step marker at the end: $(cat "$t/home/CalendarDesk-install.step"); failed marker: $([ -e "$t/home/CalendarDesk-install.failed" ] && cat "$t/home/CalendarDesk-install.failed" || echo none)"
  echo "sudo called: $([ -e "$t/sudo.log" ] && echo YES || echo no)"
  echo "window lines: $(tr '\n' ' ' < "$t/fd3.log" | sed 's/@@percent runtime [0-9]* //g')"
  echo "returned to the app: $(head -1 "$t/open.log")"
  rm -rf "$t"
}
check light-script-run light_script_run

# honest failure reasons: no network, Mozilla's site not answering, disk full (the window shows the line of the reason)
light_script_failures() {
  for case in network mozilla disk; do
    local t; t=$(mktemp -d); mkdir -p "$t/bin" "$t/pwa" "$t/home" "$t/h"
    printf '#!/bin/bash\nexit 1\n' > "$t/bin/firefoxpwa"
    printf '#!/bin/bash\nexit 0\n' > "$t/bin/open"
    printf '#!/bin/bash\nexit 1\n' > "$t/bin/hdiutil"
    case $case in
      network) printf '#!/bin/bash\nexit 6\n' > "$t/bin/curl" ;;                                     # nothing answers
      mozilla) printf '#!/bin/bash\ncase "$*" in *captive.apple.com*) exit 0 ;; esac\nexit 7\n' > "$t/bin/curl" ;;   # Apple answers, Mozilla does not
      disk) printf '#!/bin/bash\nexit 0\n' > "$t/bin/curl"
            printf '#!/bin/bash\necho "Filesystem 1024-blocks Used Available Capacity Mounted on"\necho "/dev/disk3s5 1000000 999000 1000 100%% /"\n' > "$t/bin/df" ;;
    esac
    chmod +x "$t/bin/"*
    NEXTCAL_HOME="$t/home" NEXTCAL_PWA_DIR="$t/pwa" NEXTCAL_FAKE_DEPS=missing:runtime "$BIN" --print-install-script > "$t/install.command"
    local said; said=$(HOME="$t/h" PATH="$t/bin:/usr/bin:/bin" bash "$t/install.command" 2>&1 | grep -vE '^(Setting up|$|In Calendar Desk|\(For experts)' | head -1)
    echo "$case: reason $(cat "$t/home/CalendarDesk-install.failed" 2>/dev/null || echo none); says: $said"
    rm -rf "$t"
  done
}
check light-script-failures light_script_failures

# the Welcome window when only the engine is missing: one tile, no password line, no Apple tools, no Homebrew
light_welcome() {
  NEXTCAL_FAKE_FREE_SPACE=ok NEXTCAL_FAKE_DEPS=missing:runtime "$BIN" --first-run-text | sed -n '/^-- install$/,/^-- installFailed$/p' | sed '$d'
}
check light-welcome light_welcome
if light_welcome | grep -qiE 'password|homebrew|developer tools|apple'; then echo "FAILED   light-welcome-no-password-no-tools"; fail=1; else echo "ok       light-welcome-no-password-no-tools"; fi

# the release build puts firefoxpwa inside the app and signs it before the app (inside out), never with --deep
light_build_script() {
  local f=scripts/build-release.sh
  echo "builds firefoxpwa: $(grep -c 'scripts/build-firefoxpwa.sh' "$f" | sed 's/^0$/NO/;s/^[1-9].*$/yes/')"
  echo "into Contents/Helpers: $(grep -c 'Contents/Helpers/firefoxpwa"$' "$f" | sed 's/^0$/NO/;s/^[1-9].*$/yes/')"
  echo "license and source note carried: $(grep -cE 'cp "\$FIREFOXPWA_DIR/(LICENSE|SOURCE.txt)"' "$f")"
  local helper app; helper=$(grep -n '^"\${SIGN\[@\]}" .*Helpers/firefoxpwa"$' "$f" | head -1 | cut -d: -f1); app=$(grep -n '^"\${SIGN\[@\]}" "\$APP"$' "$f" | head -1 | cut -d: -f1)
  [ -n "$helper" ] && [ -n "$app" ] && [ "$helper" -lt "$app" ] && echo "firefoxpwa signed before the app: yes" || echo "firefoxpwa signed before the app: NO"
  echo "Developer ID signing uses the hardened runtime and a timestamp: $(grep -c '^  SIGN=(codesign --force --options runtime --timestamp --sign "\$SIGN_IDENTITY")' "$f" | sed 's/^1$/yes/;s/^0$/NO/')"
  echo "--deep used to sign: $(grep -E '(^\s*codesign --force|SIGN=\()' "$f" | grep -c -e '--deep' | sed 's/^0$/no/;s/^[1-9].*$/YES/')"
  echo "firefoxpwa patches applied by the build: $(ls scripts/firefoxpwa-patches/ | tr '\n' ' ')"
  echo "the starter patch removes swiftc: $(grep -c '^-.*Command::new("swiftc")' scripts/firefoxpwa-patches/macos-shell-loader.patch | sed 's/^1$/yes/;s/^0$/NO/'), adds no new swiftc: $(grep -c '^+.*Command::new("swiftc")' scripts/firefoxpwa-patches/macos-shell-loader.patch | sed 's/^0$/yes/;s/^[1-9]$/NO/')"
  local b=scripts/build-firefoxpwa.sh
  echo "source pinned: $(grep -oE '^FFPWA_VERSION="[^"]+"' "$b"), sha256 $(grep -cE '^FFPWA_SHA256="[0-9a-f]{64}"' "$b" | sed 's/^1$/pinned/;s/^0$/NOT PINNED/'), rust $(grep -oE '^RUST_TOOLCHAIN="[^"]+"' "$b" | cut -d'"' -f2), --locked: $(grep -c 'build --release --locked' "$b" | sed 's/^1$/yes/;s/^0$/NO/')"
}
check light-build-script light_build_script

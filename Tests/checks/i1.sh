# I1: setup inside the Welcome window; fast, resumable downloads. Sourced by Tests/run.sh; only calls check.

# console text, machine lines, progress weights, status lines (pure)
check i1-console-and-progress "$BIN" --i1-lines

# the script: syntax, the engine download resumes (-C -) and never uses curl's own --retry, it starts before the Apple tools step, nothing opens Terminal
i1_script() {
  NEXTCAL_HOME=/nonexistent-manly-calendar-test/home NEXTCAL_PWA_DIR=/nonexistent-manly-calendar-test/firefoxpwa NEXTCAL_FAKE_DEPS=missing "$BIN" --print-install-script
}
i1_script_shape() {
  local f; f=$(mktemp); i1_script > "$f"
  bash -n "$f" && echo "bash -n: ok"
  local curl_line; curl_line=$(grep -n 'curl -fsSL -C -' "$f" | head -1)
  echo "engine curl has -C -: $(printf '%s' "$curl_line" | grep -c -e '-C -' | sed 's/^1$/yes/;s/^0$/NO/')"
  echo "engine curl has a connect timeout and a speed limit: $(printf '%s' "$curl_line" | grep -c -e '--connect-timeout 15 --speed-limit 2048 --speed-time 30' | sed 's/^1$/yes/;s/^0$/NO/')"
  echo "engine curl has no --retry: $(printf '%s' "$curl_line" | grep -c -e '--retry' | sed 's/^0$/yes/;s/^1$/NO/')"
  echo "--retry only on the Homebrew installer fetch: $(grep -c -e '--retry' "$f") line(s)"
  local dl step; dl=$(grep -n '^\[ -d "\$RUNTIME_APP" \] || start_engine_download' "$f" | head -1 | cut -d: -f1); step=$(grep -n 'emit "step clt"' "$f" | head -1 | cut -d: -f1)
  [ -n "$dl" ] && [ -n "$step" ] && [ "$dl" -lt "$step" ] && echo "the download starts before the clt step: yes" || echo "the download starts before the clt step: NO"
  local sudo_line; sudo_line=$(grep -n '^ *sudo -v ||' "$f" | head -1 | cut -d: -f1)
  local admin_line; admin_line=$(grep -n '^    admin_steps$' "$f" | head -1 | cut -d: -f1)
  [ -n "$sudo_line" ] && [ -n "$admin_line" ] && [ "$dl" -lt "$admin_line" ] && [ "$dl" -lt "$sudo_line" ] && echo "the download starts first, then the password is asked (macOS's window in the Welcome window, sudo in Terminal): yes" || echo "the download starts first, then the password is asked: NO"
  echo "sudo -v lines: $(grep -c 'sudo -v' "$f"), keep-alive: $(grep -c 'sudo -n -v' "$f")"
  echo "script opens Terminal: $(grep -c 'open -a Terminal' "$f" | sed 's/^0$/no/;s/^[1-9].*$/YES/')"
  echo "in-window path opens Terminal: $(sed -n '/private func installInWindow/,/^    }/p' Sources/CalendarDesk/FirstRunWindow.swift | grep -c 'installInTerminal\|writeAndOpenInstaller\|NSWorkspace\|open -a' | sed 's/^0$/no/;s/^[1-9].*$/YES/')"
  echo "machine lines on fd 3 (step, percent, done, fail): $(grep -c '^emit "step ' "$f") steps, $(grep -c 'emit "done ' "$f") dones, $(grep -c 'emit "percent' "$f") percent, $(grep -c 'emit "fail' "$f") fail"
  echo "codesign check before copying: $(grep -c 'codesign --verify --deep --strict' "$f" | sed 's/^1$/yes/;s/^0$/NO/'), team id check: $(grep -c 'TeamIdentifier=' "$f" | sed 's/^1$/yes/;s/^0$/NO/')"
  echo "Homebrew: $(for w in HOMEBREW_DOWNLOAD_CONCURRENCY=auto HOMEBREW_CURL_RETRIES=5 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_ASK=1 HOMEBREW_NO_COLOR=1; do grep -q "$w" "$f" && printf '%s ' "${w%%=*}" || printf 'MISSING:%s ' "$w"; done)"
  echo "installer saved to a file, not run from \$(...): $(grep -c 'NONINTERACTIVE=1 /bin/bash "\$BREW_INSTALLER"' "$f" | sed 's/^1$/yes/;s/^0$/NO/')"
  echo "network failures stop with reason network: $(grep -c 'set -- network' "$f") place(s)"
  rm -f "$f"
}
check i1-script-shape i1_script_shape

# the setup in a real pseudo-terminal, without a window: the password prompt is seen (typing hidden), the machine lines stay out of the pane, the bar follows
i1_pty_run() {
  "$BIN" --setup-pty-test "$PWD/Tests/fixtures/fake-setup.sh" | grep -v '^$'
}
check i1-pty-run i1_pty_run

# Cancel: Ctrl-C ends the script ("cancelled"), nothing is left running
i1_pty_cancel() {
  PTY_TEST_CANCEL_AFTER=2.5 "$BIN" --setup-pty-test "$PWD/Tests/fixtures/fake-setup.sh" | sed -n '1,4p'
  sleep 1; echo "fake setup still running: $(pgrep -f fake-setup.sh | wc -l | tr -d ' ')"
}
check i1-pty-cancel i1_pty_cancel

# the engine installs from the downloaded file when it attaches, copies and verifies (fake hdiutil, codesign and ditto; no network)
i1_local_route() {
  local t; t=$(mktemp -d); mkdir -p "$t/bin" "$t/pwa" "$t/home" "$t/h"
  printf '#!/bin/bash\necho fake brew\n' > "$t/bin/brew"
  printf '#!/bin/bash\necho "fake firefoxpwa $*"; exit 1\n' > "$t/bin/firefoxpwa"       # the fallback must not be needed
  printf '#!/bin/bash\n:\n' > "$t/bin/open"
  printf '#!/bin/bash\necho staff admin\n' > "$t/bin/id"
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
  # hdiutil attach ... -mountpoint DIR file: makes DIR/Firefox.app; detach does nothing
  cat > "$t/bin/hdiutil" <<'HDI'
#!/bin/bash
if [ "$1" = attach ]; then while [ $# -gt 0 ]; do [ "$1" = -mountpoint ] && { mkdir -p "$2/Firefox.app/Contents"; echo engine > "$2/Firefox.app/Contents/x"; }; shift; done; fi
exit 0
HDI
  printf '#!/bin/bash\nif [ "$1" = -dv ]; then echo "TeamIdentifier=43AQ936H96" >&2; fi\nexit 0\n' > "$t/bin/codesign"
  printf '#!/bin/bash\ncp -R "$1" "$2"\n' > "$t/bin/ditto"
  chmod +x "$t/bin/"*
  mkdir -p "$t/pwa/runtime/old"; echo old > "$t/pwa/runtime/old/file"      # the runtime folder is emptied first
  NEXTCAL_HOME="$t/home" NEXTCAL_PWA_DIR="$t/pwa" NEXTCAL_FAKE_DEPS=missing:runtime "$BIN" --print-install-script > "$t/install.command"
  # a drop-in sh runs 'rm -d' style; the folder 'runtime' exists but has no Firefox.app, so the engine is still missing
  HOME="$t/h" PATH="$t/bin:/usr/bin:/bin" bash "$t/install.command" 2>&1 | grep -E '^(Step|All set|That did)'
  echo "engine copied from the local file: $([ -f "$t/pwa/runtime/Firefox.app/Contents/x" ] && echo yes || echo NO)"
  echo "runtime folder emptied first: $([ -e "$t/pwa/runtime/old" ] && echo NO || echo yes)"
  echo "downloaded file removed afterwards: $([ -e "$t/h/Library/Caches/CalendarDesk/firefox.dmg" ] && echo NO || echo yes)"
  echo "firefoxpwa runtime install not needed: $([ -e "$t/home/CalendarDesk-install.failed" ] && echo NO || echo yes)"
  rm -rf "$t"
}
check i1-local-route i1_local_route

# the administrator steps: run as root by macOS after its own password window; fixed text, signed package only
i1_admin_script() {
  local f; f=$(mktemp); NEXTCAL_HOME=/nonexistent-manly-calendar-test/home "$BIN" --print-admin-script > "$f"
  bash -n "$f" && echo "bash -n: ok"
  echo "Homebrew package checked for Homebrew's team before installing: $(grep -c 'pkgutil --check-signature "$PKG" | grep -q "(927JGANW46)"' "$f" | sed 's/^1$/yes/;s/^0$/NO/')"
  echo "installer -pkg only after that check: $(awk '/check-signature/ {c=NR} /installer -pkg/ {i=NR} END {print (c && i > c) ? "yes" : "NO"}' "$f")"
  echo "Apple's tools through softwareupdate: $(grep -c '/usr/sbin/softwareupdate -i --verbose' "$f" | sed 's/^1$/yes/;s/^0$/NO/')"
  echo "no curl, no download as root: $(grep -cE 'curl|wget' "$f" | sed 's/^0$/yes/;s/^[1-9].*$/NO/')"
  echo "result and log given back to the user: $(grep -c 'chown "$OWNER" "$LOG" "$RESULT.tmp"' "$f" | sed 's/^1$/yes/;s/^0$/NO/')"
  echo "the window's script asks for it only in the window, on Apple silicon: $(NEXTCAL_HOME=/nonexistent-manly-calendar-test/home NEXTCAL_PWA_DIR=/nonexistent-manly-calendar-test/firefoxpwa NEXTCAL_FAKE_DEPS=missing "$BIN" --print-install-script | grep -c 'uname -m)" = arm64 ]; then PKG_ROUTE=1' | sed 's/^1$/yes/;s/^0$/NO/')"
  rm -f "$f"
}
check i1-admin-script i1_admin_script

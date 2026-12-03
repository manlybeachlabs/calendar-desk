#!/bin/bash
# A fake setup for pictures and checks, with no network: NEXTCAL_FAKE_SETUP=<this file> makes the Welcome window run it instead of the real script.
# It prints realistic lines, the machine lines on descriptor 3, a \r progress bar, and asks for a password once (typing hidden).
emit() { { printf '@@%s\n' "$*" >&3; } 2>/dev/null; return 0; }
echo "Setting up Calendar Desk. This takes a while. You can leave it running."
echo
echo "Type your Mac password and press Return. Nothing shows while you type; that is normal."
read -rs -p "Password: " pw; echo
[ -n "${FAKE_SETUP_FAIL_AT:-}" ] || true
emit "step clt"
echo "Step 1 of 4: Apple Developer Tools (Apple's command line tools)."
echo "Installing Command Line Tools for Xcode"
sleep 1
emit "done clt"
emit "step brew"
echo "==> Checking for sudo access (which may request your password)..."
echo "==> Downloading and installing Homebrew..."
sleep 1
emit "done brew"
emit "step firefoxpwa"
echo "==> Fetching downloads for: firefoxpwa"
sleep 1
emit "done firefoxpwa"
emit "step runtime"
echo "Step 4 of 4: downloading the Firefox engine from Mozilla."
for p in 0 10 20 30 40 50 60 70 80 90 100; do
  printf '\r  Downloading the Firefox engine… %s %%   ' "$p"
  emit "percent runtime $p"
  sleep 0.4
done
printf '\n'
[ "${FAKE_SETUP_FAIL:-}" = 1 ] && { echo runtime > "${NEXTCAL_FAKE_FAILED_FILE:-/dev/null}"; emit "fail runtime"; exit 1; }
emit "done runtime"
# "finish the install" for a window that checks the requirements through a file
[ -n "${NEXTCAL_FAKE_DEPS_FILE:-}" ] && echo ready > "$NEXTCAL_FAKE_DEPS_FILE"
echo "All set. Returning to Calendar Desk…"

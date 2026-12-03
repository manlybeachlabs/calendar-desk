# T1: the install script and the tool names (only calls check).
t1_script() {
  NEXTCAL_HOME=/nonexistent-manly-calendar-test/home NEXTCAL_PWA_DIR=/nonexistent-manly-calendar-test/firefoxpwa NEXTCAL_FAKE_DEPS=missing "$BIN" --print-install-script
}
t1_syntax() {
  local f; f=$(mktemp); t1_script > "$f"
  bash -n "$f" && echo "bash -n: ok"
  echo "official: $(grep -c 'official' "$f" || true)"
  for w in 'id -Gn | grep -qw admin || stop admin' 'curl -fsI https://github.com' 'stop clt-cancelled' 'stop network' 'stop pwa' 'stop runtime' 'stop brew' 'Calendar Desk Setup.command'; do
    echo "has $w: $(grep -cF -e "$w" "$f" | sed 's/^[1-9][0-9]*$/yes/;s/^0$/NO/')"
  done
  rm -f "$f"
}
check t1-script-syntax t1_syntax

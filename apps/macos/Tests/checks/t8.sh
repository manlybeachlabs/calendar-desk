# T8: the Calendar Desk date icon (band hue like the app icon, none of Google's blue or red, a readable day number at 1024 and 32 px, PNG hashes for a fixed date)
check date-icon-check "$BIN" --date-icon-check
if "$BIN" --date-icon-check | grep -q "^FAIL"; then echo "FAILED   date-icon-check-measurements"; fail=1; else echo "ok       date-icon-check-measurements"; fi

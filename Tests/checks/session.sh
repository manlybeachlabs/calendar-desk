# Session cookies, the SAPISID hash and the Calendar app's site, read from scratch folders only (no network, no real profile).
# Sourced by Tests/run.sh; only calls check. The mode prints names, never cookie values.
ses_section() { "$BIN" --session-table | awk -v s="== $1" '/^== /{p=($0==s); next} p'; }
ses_cookies() { ses_section "session cookies"; }
ses_hash()    { ses_section "sapisid hash"; }
ses_site()    { ses_section "calendar site"; }
check live-09-session-cookies ses_cookies
check live-10-sapisid-hash    ses_hash
check live-11-calendar-site   ses_site

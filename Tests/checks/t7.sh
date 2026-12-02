# T7: the Calendar window says Calendar Desk
t7_src=Sources/CalendarDesk/DockIcon.swift
check t7-moz-document-scope  bash -c "grep -o '@-moz-document [a-z-]*(\"[^\"]*\")' $t7_src | sort -u"
check t7-no-google-menu-text bash -c "! grep -q 'Google Calendar menu' $t7_src && echo none"
# Google's sign-in page is never restyled or changed: accounts.google.com appears only as the address the signed-out sales page
# is sent to (SIGN_IN_URL, the owner's 2 Dec round), never in a style rule or anywhere else
check t7-no-accounts-domain  bash -c "! grep 'accounts.google.com' $t7_src | grep -qv 'const SIGN_IN_URL = ' && echo none"
check t7-header-markers      bash -c "grep -c 'Calendar Desk header: \(begin\|end\) \*/' $t7_src"

# T7: the Calendar window says Calendar Desk
t7_src=Sources/CalendarDesk/DockIcon.swift
check t7-moz-document-scope  bash -c "grep -o '@-moz-document [a-z-]*(\"[^\"]*\")' $t7_src | sort -u"
check t7-no-google-menu-text bash -c "! grep -q 'Google Calendar menu' $t7_src && echo none"
check t7-no-accounts-domain  bash -c "! grep -q 'accounts.google.com' $t7_src && echo none"
check t7-header-markers      bash -c "grep -c 'Calendar Desk header: \(begin\|end\) \*/' $t7_src"

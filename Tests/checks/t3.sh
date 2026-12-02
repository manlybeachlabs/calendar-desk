# T3: uninstall removes the one app
t3_src=Sources/CalendarDesk/Uninstall.swift
check t3-destructive-button  bash -c "grep -c 'hasDestructiveAction' $t3_src"
check t3-no-calendar-app     bash -c "! grep -q 'Calendar app' $t3_src && ! grep -q 'Calendar app' Tests/expected/uninstall-plan.txt && echo none"
check t3-window-command      bash -c "grep -o 'would run: firefoxpwa site uninstall <site id>' <(.build/release/CalendarDesk --uninstall-plan) | sort -u"

# T2: the Calendar window behaves like an app: no Firefox question at quit, no Restore Session page after a kill.
# The six profile prefs, as the setup would write them (dry run: nothing is changed).
t2_quit_prefs() { setup_dry_run | grep -E '"(browser\.warnOnQuitShortcut|browser\.warnOnQuit|browser\.tabs\.warnOnClose|browser\.sessionstore\.resume_from_crash|toolkit\.startup\.max_resumed_crashes|browser\.startup\.page)"' | sed "s|^.*/user.js: ||"; }
check t2-quit-prefs         t2_quit_prefs

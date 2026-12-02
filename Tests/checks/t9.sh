# T9: Settings & More. Sourced by Tests/run.sh; only calls check.
t9_source() {
  if grep -q 'Google Calendar…' Sources/CalendarDesk/Strings.swift; then echo "button title Google Calendar…: present"; else echo "button title Google Calendar…: absent"; fi
  if grep -q 'tertiaryLabelColor' Sources/CalendarDesk/SettingsWindow.swift; then echo "tertiaryLabelColor in SettingsWindow.swift: present"; else echo "tertiaryLabelColor in SettingsWindow.swift: absent"; fi
  if grep -q 'miniaturizable' Sources/CalendarDesk/SettingsWindow.swift; then echo "miniaturizable: yes"; else echo "miniaturizable: NO"; fi
  if grep -n 'un\.' Sources/CalendarDesk/SettingsWindow.swift | grep -q 'refusesFirstResponder'; then echo "uninstall link refuses focus: yes"; else echo "uninstall link refuses focus: no"; fi
}
check t9-source t9_source

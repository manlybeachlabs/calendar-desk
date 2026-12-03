# R2-F3: the Calendar window's header mark, shortcuts, tab icons, closed-app icon, date-icon check. Sourced by Tests/run.sh; only calls check.
r2f3_css() {
  local f=Sources/CalendarDesk/DockIcon.swift
  grep -q 'background: url("data:image/png;base64' $f && grep -q '28px 28px no-repeat' $f && echo "header icon is a 28 px background: yes" || echo "header icon is a 28 px background: NO"
  grep -q 'content: url("data:image/png;base64,\\#(icon)")' $f && echo "header icon is not an image in content: NO" || echo "header icon is not an image in content: yes"
  grep -q 'color: inherit' $f && echo "header text takes Google's own colour: yes" || echo "header text takes Google's own colour: NO"
  grep -q '#3c4043\|#e3e3e3' $f && echo "no fixed header text colours: NO" || echo "no fixed header text colours: yes"
  grep -q 'tab-icon-dark.png' $f && grep -q 'prefers-color-scheme: dark' $f && echo "dark tab icon in the dark appearance: yes" || echo "dark tab icon in the dark appearance: NO"
  grep -q 'headerDark\|headerIconDark' $f && echo "no dark header logo: NO" || echo "no dark header logo: yes"
}
check r2f3-css r2f3_css
r2f3_misc() {
  grep -q 'writeClosedAppIcon' Sources/CalendarDesk/DateIcon.swift && echo "closed app icon follows the Mac's appearance: yes" || echo "closed app icon follows the Mac's appearance: NO"
  grep -q 'Set up Google Calendar' Sources/CalendarDesk/DateIcon.swift && echo "no old setup wording: NO" || echo "no old setup wording: yes"
  grep -q 'brand dark palette' Sources/CalendarDesk/DateIcon.swift && echo "dark hue check reads the dark SVG: NO" || echo "dark hue check reads the dark SVG: yes"
  grep -q 'accentText' Sources/CalendarDesk/Brand.swift && grep -q 'Brand.accentText' Sources/CalendarDesk/SettingsWindow.swift && echo "links use the text accent: yes" || echo "links use the text accent: NO"
  local out; out=$(.build/release/CalendarDesk --dock-hook-script)
  printf '%s\n' "$out" | grep -q 'applyDockIcon(); setTimeout' && echo "Dock icon applied at once at start-up: yes" || echo "Dock icon applied at once at start-up: NO"
  printf '%s\n' "$out" | grep -q 'blob/main/docs/install.md' && echo "removal steps link in the script: yes" || echo "removal steps link in the script: NO"
}
check r2f3-misc r2f3_misc

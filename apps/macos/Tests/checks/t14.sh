# T14: the owner's brand icons. Sourced by Tests/run.sh; only calls check.
t14_icons() {
  local b=$ROOT/shared/brand/calendar-desk/macos
  cmp -s assets/AppIcon.icns "$b/calendar-desk-light-logo.icns" && echo "AppIcon.icns is the light logo: yes" || echo "AppIcon.icns is the light logo: NO"
  cmp -s assets/AppIcon-dark.icns "$b/calendar-desk-dark-logo.icns" && echo "AppIcon-dark.icns is the dark logo: yes" || echo "AppIcon-dark.icns is the dark logo: NO"
  cmp -s assets/AppIcon.svg "$ROOT/shared/brand/calendar-desk/svg/calendar-desk-light-logo.svg" && echo "AppIcon.svg is the light logo: yes" || echo "AppIcon.svg is the light logo: NO"
  [ -f Sources/CalendarDesk/Brand.swift ] && grep -q 'func appIconImage' Sources/CalendarDesk/Brand.swift && echo "Brand.swift has appIconImage: yes" || echo "Brand.swift has appIconImage: NO"
  grep -q 'func appIconImage' Sources/CalendarDesk/SettingsWindow.swift && echo "appIconImage only in Brand.swift: NO" || echo "appIconImage only in Brand.swift: yes"
  grep -q 'AppIcon-dark.icns' scripts/build-release.sh && echo "build script bundles the dark logo: yes" || echo "build script bundles the dark logo: NO"
  grep -qiE 'ff7a45|ff4d6d|0b6e87' Sources/CalendarDesk/DateIcon.swift && echo "date icon: no old coral or teal: NO" || echo "date icon: no old coral or teal: yes"
}
check t14-brand-icons t14_icons

#!/bin/bash
# Made-up calendars around "now" for tests: prints the NEXTCAL_ICS_FILES value (two accounts, three call services, documents).
# usage: eval "$(tools/fake-ics.sh /tmp/fake-cal [minutes-until-the-Design-review] [norunning])"
dir=${1:-/tmp/fake-cal}; shift; first=${1:-3}; norun=${2:-}
mkdir -p "$dir"
t() { date -u -d "$1" +%Y%m%dT%H%M%SZ; }
ev() { # uid start end summary description location
  printf 'BEGIN:VEVENT\r\nUID:%s\r\nDTSTART:%s\r\nDTEND:%s\r\nSUMMARY:%s\r\nDESCRIPTION:%s\r\nLOCATION:%s\r\nEND:VEVENT\r\n' "$1" "$2" "$3" "$4" "$5" "$6"
}
{
  printf 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//fake//EN\r\n'
  [ -z "$norun" ] && ev standup "$(t '-10 min')" "$(t '+5 min')" "Standup" "Join https://meet.google.com/abc-defg-hij" ""
  ev design "$(t "+$first min")" "$(t "+$((first+45)) min")" "Design review" "https://zoom.us/j/123456789 Spec https://docs.google.com/document/d/abc/edit Mockups https://www.figma.com/file/xyz" ""
  ev customer "$(t '+3 hours')" "$(t '+4 hours')" "Customer call" "https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc%40thread.v2/0" ""
  ev planning "$(t '+1 day')" "$(t '+1 day +1 hour')" "Planning" "https://meet.google.com/xyz-abcd-efg Agenda https://docs.google.com/document/d/def/edit" ""
  printf 'END:VCALENDAR\r\n'
} > "$dir/work.ics"
{
  printf 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//fake//EN\r\n'
  ev lunch "$(t '+1 day +2 hours')" "$(t '+1 day +3 hours')" "Lunch with Sam" "" "Cafe Roma"
  ev dentist "$(t '+5 hours')" "$(t '+6 hours')" "Dentist" "" "Main St"
  printf 'END:VCALENDAR\r\n'
} > "$dir/personal.ics"
echo "export NEXTCAL_ICS_FILES='$dir/work.ics|Work|me@work.example|#4285f4;$dir/personal.ics|Personal|me@home.example|#33b679'"

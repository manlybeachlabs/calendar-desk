#!/bin/bash
# One timeline of real clicks/keys in the test desktop, with screenshots: menu, Settings, notice, tray signal, full screen card.
# usage: evidence.sh dark|light [outdir]    (the session must already run: testdesk/session.sh <scheme>)
scheme=${1:-dark}; out=${2:-/tmp/ev}; mkdir -p "$out"
here=$(cd "$(dirname "$0")" && pwd); td=$here/testdesk; APPBIN=${APPBIN:-/tmp/aot2/calendar-desk}
eval "$($here/fake-ics.sh /tmp/fake-cal 4 norunning)"
[ -f /tmp/app.pid ] && kill $(cat /tmp/app.pid) 2>/dev/null; sleep 2   # a copy that still runs would take over (single instance)
rm -rf /tmp/gshome/.config/calendar-desk
export CALDESK_ICON_DIR=${CALDESK_ICON_DIR:-$(cd "$here/../data/icons" && pwd)}
source /tmp/gs.env
(setsid bash -c "echo \$\$ > /tmp/app.pid; exec $td/run.sh $APPBIN --background" > /tmp/app.log 2>&1 &)
S=$(date +%s)
at() { n=$(( $(date +%s) - S )); [ $1 -gt $n ] && sleep $(( $1 - n )); }
at 8;   $td/run.sh $td/input.py "click 1118 16" "sleep 1.5" "shot $out/${scheme}_menu.png" "key Escape" >/dev/null 2>&1
at 22;  $td/run.sh $APPBIN --settings; sleep 2.5; $td/run.sh $td/shot.py $out/${scheme}_settings.png >/dev/null
        $td/run.sh $td/input.py "click 897 79" "sleep 1" >/dev/null 2>&1
at 40;  $td/run.sh $APPBIN --welcome; sleep 2.5; $td/run.sh $td/shot.py $out/${scheme}_welcome.png >/dev/null
        $td/run.sh $td/input.py "click 615 137" "sleep 1" >/dev/null 2>&1
at 126; $td/run.sh $td/shot.py $out/${scheme}_notice.png >/dev/null
at 186; $td/run.sh $td/shot.py $out/${scheme}_signal_minute1.png >/dev/null
        $td/run.sh $td/input.py "click 1118 16" "sleep 1.5" "shot $out/${scheme}_signal_stopped_after_click.png" "key Escape" >/dev/null 2>&1
at 246; $td/run.sh $td/shot.py $out/${scheme}_fullscreen.png >/dev/null
echo "done $(date +%T)"

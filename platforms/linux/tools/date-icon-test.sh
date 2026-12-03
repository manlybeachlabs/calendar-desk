#!/bin/bash
# The date icon across midnight on the test desktop (GNOME, testdesk/session.sh running with the Ubuntu dock): starts the app with its clock
# 25 seconds before midnight, takes pictures of the dock before and after, and says how many seconds the dock took to change.
# usage: date-icon-test.sh light|dark outdir        env: APPBIN (the installed binary), FFPWA_ROOT (extracted firefoxpwa package), SITE (id of the Calendar window)
set -u
scheme=${1:-light}; out=${2:-/tmp/dateicon}; mkdir -p "$out"
here=$(cd "$(dirname "$0")" && pwd); td=$here/testdesk
APPBIN=${APPBIN:?binary}; FFPWA_ROOT=${FFPWA_ROOT:?firefoxpwa root}
[ -f /tmp/app.pid ] && kill $(cat /tmp/app.pid) 2>/dev/null; sleep 1
now=$(date +%s.%N); midnight=$(date -d "tomorrow 00:00" +%s)
off=$(python3 -c "print((${midnight} - ${now} - 25) / 60)")            # app clock = 23:59:35
t0=$(python3 -c "print(${now} + 25)")                                  # real time at which the app clock reaches midnight
export CALDESK_NOW_OFFSET_MIN=$off CALDESK_DEBUG=1 CALDESK_FIREFOXPWA=$FFPWA_ROOT/usr/bin/firefoxpwa FFPWA_SYSDATA=$FFPWA_ROOT/usr/share/firefoxpwa FFPWA_EXECUTABLES=$FFPWA_ROOT/usr/bin
export MOZ_ENABLE_WAYLAND=1 NEXTCAL_ICS_FILES="$(grep -o "NEXTCAL_ICS_FILES='[^']*'" /tmp/fake-env 2>/dev/null | cut -d"'" -f2)"
unset NEXTCAL_ICS_FILES   # the icon does not depend on the calendar data
(setsid bash -c "echo \$\$ > /tmp/app.pid; exec $td/run.sh $APPBIN" > $out/app-$scheme.log 2>&1 &)
shot() { $td/run.sh python3 $td/shot.py "$1" >/dev/null 2>&1; }
sleep 20; shot $out/${scheme}_before_full.png; cp $out/${scheme}_before_full.png $out/base.png
echo "the app clock reaches midnight at $(date -d @${t0%.*} +%T) (real time)"
changed=""
sleep 3
for i in $(seq 1 90); do
  f=$out/${scheme}_poll_$i.png; shot $f; t=$(date +%s.%N)
  if python3 - "$out/base.png" "$f" <<'PY'
import sys
from PIL import Image, ImageChops
a=Image.open(sys.argv[1]).convert("RGB").crop((5,150,62,300)); b=Image.open(sys.argv[2]).convert("RGB").crop((5,150,62,300))
sys.exit(0 if ImageChops.difference(a,b).getbbox() else 1)
PY
  then changed=$t; sleep 2; shot $out/${scheme}_after_full.png; break; fi
done
python3 - <<PY
t0=$t0; c="${changed}"
print("dock icon changed %.1f s after the app clock crossed midnight (pictures every ~1 s, so +-1 s)" % (float(c)-t0) if c else "NO CHANGE seen")
PY
grep "date-icon" $out/app-$scheme.log

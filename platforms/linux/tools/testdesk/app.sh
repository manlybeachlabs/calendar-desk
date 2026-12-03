#!/bin/bash
# (re)start the app inside the test session; pid in /tmp/app.pid. usage: app.sh [app args]   env: APP (command, default the Debug build)
here=$(cd "$(dirname "$0")" && pwd)
[ -f /tmp/app.pid ] && kill $(cat /tmp/app.pid) 2>/dev/null; sleep 1
root=$(cd "$here/../.." && pwd)
export PATH=/home/ocg/.dotnet:$HOME/.dotnet:$PATH
APPCMD=${APP:-"dotnet $root/src/bin/Debug/net8.0/calendar-desk.dll"}
( setsid bash -c 'echo $$ > /tmp/app.pid; exec "$0" bash -c "$APPCMD \"\$@\"" _ "$@"' "$here/run.sh" "$@" > /tmp/app.log 2>&1 & )

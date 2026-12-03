# Test desktop (no real desktop needed)

An isolated headless GNOME Shell 46 (Wayland) with the Ubuntu AppIndicator extension, a throw-away HOME (`/tmp/gshome`) and its own D-Bus
session, so nothing of the real user's settings is touched (check `dconf read /org/gnome/shell/enabled-extensions` before and after).

* `session.sh light|dark` starts it (writes `/tmp/gs.env`). Needs `pipewire` running in `/tmp/gsrun` for real input.
* `run.sh <cmd>` runs a command inside it. `app.sh [args]` starts the app in it.
* `input.py "click X Y" "key Escape" "type text" "sleep S" "shot /tmp/x.png"` makes real clicks and keys (Mutter RemoteDesktop) and takes screenshots.
* `shot.py file.png` takes a screenshot (it owns `org.gnome.Screenshot` to pass the Shell's sender check).

These helpers are test tooling only (Python); the app itself has no Python.

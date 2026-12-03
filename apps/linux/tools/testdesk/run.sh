#!/bin/bash
# run a command inside the isolated test session (see session.sh)
source /tmp/gs.env; export WAYLAND_DISPLAY=wayland-0 XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=ubuntu:GNOME GDK_BACKEND=wayland
unset DISPLAY
exec "$@"

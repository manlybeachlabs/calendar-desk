#!/bin/bash
# Isolated headless GNOME session for tests. HOME is a throwaway dir so the real user's dconf/config is never touched.
# usage: session.sh light|dark   -> writes /tmp/gs.env with DBUS_SESSION_BUS_ADDRESS + WAYLAND_DISPLAY
export HOME=/tmp/gshome; mkdir -p $HOME
unset WAYLAND_DISPLAY DISPLAY
export XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_CONFIG_HOME=$HOME/.config XDG_DATA_HOME=$HOME/.local/share XDG_CACHE_HOME=$HOME/.cache
export XDG_RUNTIME_DIR=/tmp/gsrun; mkdir -p -m 700 $XDG_RUNTIME_DIR
SCHEME=default; [ "$1" = dark ] && SCHEME=prefer-dark
# pipewire is needed for remote input
(pgrep -u $(id -u) -f "^pipewire$" >/dev/null || (setsid pipewire >/dev/null 2>&1 &))
exec dbus-run-session -- bash -c "
 dconf write /org/gnome/shell/enabled-extensions \"['ubuntu-appindicators@ubuntu.com']\"
 dconf write /org/gnome/desktop/interface/color-scheme \"'$SCHEME'\"
 gnome-shell --headless --wayland --virtual-monitor 1280x800 > /tmp/gs.log 2>&1 &
 sleep 6; printf 'export DBUS_SESSION_BUS_ADDRESS=%s\nexport XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR\nexport HOME=$HOME\n' \"\$DBUS_SESSION_BUS_ADDRESS\" > /tmp/gs.env
 wait"

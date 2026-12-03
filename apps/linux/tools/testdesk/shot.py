#!/usr/bin/python3
# test tooling only: screenshot of the headless GNOME session (owns org.gnome.Screenshot to pass Shell's sender check)
import sys, gi
from gi.repository import Gio, GLib
out = sys.argv[1]
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
loop = GLib.MainLoop()
def acquired(c, name):
    bus.call("org.gnome.Shell.Screenshot", "/org/gnome/Shell/Screenshot", "org.gnome.Shell.Screenshot", "Screenshot",
             GLib.Variant("(bbs)", (False, False, out)), None, Gio.DBusCallFlags.NONE, 10000, None, done)
def done(b, res):
    try: print(b.call_finish(res).unpack())
    except Exception as e: print("ERR", e)
    loop.quit()
Gio.bus_own_name_on_connection(bus, "org.gnome.Screenshot", Gio.BusNameOwnerFlags.NONE, acquired, None)
GLib.timeout_add(12000, loop.quit)
loop.run()

#!/usr/bin/python3
# test tooling: real keys and clicks in the headless GNOME session via Mutter RemoteDesktop (+ ScreenCast stream for absolute pointer)
# usage: input.py "click 1200 15" "key Escape" "type hello" "move x y" "sleep 1"
import sys, time, gi
from gi.repository import Gio, GLib
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
def call(dest, path, iface, m, args=None, sig=None):
    return bus.call_sync(dest, path, iface, m, GLib.Variant(sig, args) if sig else None, None, Gio.DBusCallFlags.NONE, 10000, None)
RD, SC = "org.gnome.Mutter.RemoteDesktop", "org.gnome.Mutter.ScreenCast"
rd = call(RD, "/org/gnome/Mutter/RemoteDesktop", RD, "CreateSession").unpack()[0]
sid = call(RD, rd, RD+".Session", "Get" if False else "org.freedesktop.DBus.Properties.Get".split(".")[-1]) if False else None
sid = bus.call_sync(RD, rd, "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", (RD+".Session", "SessionId")), None, Gio.DBusCallFlags.NONE, 10000, None).unpack()[0]
sc = call(SC, "/org/gnome/Mutter/ScreenCast", SC, "CreateSession", ({"remote-desktop-session-id": GLib.Variant("s", sid)},), "(a{sv})").unpack()[0]
stream = call(SC, sc, SC+".Session", "RecordMonitor", ("", {}), "(sa{sv})").unpack()[0]
call(RD, rd, RD+".Session", "Start")
time.sleep(1)
K = {"Escape": 65307, "Return": 65293, "Tab": 65289, "Super": 65515, "Down": 65364, "Up": 65362, "space": 32}
def keysym(s): return K.get(s, ord(s) if len(s) == 1 else 0)
def n(m, args, sig): call(RD, rd, RD+".Session", m, args, sig)
for c in sys.argv[1:]:
    p = c.split()
    if p[0] == "click":
        # GTK needs an "enter" before a press: approach in two steps
        n("NotifyPointerMotionAbsolute", (stream, float(p[1]) - 25, float(p[2]) - 8), "(sdd)"); time.sleep(.25)
        n("NotifyPointerMotionAbsolute", (stream, float(p[1]), float(p[2])), "(sdd)"); time.sleep(.35)
        n("NotifyPointerButton", (272, True), "(ib)"); time.sleep(.08); n("NotifyPointerButton", (272, False), "(ib)")
    elif p[0] == "move": n("NotifyPointerMotionAbsolute", (stream, float(p[1]), float(p[2])), "(sdd)")
    elif p[0] == "key":
        ks = keysym(p[1]); n("NotifyKeyboardKeysym", (ks, True), "(ub)"); time.sleep(.05); n("NotifyKeyboardKeysym", (ks, False), "(ub)")
    elif p[0] == "type":
        for ch in " ".join(p[1:]):
            ks = ord(ch); n("NotifyKeyboardKeysym", (ks, True), "(ub)"); n("NotifyKeyboardKeysym", (ks, False), "(ub)"); time.sleep(.03)
    elif p[0] == "sleep": time.sleep(float(p[1]))
    elif p[0] == "shot":
        # screenshot while the input session is still open (a menu stays open); owns org.gnome.Screenshot for the Shell's sender check
        done = []
        def acq(c, name):
            bus.call("org.gnome.Shell.Screenshot", "/org/gnome/Shell/Screenshot", "org.gnome.Shell.Screenshot", "Screenshot", GLib.Variant("(bbs)", (False, False, p[1])), None, Gio.DBusCallFlags.NONE, 10000, None, lambda b, r: (b.call_finish(r), done.append(1)))
        Gio.bus_own_name_on_connection(bus, "org.gnome.Screenshot", Gio.BusNameOwnerFlags.NONE, acq, None)
        ctx = GLib.MainContext.default(); t0 = time.time()
        while not done and time.time() - t0 < 10: ctx.iteration(False); time.sleep(0.02)
    time.sleep(.3)
call(RD, rd, RD+".Session", "Stop")
try: call(SC, sc, SC+".Session", "Stop")
except Exception: pass

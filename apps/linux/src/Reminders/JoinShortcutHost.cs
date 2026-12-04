using System.Runtime.InteropServices;
using CalendarDesk.Core;
using Tmds.DBus.Protocol;

namespace CalendarDesk.Linux;

public enum RegisterResult { Ok, Taken, Unavailable }

/// <summary>
/// Holds the join shortcut with the system, only while the app asks for it (the core's lease decides when). X11: a separate display connection and
/// XGrabKey on the root window (with Caps Lock and Num Lock variants); a combination another app holds (BadAccess) is not stolen. Wayland: the
/// GlobalShortcuts portal, a session opened while a reminder shows and closed after it. Without the portal nothing is held (the desktop's own
/// keyboard settings can run <c>calendar-desk --join-meeting</c>).
/// </summary>
public sealed class JoinShortcutHost
{
    public event Action? Pressed;          // on the UI thread
    public ShortcutBackend Backend { get; private set; }
    public bool BackendKnown { get; private set; }
    public RegisterResult LastFailure { get; private set; } = RegisterResult.Ok;
    readonly SynchronizationContext _ui;
    readonly X11Grab _x11 = new();
    readonly PortalGrab _portal;
    int _generation;

    public JoinShortcutHost(SynchronizationContext ui)
    {
        _ui = ui;
        _portal = new PortalGrab(ui, () => Pressed?.Invoke());
        var type = Environment.GetEnvironmentVariable("XDG_SESSION_TYPE"); var wl = Environment.GetEnvironmentVariable("WAYLAND_DISPLAY");
        if (JoinShortcutKeys.Choose(type, wl, false) == ShortcutBackend.X11) { Backend = ShortcutBackend.X11; BackendKnown = true; }
        else _ = Task.Run(async () =>
        {
            var ok = await _portal.ProbeAsync();
            _ui.Post(_ => { Backend = ok ? ShortcutBackend.Portal : ShortcutBackend.Unavailable; BackendKnown = true; }, null);
        });
    }

    /// <summary>Hold the combination. <paramref name="done"/> answers on the UI thread (at once on X11).</summary>
    public void Register(Shortcut s, Action<RegisterResult> done)
    {
        var gen = ++_generation;
        if (Backend == ShortcutBackend.X11)
        {
            var r = _x11.Grab(s, () => Pressed?.Invoke());
            LastFailure = r; done(r);
        }
        else if (Backend == ShortcutBackend.Portal)
            _ = Task.Run(async () =>
            {
                var ok = await _portal.OpenAsync(s, () => gen != _generation);
                _ui.Post(_ => { if (gen != _generation) return; LastFailure = ok ? RegisterResult.Ok : RegisterResult.Unavailable; done(LastFailure); }, null);
            });
        else { LastFailure = RegisterResult.Unavailable; done(RegisterResult.Unavailable); }
    }

    public void Release()
    {
        _generation++;
        if (Backend == ShortcutBackend.X11) _x11.Ungrab();
        else if (Backend == ShortcutBackend.Portal)
        {
            var released = _generation;
            _ = Task.Run(() => _portal.CloseAsync(() => released == _generation));   // not when a newer Register started: that one closes the old session itself
        }
    }

    // ---- X11 ----
    sealed class X11Grab
    {
        const string X = "libX11.so.6";
        [DllImport(X)] static extern IntPtr XOpenDisplay(IntPtr name);
        [DllImport(X)] static extern int XCloseDisplay(IntPtr d);
        [DllImport(X)] static extern UIntPtr XDefaultRootWindow(IntPtr d);
        [DllImport(X)] static extern int XKeysymToKeycode(IntPtr d, UIntPtr keysym);
        [DllImport(X)] static extern int XGrabKey(IntPtr d, int keycode, uint modifiers, UIntPtr window, int ownerEvents, int pointerMode, int keyboardMode);
        [DllImport(X)] static extern int XUngrabKey(IntPtr d, int keycode, uint modifiers, UIntPtr window);
        [DllImport(X)] static extern int XSync(IntPtr d, int discard);
        [DllImport(X)] static extern int XPending(IntPtr d);
        [DllImport(X)] static extern int XNextEvent(IntPtr d, IntPtr ev);
        [DllImport(X)] static extern IntPtr XSetErrorHandler(IntPtr handler);
        delegate int ErrorHandler(IntPtr display, IntPtr errorEvent);
        static bool _badAccess;
        static readonly ErrorHandler Handler = (_, ev) => { if (Marshal.ReadByte(ev, 32) == 10) _badAccess = true; return 0; };   // XErrorEvent.error_code 10 = BadAccess

        IntPtr _d; UIntPtr _root; int _keycode; uint[] _masks = Array.Empty<uint>(); bool _held; uint _timer; int _gen; Action? _pressed;
        readonly IntPtr _ev = Marshal.AllocHGlobal(192);

        public RegisterResult Grab(Shortcut s, Action pressed)
        {
            Ungrab();
            try
            {
                _d = XOpenDisplay(IntPtr.Zero);
                if (_d == IntPtr.Zero) return RegisterResult.Unavailable;
                _root = XDefaultRootWindow(_d);
                _keycode = XKeysymToKeycode(_d, (UIntPtr)JoinShortcutKeys.Keysym(s));
                if (_keycode == 0) { Close(); return RegisterResult.Unavailable; }
                _masks = JoinShortcutKeys.GrabMasks(s);
                _badAccess = false;
                var old = XSetErrorHandler(Marshal.GetFunctionPointerForDelegate(Handler));
                try
                {
                    foreach (var m in _masks) XGrabKey(_d, _keycode, m, _root, 1, 1, 1);   // owner_events true, async pointer and keyboard
                    XSync(_d, 0);
                }
                finally { XSetErrorHandler(old); }
                if (_badAccess)
                {   // another app holds the combination: release what we got, do not steal
                    foreach (var m in _masks) XUngrabKey(_d, _keycode, m, _root);
                    XSync(_d, 0); Close();
                    return RegisterResult.Taken;
                }
                _held = true; _pressed = pressed;
                var gen = ++_gen;
                _timer = GLib.Functions.TimeoutAdd(0, 50, () => Poll(gen));
                return RegisterResult.Ok;
            }
            catch (Exception e) when (e is DllNotFoundException or EntryPointNotFoundException) { Close(); return RegisterResult.Unavailable; }
        }

        bool Poll(int gen)
        {
            if (!_held || gen != _gen) return false;   // a poller of an earlier grab stops here, so a quick re-grab never runs two
            bool pressed = false;
            while (XPending(_d) > 0) { XNextEvent(_d, _ev); var type = Marshal.ReadInt32(_ev, 0); if (Environment.GetEnvironmentVariable("CALDESK_DEBUG") == "1") Console.Error.WriteLine($"join shortcut: x event {type}"); if (type == 2) pressed = true; }   // KeyPress
            if (pressed) _pressed?.Invoke();
            return _held;
        }

        public void Ungrab()
        {
            if (_d == IntPtr.Zero) return;
            if (_held) { foreach (var m in _masks) XUngrabKey(_d, _keycode, m, _root); XSync(_d, 0); }
            _held = false; _gen++;
            if (_timer != 0) { GLib.Functions.SourceRemove(_timer); _timer = 0; }
            Close();
        }
        void Close() { if (_d != IntPtr.Zero) { XCloseDisplay(_d); _d = IntPtr.Zero; } }
    }

    // ---- Wayland: xdg-desktop-portal GlobalShortcuts ----
    sealed class PortalGrab
    {
        const string Dest = "org.freedesktop.portal.Desktop", ObjPath = "/org/freedesktop/portal/desktop", Iface = "org.freedesktop.portal.GlobalShortcuts";
        readonly SynchronizationContext _ui; readonly Action _pressed;
        DBusConnection? _conn; string? _session; IDisposable? _activated; int _n;
        readonly SemaphoreSlim _gate = new(1, 1);   // one open or close at a time: _session and _activated belong to whoever holds it
        public PortalGrab(SynchronizationContext ui, Action pressed) { _ui = ui; _pressed = pressed; }

        async Task<DBusConnection> Conn()
        {
            if (_conn != null) return _conn;
            var c = new DBusConnection(new DBusConnectionOptions(DBusAddress.Session!) { OnException = _ => { } });
            await c.ConnectAsync();
            return _conn = c;
        }

        /// <summary>The desktop has the GlobalShortcuts portal (its "version" property answers).</summary>
        public async Task<bool> ProbeAsync()
        {
            try
            {
                var c = await Conn();
                await c.CallMethodAsync(ProbeMessage(c), (Message m, object? _) => m.GetBodyReader().ReadVariantValue().GetUInt32(), null).WaitAsync(TimeSpan.FromSeconds(5));
                return true;
            }
            catch { return false; }
        }

        static MessageBuffer ProbeMessage(DBusConnection c)
        {
            using var w = c.GetMessageWriter();
            w.WriteMethodCallHeader(Dest, ObjPath, "org.freedesktop.DBus.Properties", "Get", "ss");
            w.WriteString(Iface); w.WriteString("version");
            return w.CreateMessage();
        }
        static MessageBuffer CloseMessage(DBusConnection c, string session)
        {
            using var w = c.GetMessageWriter();
            w.WriteMethodCallHeader(Dest, session, "org.freedesktop.portal.Session", "Close");
            return w.CreateMessage();
        }

        async Task<(uint Code, Dictionary<string, VariantValue> Results)> Request(DBusConnection c, string token, Func<MessageBuffer> call)
        {
            var sender = c.UniqueName!.TrimStart(':').Replace('.', '_');
            var tcs = new TaskCompletionSource<(uint, Dictionary<string, VariantValue>)>();
            using var sub = await c.AddMatchAsync(new MatchRule { Type = MessageType.Signal, Interface = "org.freedesktop.portal.Request", Member = "Response", Path = $"{ObjPath}/request/{sender}/{token}" },
                (Message m, object? _) => { var r = m.GetBodyReader(); var code = r.ReadUInt32(); return (code, r.ReadDictionaryOfStringToVariantValue()); },
                (Exception? ex, (uint, Dictionary<string, VariantValue>) v, object? rs, object? hs) => { if (ex != null) tcs.TrySetException(ex); else tcs.TrySetResult(v); },
                ObserverFlags.None, null, null, false);
            await c.CallMethodAsync(call());
            return await tcs.Task.WaitAsync(TimeSpan.FromSeconds(60));   // the desktop may ask the person to confirm the binding
        }

        public async Task<bool> OpenAsync(Shortcut s, Func<bool> stale)
        {
            await _gate.WaitAsync();
            try
            {
                if (stale()) return false;   // released while waiting: nothing to open
                await CloseCore();
                var c = await Conn();
                var id = Interlocked.Increment(ref _n); var tok1 = $"cd{Environment.ProcessId}a{id}"; var sessTok = $"cd{Environment.ProcessId}s{id}";
                var created = await Request(c, tok1, () =>
                {
                    using var w = c.GetMessageWriter();
                    w.WriteMethodCallHeader(Dest, ObjPath, Iface, "CreateSession", "a{sv}");
                    w.WriteDictionary(new Dictionary<string, VariantValue> { ["handle_token"] = tok1, ["session_handle_token"] = sessTok });
                    return w.CreateMessage();
                });
                if (created.Code != 0 || !created.Results.TryGetValue("session_handle", out var sh)) return false;
                var session = sh.GetString();
                if (stale()) { await CloseSession(c, session); return false; }
                _activated = await c.AddMatchAsync(new MatchRule { Type = MessageType.Signal, Interface = Iface, Member = "Activated", Path = ObjPath },
                    (Message m, object? _) => { var r = m.GetBodyReader(); return r.ReadObjectPath().ToString(); },
                    (Exception? ex, string sessionOfSignal, object? rs, object? hs) => { if (ex == null && sessionOfSignal == session) _ui.Post(_ => _pressed(), null); },
                    ObserverFlags.None, null, null, false);
                var tok2 = $"cd{Environment.ProcessId}b{id}";
                var bound = await Request(c, tok2, () =>
                {
                    using var w = c.GetMessageWriter();
                    w.WriteMethodCallHeader(Dest, ObjPath, Iface, "BindShortcuts", "oa(sa{sv})sa{sv}");
                    w.WriteObjectPath(session);
                    var arr = w.WriteArrayStart(DBusType.Struct);
                    w.WriteStructureStart(); w.WriteString(JoinShortcutKeys.ActionName);
                    w.WriteDictionary(new Dictionary<string, VariantValue> { ["description"] = "Join the meeting that is starting", ["preferred_trigger"] = JoinShortcutKeys.PortalTrigger(s) });
                    w.WriteArrayEnd(arr);
                    w.WriteString("");
                    w.WriteDictionary(new Dictionary<string, VariantValue> { ["handle_token"] = tok2 });
                    return w.CreateMessage();
                });
                if (bound.Code != 0 || stale()) { await CloseSession(c, session); _activated?.Dispose(); _activated = null; return false; }
                _session = session;
                return true;
            }
            catch (Exception e) { Console.Error.WriteLine("join shortcut: portal: " + e.Message); _activated?.Dispose(); _activated = null; return false; }
            finally { _gate.Release(); }
        }

        /// <summary>Closes the session unless <paramref name="stillClosed"/> says a newer open has been asked for since.</summary>
        public async Task CloseAsync(Func<bool>? stillClosed = null)
        {
            await _gate.WaitAsync();
            try { if (stillClosed == null || stillClosed()) await CloseCore(); }
            finally { _gate.Release(); }
        }

        async Task CloseCore()
        {
            var s = _session; _session = null; _activated?.Dispose(); _activated = null;
            if (s != null && _conn != null) await CloseSession(_conn, s);
        }

        static async Task CloseSession(DBusConnection c, string session)
        {
            try
            {
                await c.CallMethodAsync(CloseMessage(c, session));
            }
            catch { }
        }
    }
}

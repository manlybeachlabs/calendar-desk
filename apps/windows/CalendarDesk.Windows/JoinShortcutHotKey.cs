using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace CalendarDesk.Windows;

/// <summary>The stored form of a shortcut ("ctrl+alt+j") as Windows wants it: modifier flags and a virtual-key code.</summary>
public static class HotKeyMap
{
    public const uint ModAlt = 0x1, ModControl = 0x2, ModShift = 0x4, ModWin = 0x8, ModNoRepeat = 0x4000;

    /// <summary>False when the text is not modifiers plus one letter or digit. The flags do not include MOD_NOREPEAT.</summary>
    public static bool TryMap(string? stored, out uint mods, out uint vk)
    {
        mods = 0; vk = 0;
        if (string.IsNullOrWhiteSpace(stored)) return false;
        var parts = stored.Trim().ToLowerInvariant().Split('+');
        uint key = 0;
        foreach (var part in parts)
        {
            switch (part)
            {
                case "ctrl": mods |= ModControl; break;
                case "alt": mods |= ModAlt; break;
                case "shift": mods |= ModShift; break;
                case "meta": mods |= ModWin; break;
                default:
                    if (part.Length == 1 && key == 0 && ((part[0] >= 'a' && part[0] <= 'z') || (part[0] >= '0' && part[0] <= '9')))
                        key = char.ToUpperInvariant(part[0]);   // 'A'..'Z' = 0x41.., '0'..'9' = 0x30..
                    else return false;
                    break;
            }
        }
        if (key == 0 || mods == 0) return false;
        vk = key; return true;
    }
}

/// <summary>Holds one system-wide shortcut on a hidden message window. Registration is exclusive: if another app has the combination,
/// Register returns false and nothing is taken from it (never retried here; the lease decides when to try again).</summary>
public sealed class JoinShortcutHotKey : IDisposable
{
    const int WM_HOTKEY = 0x0312;
    const int ERROR_HOTKEY_ALREADY_REGISTERED = 1409;
    static int _nextId = 0x4A4B;   // "JK"; one id per instance

    [DllImport("user32.dll", SetLastError = true)] static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll", SetLastError = true)] static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    sealed class Sink : NativeWindow
    {
        public Action? OnHotKey;
        public Sink() { CreateHandle(new CreateParams { Parent = new IntPtr(-3) /* HWND_MESSAGE */, Caption = "Calendar Desk join shortcut" }); }
        protected override void WndProc(ref Message m)
        {
            if (m.Msg == WM_HOTKEY) OnHotKey?.Invoke();
            base.WndProc(ref m);
        }
    }

    readonly Sink _sink = new();
    readonly int _id = System.Threading.Interlocked.Increment(ref _nextId);
    bool _held;

    /// <summary>A press of the held combination (on the thread that created this object).</summary>
    public event Action? Pressed;
    public bool IsHeld => _held;
    /// <summary>The Win32 error of the last failed Register (1409 = another app holds it), 0 otherwise.</summary>
    public int LastError { get; private set; }

    public JoinShortcutHotKey() { _sink.OnHotKey = () => { if (_held) Pressed?.Invoke(); }; }

    public bool Register(string stored)
    {
        Release();
        LastError = 0;
        if (!HotKeyMap.TryMap(stored, out var mods, out var vk)) return false;
        if (RegisterHotKey(_sink.Handle, _id, mods | HotKeyMap.ModNoRepeat, vk)) { _held = true; return true; }
        LastError = Marshal.GetLastWin32Error();
        return false;
    }

    public void Release()
    {
        if (!_held) return;
        UnregisterHotKey(_sink.Handle, _id);
        _held = false;
    }

    public void Dispose()
    {
        Release();
        if (_sink.Handle != IntPtr.Zero) _sink.DestroyHandle();
    }
}

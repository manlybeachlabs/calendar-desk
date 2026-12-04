using CalendarDesk.Core;

namespace CalendarDesk.Linux;

public enum ShortcutBackend { X11, Portal, Unavailable }

/// <summary>The pure parts of the join shortcut on Linux: X11 keysyms and modifier masks, the portal's trigger text, a GTK key press as a combination,
/// which way of holding the keys the session allows, and the words shown in Settings.</summary>
public static class JoinShortcutKeys
{
    public const string Command = "calendar-desk --join-meeting";
    public const string ActionName = "join-meeting";
    /// <summary>REQ-KEY-08.</summary>
    public const string NoGlobalKeysText = "Wayland lets only the desktop hold global keys. Add a shortcut in your desktop's keyboard settings that runs: " + Command;

    // X11 modifier masks (X.h): Shift, Lock (Caps), Control, Mod1 (Alt), Mod2 (Num Lock), Mod4 (Super)
    public const uint ShiftMask = 1, LockMask = 2, ControlMask = 4, Mod1Mask = 8, Mod2Mask = 16, Mod4Mask = 64;

    /// <summary>X11 keysym of the key: lower-case ASCII for letters and digits.</summary>
    public static ulong Keysym(Shortcut s) => char.ToLowerInvariant(s.Key);

    public static uint Modifiers(Shortcut s) => (s.Ctrl ? ControlMask : 0) | (s.Alt ? Mod1Mask : 0) | (s.Shift ? ShiftMask : 0) | (s.Meta ? Mod4Mask : 0);

    /// <summary>The combination as grabbed: with and without Caps Lock and Num Lock, which would otherwise hide it.</summary>
    public static uint[] GrabMasks(Shortcut s)
    {
        var m = Modifiers(s);
        return new[] { m, m | LockMask, m | Mod2Mask, m | LockMask | Mod2Mask };
    }

    /// <summary>The preferred trigger in the xdg-desktop-portal GlobalShortcuts form, e.g. <c>CTRL+ALT+j</c> (Super is LOGO).</summary>
    public static string PortalTrigger(Shortcut s)
    {
        var p = new List<string>();
        if (s.Ctrl) p.Add("CTRL");
        if (s.Alt) p.Add("ALT");
        if (s.Shift) p.Add("SHIFT");
        if (s.Meta) p.Add("LOGO");
        p.Add(char.ToLowerInvariant(s.Key).ToString());
        return string.Join("+", p);
    }

    // GDK modifier bits
    public const uint GdkShift = 1, GdkControl = 4, GdkAlt = 8, GdkSuper = 1u << 26, GdkMeta = 1u << 28;
    const string ShiftedDigits = ")!@#$%^&*(";   // US layout: what Shift+0..9 gives

    /// <summary>What a key press means as a combination: null for a bare modifier or a key that is no letter or digit. Caps Lock and Num Lock are ignored.</summary>
    public static Shortcut? FromGtk(uint keyval, uint state)
    {
        char? key = null;
        if ((keyval >= 'a' && keyval <= 'z') || (keyval >= '0' && keyval <= '9')) key = (char)keyval;
        else if (keyval >= 'A' && keyval <= 'Z') key = char.ToLowerInvariant((char)keyval);
        else if (keyval < 128 && ShiftedDigits.IndexOf((char)keyval) is var i and >= 0) key = (char)('0' + i);
        if (key == null) return null;
        return new Shortcut((state & GdkControl) != 0, (state & GdkAlt) != 0, (state & GdkShift) != 0, (state & (GdkSuper | GdkMeta)) != 0, key.Value);
    }

    /// <summary>A modifier key on its own (Shift, Control, Alt, Super, Meta, Caps Lock...): keep waiting for the real key.</summary>
    public static bool IsModifierKey(uint keyval) => (keyval >= 0xffe1 && keyval <= 0xffee) || keyval == 0xfe03 || keyval == 0xff7f;

    /// <summary>X11 holds the keys on a real X11 session. A Wayland session (also when this app itself runs through XWayland) can only use the portal.</summary>
    public static ShortcutBackend Choose(string? sessionType, string? waylandDisplay, bool portalPresent)
    {
        var wayland = string.Equals(sessionType, "wayland", StringComparison.OrdinalIgnoreCase) || (string.IsNullOrEmpty(sessionType) && !string.IsNullOrEmpty(waylandDisplay));
        if (!wayland) return ShortcutBackend.X11;
        return portalPresent ? ShortcutBackend.Portal : ShortcutBackend.Unavailable;
    }

    public static bool IsJoinMeetingCommand(string[] args) => args.Contains("--join-meeting");

    public static string TakenLine(Shortcut s) => s.Label("linux") + " is used by another app";
}

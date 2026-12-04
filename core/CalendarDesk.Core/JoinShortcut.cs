using System.Text;

namespace CalendarDesk.Core;

// The join shortcut (docs/spec-join-shortcut.md, REQ-KEY-01..06): pure rules, no keys, no windows. The apps register the combination
// with their system only while ShouldHold says so; the lease tells them when to register and release.

/// <summary>One combination: modifiers plus a letter A-Z or a digit 0-9. The stored form is lower case, <c>ctrl+alt+shift+meta+j</c> in that order
/// (<c>meta</c> is Command on the Mac, Win on Windows, Super on Linux).</summary>
public sealed record Shortcut(bool Ctrl, bool Alt, bool Shift, bool Meta, char Key)
{
    public int ModifierCount => (Ctrl ? 1 : 0) + (Alt ? 1 : 0) + (Shift ? 1 : 0) + (Meta ? 1 : 0);

    /// <summary>The stored form, e.g. <c>ctrl+alt+j</c>.</summary>
    public string Store
    {
        get
        {
            var sb = new StringBuilder();
            if (Ctrl) sb.Append("ctrl+");
            if (Alt) sb.Append("alt+");
            if (Shift) sb.Append("shift+");
            if (Meta) sb.Append("meta+");
            return sb.Append(char.ToLowerInvariant(Key)).ToString();
        }
    }

    /// <summary>Parses the stored form (any order, any case, spaces ignored). Null when it is not a key with modifiers.</summary>
    public static Shortcut? Parse(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return null;
        bool ctrl = false, alt = false, shift = false, meta = false; char? key = null;
        foreach (var raw in text.Split('+'))
        {
            var p = raw.Trim().ToLowerInvariant();
            switch (p)
            {
                case "ctrl": case "control": if (ctrl) return null; ctrl = true; break;
                case "alt": case "option": if (alt) return null; alt = true; break;
                case "shift": if (shift) return null; shift = true; break;
                case "meta": case "cmd": case "command": case "win": case "super": if (meta) return null; meta = true; break;
                default:
                    if (p.Length == 1 && key == null && ((p[0] >= 'a' && p[0] <= 'z') || (p[0] >= '0' && p[0] <= '9'))) key = p[0];
                    else return null;
                    break;
            }
        }
        // a bare key is not a shortcut: at least one modifier (Validate asks for two)
        return key is { } k && (ctrl || alt || shift || meta) ? new Shortcut(ctrl, alt, shift, meta, k) : null;
    }

    /// <summary>The words or symbols shown to people. <paramref name="os"/>: "mac", "windows" or "linux".</summary>
    public string Label(string os)
    {
        var k = char.ToUpperInvariant(Key);
        if (os == "mac") return (Ctrl ? "⌃" : "") + (Alt ? "⌥" : "") + (Shift ? "⇧" : "") + (Meta ? "⌘" : "") + k;
        var parts = new List<string>();
        if (Meta) parts.Add(os == "windows" ? "Win" : "Super");   // the Windows logo key first, as Windows and GNOME write it (Win+Alt+R)
        if (Ctrl) parts.Add("Ctrl");
        if (Alt) parts.Add("Alt");
        if (Shift) parts.Add("Shift");
        parts.Add(k.ToString());
        return string.Join("+", parts);
    }
}

public sealed record ShortcutCheck(bool Ok, string? Message);

/// <summary>What the shortcut joins: the key of the meeting, and whether the card is showing (then the whole card's alert is joined).</summary>
public sealed record ShortcutTarget(string Key, bool FromCard);

public static class JoinShortcut
{
    /// <summary>The default combination per system (one place to change): Mac Control-Shift-J, Windows and Linux Win/Super-Alt-J.</summary>
    public const string DefaultMac = "ctrl+shift+j", DefaultWindows = "alt+meta+j", DefaultLinux = "alt+meta+j";
    public const string Off = "off";

    public static string DefaultFor(string os) => os switch { "mac" => DefaultMac, "windows" => DefaultWindows, _ => DefaultLinux };

    /// <summary>The system this code runs on: "mac", "windows" or "linux".</summary>
    public static string ThisOs => OperatingSystem.IsMacOS() ? "mac" : OperatingSystem.IsWindows() ? "windows" : "linux";

    /// <summary>The default of the system this runs on (used when reminders.json has no valid value).</summary>
    public static string Default => DefaultFor(ThisOs);

    /// <summary>The words for a combination that is too weak (shown the same on every system).</summary>
    public const string WeakMessage = "Use two modifier keys and a letter";

    /// <summary>The structural rule: a letter or digit and at least two modifiers (the known-conflicts list is not part of it).</summary>
    public static bool IsStructurallyValid(Shortcut? s) =>
        s != null && ((s.Key >= 'a' && s.Key <= 'z') || (s.Key >= '0' && s.Key <= '9')) && s.ModifierCount >= 2;

    /// <summary>A value from reminders.json: "off", a structurally valid combination (normalised), else the default. A known conflict still loads:
    /// the person may have chosen it before the list grew.</summary>
    public static string Normalize(string? stored)
    {
        if (stored != null && stored.Trim().ToLowerInvariant() == Off) return Off;
        var s = Shortcut.Parse(stored);
        return IsStructurallyValid(s) ? s!.Store : Default;
    }

    public static Shortcut? Current(ReminderSettings s) => s.JoinShortcut == Off ? null : Shortcut.Parse(s.JoinShortcut);

    /// <summary>Combinations other apps or the system already use, per system: stored form and who. A plain list, extended as research finds more.</summary>
    public static readonly Dictionary<string, (string Combo, string Who)[]> KnownConflicts = new()
    {
        ["mac"] = new[]
        {
            ("ctrl+alt+j", "VoiceOver"), ("ctrl+alt+m", "VoiceOver"), ("ctrl+alt+k", "VoiceOver"),
            ("alt+meta+j", "Chrome and Firefox (console)"), ("alt+meta+k", "Firefox (web console)"), ("alt+meta+m", "Firefox"),
            ("shift+meta+j", "Chrome (downloads)"), ("ctrl+meta+k", "Teams (join)"), ("ctrl+meta+m", "Zoom (mute all)"),
        },
        ["windows"] = new[]
        {
            ("ctrl+alt+*", "AltGr (types letters on many keyboards)"), ("ctrl+shift+j", "Browsers (console) and Teams"), ("ctrl+shift+k", "Firefox"),
            ("ctrl+shift+m", "Firefox and Slack"), ("alt+shift+j", "Teams (join)"), ("alt+meta+m", "Game Bar (microphone)"), ("alt+meta+k", "Windows (microphone)"),
            ("alt+meta+r", "Game Bar"), ("alt+meta+g", "Game Bar"), ("alt+meta+b", "Game Bar"), ("ctrl+alt+shift+j", "JetBrains IDEs"),
            ("ctrl+alt+shift+h", "Zoom"), ("ctrl+alt+shift+d", "Zoom"),
            ("ctrl+alt+shift+*", "AltGr (types letters on many keyboards)"),   // AltGr+Shift types capitals; the specific entries above come first
        },
        ["linux"] = new[]
        {
            ("ctrl+shift+j", "Browsers (console)"), ("ctrl+shift+k", "Browsers (console)"), ("ctrl+shift+m", "Browsers (console)"),
            ("ctrl+alt+t", "Ubuntu (terminal)"), ("ctrl+alt+l", "KDE (lock screen)"), ("ctrl+alt+d", "Ubuntu (show desktop)"), ("ctrl+alt+shift+j", "JetBrains IDEs"),
        },
    };

    static bool Matches(string combo, string stored) =>
        combo.EndsWith('*') ? stored.StartsWith(combo[..^1], StringComparison.Ordinal) && stored.Length == combo.Length : combo == stored;

    /// <summary>REQ-KEY-06: a letter or digit, at least two modifiers, not a known conflict of <paramref name="os"/> ("mac", "windows", "linux").</summary>
    public static ShortcutCheck Validate(Shortcut? s, string os)
    {
        if (!IsStructurallyValid(s)) return new(false, WeakMessage);
        s = s!;
        if (KnownConflicts.TryGetValue(os, out var list) && list.FirstOrDefault(c => Matches(c.Combo, s.Store)) is { Combo: not null } hit)
            return new(false, "Used by " + hit.Who);
        return new(true, null);
    }

    public static ShortcutCheck Validate(string? stored, string os) => Validate(Shortcut.Parse(stored), os);

    /// <summary>REQ-KEY-01: held only while the shortcut is not Off and a reminder shows (card, notice row or tray signal).</summary>
    public static bool ShouldHold(ReminderSettings settings, ReminderOutput output) =>
        settings.JoinShortcut != Off && (output.Full != null || output.Notice.Count > 0 || output.Signal != BarSignal.None);

    /// <summary>REQ-KEY-02: the card's first row, else the notice's first row, else the first meeting of the signal.</summary>
    public static ShortcutTarget? Target(ReminderOutput output)
    {
        if (output.Full is { Rows.Count: > 0 } f) return new(f.Rows[0].Key, true);
        if (output.Notice.Count > 0) return new(output.Notice[0].Key, false);
        if (output.Signal != BarSignal.None && output.SignalKeys.Count > 0) return new(output.SignalKeys[0], false);
        return null;
    }
}

public enum LeaseState { Free, Held, Taken }

/// <summary>What the app does with the system: nothing, register, release, or release then register (the shortcut changed while held).</summary>
public sealed record LeaseAction(bool Release, string? Register)
{
    public static readonly LeaseAction None = new(false, null);
    public override string ToString() => (Release, Register) switch { (false, null) => "None", (true, null) => "Release", (false, _) => $"Register({Register})", _ => $"Release, Register({Register})" };
}

/// <summary>The lease of the system shortcut (REQ-KEY-04): <c>Step</c> says what to do, <c>Result</c> reports how a register went. Taken stays
/// until nothing wants the shortcut any more (then Free) or the shortcut changes.</summary>
public sealed class ShortcutLease
{
    public LeaseState State { get; private set; } = LeaseState.Free;
    /// <summary>The combination held or (when Taken) refused.</summary>
    public string? Shortcut { get; private set; }
    public string? Taken => State == LeaseState.Taken ? Shortcut : null;
    public string? Held => State == LeaseState.Held ? Shortcut : null;

    public LeaseAction Step(bool want, string shortcut)
    {
        switch (State)
        {
            case LeaseState.Free:
                if (!want) return LeaseAction.None;
                State = LeaseState.Held; Shortcut = shortcut;
                return new(false, shortcut);
            case LeaseState.Held:
                if (!want) { State = LeaseState.Free; Shortcut = null; return new(true, null); }
                if (shortcut == Shortcut) return LeaseAction.None;
                Shortcut = shortcut;
                return new(true, shortcut);
            default: // Taken
                if (!want) { State = LeaseState.Free; Shortcut = null; return LeaseAction.None; }
                if (shortcut == Shortcut) return LeaseAction.None;
                State = LeaseState.Held; Shortcut = shortcut;
                return new(false, shortcut);
        }
    }

    /// <summary>After a Register: ok means Held; not ok means Taken (nothing is held, nothing is retried).</summary>
    public void Result(bool ok)
    {
        if (State == LeaseState.Held && !ok) State = LeaseState.Taken;
    }
}

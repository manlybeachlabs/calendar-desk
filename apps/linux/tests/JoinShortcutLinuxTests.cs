using CalendarDesk.Core;
using CalendarDesk.Linux;
using Xunit;

namespace CalendarDesk.Linux.Tests;

/// <summary>The pure parts of the Linux join shortcut: X11 keys, the portal's trigger text, a GTK key press as a combination, the session choice, the CLI argument.</summary>
public class JoinShortcutLinuxTests
{
    static Shortcut S(string t) => Shortcut.Parse(t)!;

    [Fact] public void X11_keysym_and_masks()
    {
        Assert.Equal((ulong)'j', JoinShortcutKeys.Keysym(S("alt+meta+j")));
        Assert.Equal(JoinShortcutKeys.Mod1Mask | JoinShortcutKeys.Mod4Mask, JoinShortcutKeys.Modifiers(S("alt+meta+j")));
        Assert.Equal(JoinShortcutKeys.ControlMask | JoinShortcutKeys.ShiftMask, JoinShortcutKeys.Modifiers(S("ctrl+shift+j")));
    }

    [Fact] public void X11_grabs_also_with_caps_lock_and_num_lock()
    {
        var m = JoinShortcutKeys.GrabMasks(S("alt+meta+j"));
        var b = JoinShortcutKeys.Mod1Mask | JoinShortcutKeys.Mod4Mask;
        Assert.Equal(new[] { b, b | 2, b | 16, b | 18 }, m);
    }

    [Theory]
    [InlineData("alt+meta+j", "ALT+LOGO+j")]
    [InlineData("ctrl+alt+shift+meta+7", "CTRL+ALT+SHIFT+LOGO+7")]
    [InlineData("ctrl+shift+k", "CTRL+SHIFT+k")]
    public void Portal_trigger_text(string stored, string trigger) => Assert.Equal(trigger, JoinShortcutKeys.PortalTrigger(S(stored)));

    [Fact] public void A_gtk_key_press_becomes_a_combination()
    {
        Assert.Equal("ctrl+alt+j", JoinShortcutKeys.FromGtk('J', JoinShortcutKeys.GdkControl | JoinShortcutKeys.GdkAlt)!.Store);   // Caps Lock does not matter
        Assert.Equal("alt+meta+j", JoinShortcutKeys.FromGtk('j', JoinShortcutKeys.GdkAlt | JoinShortcutKeys.GdkSuper)!.Store);
        Assert.Equal("ctrl+shift+1", JoinShortcutKeys.FromGtk('!', JoinShortcutKeys.GdkControl | JoinShortcutKeys.GdkShift)!.Store);
        Assert.Equal("ctrl+alt+5", JoinShortcutKeys.FromGtk('5', JoinShortcutKeys.GdkControl | JoinShortcutKeys.GdkAlt | 2 | 16)!.Store);
        Assert.Null(JoinShortcutKeys.FromGtk(0xff0d, JoinShortcutKeys.GdkControl));   // Return is no letter or digit
        Assert.Null(JoinShortcutKeys.FromGtk(' ', JoinShortcutKeys.GdkControl));
    }

    [Fact] public void Modifier_keys_alone_keep_the_recorder_waiting()
    {
        foreach (var k in new uint[] { 0xffe1, 0xffe3, 0xffe9, 0xffeb, 0xffe5 }) Assert.True(JoinShortcutKeys.IsModifierKey(k));
        Assert.False(JoinShortcutKeys.IsModifierKey('j'));
    }

    [Fact] public void A_recorded_combination_is_checked_as_on_linux()
    {
        Assert.False(JoinShortcut.Validate(JoinShortcutKeys.FromGtk('t', JoinShortcutKeys.GdkControl | JoinShortcutKeys.GdkAlt), "linux").Ok);   // the terminal
        Assert.True(JoinShortcut.Validate(JoinShortcutKeys.FromGtk('j', JoinShortcutKeys.GdkAlt | JoinShortcutKeys.GdkSuper), "linux").Ok);
        Assert.False(JoinShortcut.Validate(JoinShortcutKeys.FromGtk('j', JoinShortcutKeys.GdkAlt), "linux").Ok);   // one modifier
    }

    [Theory]
    [InlineData("x11", null, true, ShortcutBackend.X11)]
    [InlineData("", null, true, ShortcutBackend.X11)]
    [InlineData("wayland", "wayland-0", true, ShortcutBackend.Portal)]
    [InlineData("Wayland", null, false, ShortcutBackend.Unavailable)]
    [InlineData(null, "wayland-0", false, ShortcutBackend.Unavailable)]
    [InlineData("tty", null, true, ShortcutBackend.X11)]
    public void The_session_decides_how_the_keys_are_held(string? type, string? wl, bool portal, ShortcutBackend expect) => Assert.Equal(expect, JoinShortcutKeys.Choose(type, wl, portal));

    [Fact] public void Join_meeting_command_and_the_wayland_text()
    {
        Assert.True(JoinShortcutKeys.IsJoinMeetingCommand(new[] { "--join-meeting" }));
        Assert.False(JoinShortcutKeys.IsJoinMeetingCommand(new[] { "--settings" }));
        Assert.Equal("Wayland lets only the desktop hold global keys. Add a shortcut in your desktop's keyboard settings that runs: calendar-desk --join-meeting", JoinShortcutKeys.NoGlobalKeysText);
        Assert.Equal("Super+Alt+J is used by another app", JoinShortcutKeys.TakenLine(S("alt+meta+j")));
    }
}

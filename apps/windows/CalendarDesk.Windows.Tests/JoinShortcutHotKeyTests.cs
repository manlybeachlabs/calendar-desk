using CalendarDesk.Windows;
using Xunit;

namespace CalendarDesk.Windows.Tests;

public class HotKeyMapTests
{
    [Theory]
    [InlineData("ctrl+alt+j", 0x2u | 0x1u, 0x4Au)]
    [InlineData("ctrl+shift+a", 0x2u | 0x4u, 0x41u)]
    [InlineData("ctrl+alt+shift+meta+z", 0x2u | 0x1u | 0x4u | 0x8u, 0x5Au)]
    [InlineData("alt+shift+0", 0x1u | 0x4u, 0x30u)]
    [InlineData("ctrl+alt+9", 0x2u | 0x1u, 0x39u)]
    [InlineData("meta+shift+q", 0x8u | 0x4u, 0x51u)]
    public void StoredFormMapsToModifiersAndKey(string stored, uint mods, uint vk)
    {
        Assert.True(HotKeyMap.TryMap(stored, out var m, out var k));
        Assert.Equal(mods, m); Assert.Equal(vk, k);
    }

    [Theory]
    [InlineData("")] [InlineData("off")] [InlineData("j")] [InlineData("ctrl+alt")] [InlineData("ctrl+alt+jj")]
    [InlineData("ctrl+alt+j+k")] [InlineData("ctrl+alt+f5")] [InlineData("ctrl+alt+;")]
    public void ADamagedOrKeylessFormIsRefused(string stored) => Assert.False(HotKeyMap.TryMap(stored, out _, out _));

    [Fact] public void TheWindowsDefaultIsWinAltJ()
    {
        Assert.True(HotKeyMap.TryMap("alt+meta+j", out var m, out var k));
        Assert.Equal(HotKeyMap.ModWin | HotKeyMap.ModAlt, m); Assert.Equal((uint)'J', k);
    }

    [Theory]
    [InlineData(System.Windows.Input.Key.A, 'a')] [InlineData(System.Windows.Input.Key.Z, 'z')]
    [InlineData(System.Windows.Input.Key.D0, '0')] [InlineData(System.Windows.Input.Key.NumPad7, '7')]
    public void RecordedKeysBecomeLettersAndDigits(System.Windows.Input.Key k, char c) => Assert.Equal(c, SettingsWindow.KeyChar(k));

    [Theory] [InlineData(System.Windows.Input.Key.F5)] [InlineData(System.Windows.Input.Key.Space)] [InlineData(System.Windows.Input.Key.OemComma)]
    public void OtherKeysAreNotRecorded(System.Windows.Input.Key k) => Assert.Null(SettingsWindow.KeyChar(k));

    [Fact] public void NoRepeatIsNotPartOfTheMapping() { HotKeyMap.TryMap("ctrl+alt+j", out var m, out _); Assert.Equal(0u, m & HotKeyMap.ModNoRepeat); }
}

/// <summary>A real RegisterHotKey on hidden message windows. Uses a combination no one binds, so a running copy of the app cannot interfere.</summary>
public class HotKeyRegistrationTests
{
    const string Combo = "ctrl+alt+shift+7";

    [Fact] public void SecondWindowIsRefusedAsTakenAndReleaseFreesIt()
    {
        using var a = new JoinShortcutHotKey();
        using var b = new JoinShortcutHotKey();
        if (!a.Register(Combo) && a.LastError == 1459)
        {
            // CALDESK_REQUIRE_DESKTOP=1 (a run inside the signed-in desktop session) turns this skip into a failure, so that run really proves it
            Assert.True(System.Environment.GetEnvironmentVariable("CALDESK_REQUIRE_DESKTOP") != "1", "no desktop session: the hot key could not be registered at all");
            return;
        }   // ERROR_REQUIRES_INTERACTIVE_WINDOWSTATION: a session without a desktop (ssh, a service) cannot hold hot keys; the check then proves nothing
        Assert.True(a.IsHeld, "win32 error " + a.LastError); Assert.True(a.IsHeld);
        Assert.False(b.Register(Combo)); Assert.False(b.IsHeld);
        Assert.Equal(1409, b.LastError);                // ERROR_HOTKEY_ALREADY_REGISTERED: reported Taken, not stolen
        Assert.True(a.IsHeld);                          // the first holder is untouched
        a.Release(); Assert.False(a.IsHeld);
        Assert.True(b.Register(Combo));                 // free again
        b.Release();
    }

    [Fact] public void ADamagedShortcutRegistersNothing()
    {
        using var a = new JoinShortcutHotKey();
        Assert.False(a.Register("off")); Assert.False(a.IsHeld);
    }
}

public class SettingsShortcutSaveTests
{
    [Fact] public void OffAndARecordedCombinationReachTheFile()
    {
        var dir = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "jk-win-" + System.Guid.NewGuid().ToString("N"));
        System.IO.Directory.CreateDirectory(dir);
        try
        {
            var ctx = new CalendarDesk.Core.CoreContext { Zone = System.TimeZoneInfo.Utc, ConfigDir = dir };
            CalendarDesk.Core.ReminderSettingsStore.Save(ctx, SettingsWindow.WithShortcut(new CalendarDesk.Core.ReminderSettings(), "off"));
            Assert.Equal("off", CalendarDesk.Core.ReminderSettingsStore.Load(ctx).JoinShortcut);
            CalendarDesk.Core.ReminderSettingsStore.Save(ctx, SettingsWindow.WithShortcut(new CalendarDesk.Core.ReminderSettings(), "ctrl+shift+9"));
            Assert.Equal("ctrl+shift+9", CalendarDesk.Core.ReminderSettingsStore.Load(ctx).JoinShortcut);
        }
        finally { System.IO.Directory.Delete(dir, true); }
    }
}

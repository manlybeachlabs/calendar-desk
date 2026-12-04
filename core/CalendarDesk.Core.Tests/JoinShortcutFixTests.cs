using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

public class JoinShortcutFixTests
{
    static CoreContext Ctx(out string dir)
    {
        dir = Path.Combine(Path.GetTempPath(), "jk-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(dir);
        return new CoreContext { Zone = TimeZoneInfo.Utc, ConfigDir = dir };
    }

    [Fact]
    public void OffAndARecordedShortcutSurviveSaveAndLoad()
    {
        var ctx = Ctx(out var dir);
        try
        {
            ReminderSettingsStore.Save(ctx, new ReminderSettings().WithShortcut("off"));
            Assert.Equal("off", ReminderSettingsStore.Load(ctx).JoinShortcut);
            ReminderSettingsStore.Save(ctx, new ReminderSettings().WithShortcut("ctrl+shift+9"));
            Assert.Equal("ctrl+shift+9", ReminderSettingsStore.Load(ctx).JoinShortcut);
        }
        finally { Directory.Delete(dir, true); }
    }

    [Theory]
    [InlineData("j")] [InlineData("ctrl+j")] [InlineData("alt+j")]
    public void NormalizeRefusesWeakStoredValues(string stored) => Assert.Equal(JoinShortcut.Default, JoinShortcut.Normalize(stored));

    [Fact]
    public void NormalizeKeepsAKnownConflictThatWasChosenEarlier() => Assert.Equal("ctrl+alt+t", JoinShortcut.Normalize("ctrl+alt+t"));

    [Fact]
    public void ParseRefusesABareKey() { Assert.Null(Shortcut.Parse("j")); Assert.Null(Shortcut.Parse("7")); }

    [Theory]
    [InlineData("ctrl+alt+shift+q", "AltGr")]
    [InlineData("ctrl+alt+shift+7", "AltGr")]
    [InlineData("ctrl+alt+shift+j", "JetBrains IDEs")]
    [InlineData("ctrl+alt+shift+h", "Zoom")]
    [InlineData("ctrl+alt+shift+d", "Zoom")]
    public void WindowsAltGrShiftIsRefused(string stored, string who)
    {
        var c = JoinShortcut.Validate(stored, "windows");
        Assert.False(c.Ok);
        Assert.Contains(who, c.Message);
        Assert.StartsWith("Used by ", c.Message);
    }

    [Fact]
    public void AltGrShiftIsFineOnLinux() => Assert.True(JoinShortcut.Validate("ctrl+alt+shift+q", "linux").Ok);

    [Fact]
    public void RefusalWords()
    {
        Assert.Equal("Use two modifier keys and a letter", JoinShortcut.Validate("j", "mac").Message);
        Assert.Equal("Use two modifier keys and a letter", JoinShortcut.Validate("ctrl+j", "mac").Message);
        Assert.Equal("Use two modifier keys and a letter", JoinShortcut.Validate((Shortcut?)null, "mac").Message);
        Assert.Equal("Use two modifier keys and a letter", JoinShortcut.Validate(new Shortcut(true, true, false, false, ';'), "mac").Message);
    }
}

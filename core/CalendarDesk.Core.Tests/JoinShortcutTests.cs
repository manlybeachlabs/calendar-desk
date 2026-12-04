using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

public class JoinShortcutTests
{
    [Theory]
    [InlineData("ctrl+alt+j", "ctrl+alt+j")]
    [InlineData("Meta+Alt+J", "alt+meta+j")]
    [InlineData("shift+ctrl+7", "ctrl+shift+7")]
    [InlineData("super+alt+j", "alt+meta+j")]
    public void ParseStoresInCanonicalOrder(string text, string stored) => Assert.Equal(stored, Shortcut.Parse(text)!.Store);

    [Theory]
    [InlineData("")] [InlineData("ctrl+alt")] [InlineData("ctrl+ctrl+j")] [InlineData("ctrl+alt+jj")] [InlineData("ctrl+alt+j+k")] [InlineData("ctrl+alt+;")]
    public void ParseRefusesNonsense(string text) => Assert.Null(Shortcut.Parse(text));

    [Fact]
    public void Labels()
    {
        var s = Shortcut.Parse("ctrl+alt+shift+meta+j")!;
        Assert.Equal("⌃⌥⇧⌘J", s.Label("mac"));
        Assert.Equal("Win+Ctrl+Alt+Shift+J", s.Label("windows"));
        Assert.Equal("Super+Ctrl+Alt+Shift+J", s.Label("linux"));
        Assert.Equal("Super+Alt+J", Shortcut.Parse(JoinShortcut.DefaultLinux)!.Label("linux"));
        Assert.Equal("⌃⇧J", Shortcut.Parse(JoinShortcut.DefaultMac)!.Label("mac"));
    }

    [Fact]
    public void NormalizeFallsBackToTheDefault()
    {
        Assert.Equal("off", JoinShortcut.Normalize(" OFF "));
        Assert.Equal(JoinShortcut.Default, JoinShortcut.Normalize("garbage"));
        Assert.Equal(JoinShortcut.Default, JoinShortcut.Normalize(null));
        Assert.Equal("ctrl+shift+k", JoinShortcut.Normalize("shift+ctrl+K"));
    }

    [Fact]
    public void DefaultsAreValidOnTheirOwnSystem()
    {
        foreach (var os in new[] { "mac", "windows", "linux" }) Assert.True(JoinShortcut.Validate(JoinShortcut.DefaultFor(os), os).Ok, os);
    }

    [Fact]
    public void ValidateRules()
    {
        Assert.False(JoinShortcut.Validate("j", "linux").Ok);
        Assert.False(JoinShortcut.Validate("ctrl+j", "linux").Ok);       // one modifier
        Assert.True(JoinShortcut.Validate("ctrl+shift+9", "mac").Ok);
        Assert.Equal("Used by Ubuntu (terminal)", JoinShortcut.Validate("ctrl+alt+t", "linux").Message);
        Assert.Equal("Used by VoiceOver", JoinShortcut.Validate("ctrl+alt+j", "mac").Message);
        Assert.Contains("AltGr", JoinShortcut.Validate("ctrl+alt+q", "windows").Message);
        Assert.True(JoinShortcut.Validate("ctrl+alt+q", "linux").Ok);     // AltGr is a Windows matter
        Assert.True(JoinShortcut.Validate("ctrl+alt+shift+q", "linux").Ok);   // AltGr+Shift is a Windows matter too (see JoinShortcutFixTests)
        Assert.False(JoinShortcut.Validate("ctrl+shift+j", "windows").Ok);
    }

    static ReminderOutput Out(Action<ReminderOutput> f) { var o = new ReminderOutput(); f(o); return o; }
    static ReminderRow Row(string k) => new(k, k, "", "", "", null, null, "", false);

    [Fact]
    public void ShouldHoldAndTarget()
    {
        var on = new ReminderSettings { JoinShortcut = "alt+meta+j" };
        var off = on with { JoinShortcut = "off" };
        var none = new ReminderOutput();
        var notice = Out(o => o.Notice.Add(Row("n1")));
        var card = Out(o => { o.Full = new FullCard(new() { Row("c1"), Row("c2") }, 0, true); o.Notice.Add(Row("n1")); });
        var signal = Out(o => { o.Signal = BarSignal.Glow; o.SignalKeys = new() { "s1", "s2" }; });
        Assert.False(JoinShortcut.ShouldHold(on, none));
        Assert.True(JoinShortcut.ShouldHold(on, notice));
        Assert.True(JoinShortcut.ShouldHold(on, card));
        Assert.True(JoinShortcut.ShouldHold(on, signal));
        Assert.False(JoinShortcut.ShouldHold(off, card));
        Assert.Null(JoinShortcut.Target(none));
        Assert.Equal(new ShortcutTarget("n1", false), JoinShortcut.Target(notice));
        Assert.Equal(new ShortcutTarget("c1", true), JoinShortcut.Target(card));
        Assert.Equal(new ShortcutTarget("s1", false), JoinShortcut.Target(signal));
    }

    [Fact]
    public void LeaseSteps()
    {
        var l = new ShortcutLease();
        Assert.Equal(LeaseAction.None, l.Step(false, "a+b+j"));
        Assert.Equal("Register(a+b+j)", l.Step(true, "a+b+j").ToString()); l.Result(true);
        Assert.Equal(LeaseState.Held, l.State);
        Assert.Equal(LeaseAction.None, l.Step(true, "a+b+j"));
        Assert.Equal("Release, Register(a+b+k)", l.Step(true, "a+b+k").ToString()); l.Result(true);
        Assert.Equal("Release", l.Step(false, "a+b+k").ToString());
        Assert.Equal(LeaseState.Free, l.State);
    }

    [Fact]
    public void LeaseTakenStaysUntilTheReminderEndsOrTheShortcutChanges()
    {
        var l = new ShortcutLease();
        l.Step(true, "x"); l.Result(false);
        Assert.Equal("x", l.Taken); Assert.Null(l.Held);
        Assert.Equal(LeaseAction.None, l.Step(true, "x"));   // no retry
        Assert.Equal("x", l.Taken);
        Assert.Equal("Register(x2)", l.Step(true, "x2").ToString());
        l.Result(false);
        Assert.Equal(LeaseAction.None, l.Step(false, "x2"));  // the reminder ends: Free
        Assert.Equal(LeaseState.Free, l.State);
        Assert.Equal("Register(x2)", l.Step(true, "x2").ToString());
    }

    [Fact]
    public void SettingsFileKeepsTheShortcut()
    {
        using var s = new Scenario();
        Assert.Equal(JoinShortcut.Default, ReminderSettingsStore.Load(s.Ctx).JoinShortcut);
        ReminderSettingsStore.Save(s.Ctx, new ReminderSettings());
        Assert.DoesNotContain("joinShortcut", File.ReadAllText(ReminderSettingsStore.File(s.Ctx)));   // not chosen: not written
        ReminderSettingsStore.Save(s.Ctx, new ReminderSettings().WithShortcut("ctrl+shift+k"));
        Assert.Equal("ctrl+shift+k", ReminderSettingsStore.Load(s.Ctx).JoinShortcut);
        ReminderSettingsStore.Save(s.Ctx, new ReminderSettings().WithShortcut("off"));
        Assert.Equal("off", ReminderSettingsStore.Load(s.Ctx).JoinShortcut);
        File.WriteAllText(ReminderSettingsStore.File(s.Ctx), "{\"joinShortcut\": 5}");
        Assert.Equal(JoinShortcut.Default, ReminderSettingsStore.Load(s.Ctx).JoinShortcut);
        Assert.DoesNotContain("joinShortcut", new ReminderSettings().Summary);
    }
}

using System;
using System.IO;
using System.Threading;
using CalendarDesk.Windows;
using Xunit;

namespace CalendarDesk.Windows.Tests;

/// <summary>The date icon of the Calendar window: the weekday and day, the .ico, when midnight is, and the shortcut icon change.</summary>
public class DateIconTests
{
    static T OnSta<T>(Func<T> f)
    {
        T r = default!; Exception? err = null;
        var t = new Thread(() => { try { r = f(); } catch (Exception e) { err = e; } }); t.SetApartmentState(ApartmentState.STA); t.Start(); t.Join();
        if (err != null) throw err; return r;
    }

    [Fact] public void WeekdayAndDayInEnglishCapitals()
    {
        Assert.Equal(("THU", "3"), DateIcon.Parts(new DateTime(2026, 12, 3)));
        Assert.Equal(("SAT", "31"), DateIcon.Parts(new DateTime(2026, 10, 31)));
    }

    [Fact] public void IcoHoldsEverySizeAsPng()
    {
        var ico = OnSta(() => DateIcon.Ico(new DateTime(2026, 12, 3), dark: true));
        Assert.Equal(0, BitConverter.ToUInt16(ico, 0)); Assert.Equal(1, BitConverter.ToUInt16(ico, 2));
        Assert.Equal(DateIcon.Sizes.Length, BitConverter.ToUInt16(ico, 4));
        int offset = BitConverter.ToInt32(ico, 6 + 12);
        Assert.Equal(new byte[] { 0x89, 0x50, 0x4E, 0x47 }, ico[offset..(offset + 4)]);
    }

    [Fact] public void LightAndDarkAndEachDayLookDifferent()
    {
        var a = OnSta(() => DateIcon.Png(DateIcon.Render(new DateTime(2026, 12, 3), false, 64)));
        var b = OnSta(() => DateIcon.Png(DateIcon.Render(new DateTime(2026, 12, 3), true, 64)));
        var c = OnSta(() => DateIcon.Png(DateIcon.Render(new DateTime(2026, 12, 4), false, 64)));
        Assert.NotEqual(a, b); Assert.NotEqual(a, c);
    }

    [Fact] public void MidnightIsTheNextLocalMidnight()
    {
        var hanoi = TimeZoneInfo.FindSystemTimeZoneById("SE Asia Standard Time");
        var now = new DateTimeOffset(2026, 12, 3, 23, 59, 30, TimeSpan.FromHours(7));
        Assert.Equal(new DateTimeOffset(2026, 12, 4, 0, 0, 0, TimeSpan.FromHours(7)), DateIconService.NextMidnight(now, hanoi));
        Assert.Equal(new DateTimeOffset(2026, 12, 4, 0, 0, 0, TimeSpan.FromHours(7)), DateIconService.NextMidnight(new DateTimeOffset(2026, 12, 3, 0, 0, 0, TimeSpan.FromHours(7)), hanoi));
    }

    [Fact] public void MidnightAcrossAClockChangeIsStillMidnight()
    {
        var ny = TimeZoneInfo.FindSystemTimeZoneById("Eastern Standard Time");
        var noon = new DateTimeOffset(2026, 3, 8, 12, 0, 0, TimeSpan.FromHours(-4));   // the day the clocks go forward
        var m = DateIconService.NextMidnight(noon, ny);
        Assert.Equal(new DateTimeOffset(2026, 3, 9, 0, 0, 0, TimeSpan.FromHours(-4)), m);
        Assert.Equal(12, (m - noon).TotalHours);
        var before = new DateTimeOffset(2026, 3, 7, 12, 0, 0, TimeSpan.FromHours(-5));
        Assert.Equal(new DateTimeOffset(2026, 3, 8, 0, 0, 0, TimeSpan.FromHours(-5)), DateIconService.NextMidnight(before, ny));
    }

    [Fact] public void EachDayAndThemeHasItsOwnFileName()
    {
        Assert.Equal("date-2026-12-03-dark.ico", DateIconService.IconFileName(new DateTime(2026, 12, 3), true));
        Assert.NotEqual(DateIconService.IconFileName(new DateTime(2026, 12, 3), false), DateIconService.IconFileName(new DateTime(2026, 12, 4), false));
    }

    [Fact] public void ShortcutIconIsReplacedAndTheRestStays()
    {
        var dir = Path.Combine(Path.GetTempPath(), "cd-icon-test-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(dir);
        try
        {
            var lnk = Path.Combine(dir, "x.lnk");
            var shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell")!)!;
            dynamic sc = ((dynamic)shell).CreateShortcut(lnk); sc.TargetPath = Environment.GetFolderPath(Environment.SpecialFolder.System) + "\\notepad.exe"; sc.Arguments = "site launch ABC123"; sc.Save();
            var ico = Path.Combine(dir, "a.ico"); File.WriteAllBytes(ico, OnSta(() => DateIcon.Ico(new DateTime(2026, 12, 3), false)));
            WindowIcon.SetLinkIcon(lnk, ico);
            var r = WindowIcon.ReadLink(lnk);
            Assert.Equal(ico, r.Icon, ignoreCase: true); Assert.Equal("site launch ABC123", r.Args); Assert.EndsWith("notepad.exe", r.Target, StringComparison.OrdinalIgnoreCase);
        }
        finally { Directory.Delete(dir, true); }
    }
}

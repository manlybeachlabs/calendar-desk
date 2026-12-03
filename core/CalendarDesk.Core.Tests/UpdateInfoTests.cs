using CalendarDesk.Core;
using Xunit;

namespace CalendarDesk.Core.Tests;

/// <summary>"Check for Updates…" on Windows and Linux must say what is true: no repository, no self-update, a newer file from the releases page.</summary>
public class UpdateInfoTests
{
    [Theory]
    [InlineData(UpdateInfo.System.Linux, ".deb or .rpm")]
    [InlineData(UpdateInfo.System.Windows, ".msi")]
    public void SaysHowToUpdate(UpdateInfo.System system, string file)
    {
        var m = UpdateInfo.Message(system, "0.3.0");
        Assert.StartsWith("You have Calendar Desk 0.3.0.", m);
        Assert.Contains("does not update itself", m);
        Assert.Contains(file, m);
        Assert.Contains("releases page", m);
        Assert.Contains("your settings stay", m);
    }

    [Theory]
    [InlineData(UpdateInfo.System.Linux)]
    [InlineData(UpdateInfo.System.Windows)]
    public void MakesNoFalseClaims(UpdateInfo.System system)
    {
        var m = UpdateInfo.Message(system, "0.3.0").ToLowerInvariant();
        foreach (var word in new[] { "apt", "dnf", "automatic", "system update", "software updater", "repository" })
            Assert.DoesNotContain(word, m);
    }

    [Fact]
    public void OnlyTheRightFileForEachSystem()
    {
        Assert.DoesNotContain(".msi", UpdateInfo.HowToUpdate(UpdateInfo.System.Linux));
        Assert.DoesNotContain(".deb", UpdateInfo.HowToUpdate(UpdateInfo.System.Windows));
    }

    [Fact]
    public void OffersTheReleasesPage()
    {
        Assert.StartsWith("https://github.com/manlybeachlabs/calendar-desk/releases", UpdateInfo.ReleasesPage.AbsoluteString);
        Assert.Equal(BrandLinks.SettingsWhatsNew, UpdateInfo.ReleasesPage);
        Assert.Equal("Open Releases Page", UpdateInfo.OpenButton);
    }
}

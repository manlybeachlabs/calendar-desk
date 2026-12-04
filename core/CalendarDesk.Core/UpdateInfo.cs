namespace CalendarDesk.Core;

/// <summary>What "Check for Updates…" says on Windows and Linux. Neither app updates itself and neither has an update feed or a
/// package repository: a newer version is a newer file on the releases page. So the menu item does not look anything up; it says how
/// to update and offers the page. One place for the words, so both apps say the same.</summary>
public static class UpdateInfo
{
    public enum System { Windows, Linux }

    /// <summary>The label of the menu item and of the button in Settings &amp; More.</summary>
    public const string MenuItem = "Check for Updates…";
    public const string Title = "Updates";
    public const string OpenButton = "Open Releases Page";
    public const string CloseButton = "Close";

    /// <summary>The page with the newest files (the same link as "What's new" in Settings).</summary>
    public static Url ReleasesPage => BrandLinks.SettingsWhatsNew;

    /// <summary>What to do, in plain words.</summary>
    public static string HowToUpdate(System system) => system switch
    {
        System.Linux => "Calendar Desk does not update itself on Linux. To update, download the newer .deb or .rpm from the releases page and open it; your settings stay.",
        _ => "Calendar Desk does not update itself on Windows. To update, download the newer .msi from the releases page and open it; it installs over this version and your settings stay.",
    };

    /// <summary>The whole dialog text: the installed version, then how to update.</summary>
    public static string Message(System system, string installedVersion) =>
        $"You have Calendar Desk {installedVersion}.\n\n{HowToUpdate(system)}";
}

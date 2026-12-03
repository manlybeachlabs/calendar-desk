using System.Reflection;
using System.Windows.Forms;
using CalendarDesk.Core;

namespace CalendarDesk.Windows;

/// <summary>"Check for Updates…": Calendar Desk for Windows does not update itself, so this says how to update and offers the releases page.</summary>
public static class UpdateDialog
{
    public static string InstalledVersion => typeof(UpdateDialog).Assembly.GetName().Version?.ToString(3) ?? "";

    public static string Text => UpdateInfo.Message(UpdateInfo.System.Windows, InstalledVersion);

    public static void Show()
    {
        // TaskDialog is a common control of version 6: a WPF app has no visual styles unless it asks (without this, ShowDialog throws
        // and the menu item did nothing; seen on qwin1, 4 Dec)
        Application.EnableVisualStyles();
        var open = new TaskDialogButton(UpdateInfo.OpenButton);
        var close = TaskDialogButton.Close;
        var page = new TaskDialogPage
        {
            Caption = UpdateInfo.Title,
            Heading = "Calendar Desk " + InstalledVersion,
            Text = UpdateInfo.HowToUpdate(UpdateInfo.System.Windows),
            Buttons = { open, close },
            DefaultButton = open,
            AllowCancel = true,
        };
        if (TaskDialog.ShowDialog(page) == open) Pwa.OpenExternal(UpdateInfo.ReleasesPage);
    }
}

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using CalendarDesk.Core;
using HorizontalAlignment = System.Windows.HorizontalAlignment;

namespace CalendarDesk.Windows;

/// <summary>The facts and text of a problem report (docs/spec-report-problem.md). The text is built from the facts and the last 60 filtered log lines.</summary>
public static class ReportInfo
{
    /// <summary>The Welcome stage or the last setup failure, as the report names it. Set by the Welcome window; "finished" once the set-up is done.</summary>
    public static string? WelcomeStage { get; set; }

    static string Version => typeof(ReportInfo).Assembly.GetName().Version?.ToString(3) ?? "";
    public static string Build => Version.Replace(".", "");

    public static string Chip()
    {
        string name = "";
        try { name = Microsoft.Win32.Registry.GetValue(@"HKEY_LOCAL_MACHINE\HARDWARE\DESCRIPTION\System\CentralProcessor\0", "ProcessorNameString", "") as string ?? ""; }
        catch (Exception e) when (e is System.Security.SecurityException or IOException) { }
        return (name.Trim().Length > 0 ? name.Trim() : "unknown processor") + " (" + RuntimeInformation.OSArchitecture.ToString().ToLowerInvariant() + ")";
    }

    public static string Translated() => RuntimeInformation.ProcessArchitecture == Architecture.X64 && RuntimeInformation.OSArchitecture == Architecture.Arm64 ? "yes (x64 on Arm)" : "no";

    public static long FreeBytes()
    {
        try { return new DriveInfo(Path.GetPathRoot(Path.GetFullPath(Env.SettingsDir))!).AvailableFreeSpace; } catch (Exception e) when (e is IOException or ArgumentException or UnauthorizedAccessException) { return 0; }
    }

    static string Stage(AppModel? m) => m != null && m.SetUpDone ? "finished" : WelcomeStage ?? "Welcome not finished";

    public static ReportFacts Facts(AppModel? m) => new(Version, Build, "Windows " + Environment.OSVersion.Version, Chip(), Translated(), FreeBytes(), Stage(m), ProblemReport.FormatTime(DateTimeOffset.Now));

    public static string Home => Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);

    public static string Text(AppModel? m)
    {
        string log = "";
        try { var f = Path.Combine(Env.SettingsDir, "manly-calendar.log"); if (File.Exists(f)) log = File.ReadAllText(f); } catch (IOException) { }
        var known = m?.Events.Select(e => e.Title).Where(t => !string.IsNullOrEmpty(t)).Distinct().ToList();
        return ProblemReport.Text(Facts(m), ProblemReport.LastLines(log, Home, Environment.UserName, known));
    }
}

/// <summary>One way to send a report. The two kinds are chosen in <see cref="ReportSenders"/>, the only place that knows them.</summary>
public interface IReportSender
{
    string Label { get; }
    /// <summary>What the window says after the button: "Paste the details into the issue".</summary>
    string Done { get; }
    void Send(ReportFacts facts, string report);
}

public static class ReportSenders
{
    public static readonly IReportSender Primary = new EmailSender();
    public static readonly IReportSender Secondary = new GitHubIssueSender();

    /// <summary>NEXTCAL_REPORT_URL_OUT=&lt;file&gt;: the address that would open is written there instead (tests).</summary>
    public static void Open(string url)
    {
        if (Env.Get("NEXTCAL_REPORT_URL_OUT") is { } f) { try { File.WriteAllText(f, url + "\n"); } catch (IOException) { } return; }
        Pwa.OpenExternalRaw(url);
    }

    public static void Copy(string text)
    {
        try { System.Windows.Clipboard.SetText(text); } catch (Exception e) when (e is COMException or ExternalException or InvalidOperationException or System.Threading.ThreadStateException) { Env.Log("report: the clipboard was busy"); }
    }

    public static string ReportFile => Path.Combine(Path.GetTempPath(), "Calendar Desk report.txt");

    sealed class GitHubIssueSender : IReportSender
    {
        public string Label => "Open GitHub Issue…";
        public string Done => "Paste the details into the issue";
        public void Send(ReportFacts facts, string report) { Copy(report); Open(ProblemReport.IssueUrl(facts)); }
    }

    sealed class EmailSender : IReportSender
    {
        public string Label => "Email Report…";
        public string Done => "Attach the saved report to the email";
        public void Send(ReportFacts facts, string report)
        {
            var file = ReportFile;
            try { File.WriteAllText(file, report + "\n"); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Env.Log("report: could not save the report file"); }
            Copy(report);
            Open(ProblemReport.MailtoUrl(facts, SupportContact.Email, file));
            if (Env.Get("NEXTCAL_REPORT_URL_OUT") == null && File.Exists(file))
            {
                try { Process.Start(new ProcessStartInfo("explorer.exe") { UseShellExecute = false, ArgumentList = { "/select," + file } }); }
                catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { }
            }
        }
    }
}

/// <summary>Report a Problem: the report in a read-only text area, with Email Report…, Open GitHub Issue… and Copy. Nothing is sent by the app.</summary>
public sealed class ReportWindow : Window
{
    static ReportWindow? _instance;

    public static void ShowReport(AppModel? m, bool? dark = null)
    {
        if (_instance is { IsVisible: true } w) { w.Activate(); return; }
        _instance = new ReportWindow(m, dark) { Topmost = Env.Get("NEXTCAL_TOPMOST") == "1" };
        _instance.Show(); NativeMethods.ForceForeground(_instance);
    }

    ReportWindow(AppModel? m, bool? dark)
    {
        var p = Theme.Current(dark);
        var facts = ReportInfo.Facts(m);
        var report = ReportInfo.Text(m);
        Title = "Report a Problem"; Width = 600; Height = 640; MinWidth = 480; MinHeight = 420;
        WindowStartupLocation = WindowStartupLocation.CenterScreen; Background = Ui.Br(p.Window); FontFamily = Theme.Font;
        Icon = new BitmapImage(new Uri("pack://application:,,,/Assets/CalendarDesk.ico"));
        SourceInitialized += (_, _) => Ui.DarkTitleBar(this, p.Dark);

        var grid = new Grid { Margin = new Thickness(28, 24, 28, 22) };
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var head = new StackPanel();
        head.Children.Add(Ui.Text("Report a Problem", 22, p.Text, FontWeights.SemiBold, Theme.DisplayFont));
        var sub = Ui.Text("Check the details below. Nothing is sent until you choose to.", 13.5, p.Secondary); sub.Margin = new Thickness(0, 4, 0, 12); head.Children.Add(sub);
        grid.Children.Add(head);

        var box = new TextBox
        {
            Text = report, IsReadOnly = true, FontFamily = new FontFamily("Cascadia Mono, Consolas"), FontSize = 12, TextWrapping = TextWrapping.NoWrap,
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(10),
            Background = Ui.Br(p.Card), Foreground = Ui.Br(p.Text), BorderBrush = Ui.Br(p.Border), BorderThickness = new Thickness(1),
        };
        System.Windows.Automation.AutomationProperties.SetAutomationId(box, "report-text"); System.Windows.Automation.AutomationProperties.SetName(box, "Report");
        Grid.SetRow(box, 1); grid.Children.Add(box);

        var bottom = new StackPanel { Margin = new Thickness(0, 14, 0, 0) };
        var status = Ui.Text("", 12.5, p.Secondary); status.Margin = new Thickness(0, 0, 0, 8); status.MinHeight = 18;
        System.Windows.Automation.AutomationProperties.SetAutomationId(status, "report-status");
        var buttons = new StackPanel { Orientation = System.Windows.Controls.Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Left };
        void Add(UIElement b) { if (b is FrameworkElement f) f.Margin = new Thickness(0, 0, 10, 0); buttons.Children.Add(b); }
        var pad = new Thickness(20, 8, 20, 9);
        Add(Ui.Btn(ReportSenders.Primary.Label, Colors.White, p.Accent, p.Accent with { A = 225 }, () => { ReportSenders.Primary.Send(facts, report); status.Text = ReportSenders.Primary.Done; }, 13.5, null, null, 100, pad));
        Add(Ui.Btn(ReportSenders.Secondary.Label, p.Text, p.Button, p.Hover, () => { ReportSenders.Secondary.Send(facts, report); status.Text = ReportSenders.Secondary.Done; }, 13.5, null, null, 100, pad));
        Add(Ui.Btn("Copy", p.Text, p.Button, p.Hover, () => { ReportSenders.Copy(report); status.Text = "Copied"; }, 13.5, null, null, 100, pad));
        bottom.Children.Add(status); bottom.Children.Add(buttons);
        Grid.SetRow(bottom, 2); grid.Children.Add(bottom);
        Content = grid;
    }
}

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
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

    /// <summary>The setup step that failed (an id of <see cref="ProblemReport.Steps"/>), or null. Set by the Welcome window.</summary>
    public static string? Step { get; set; }

    static string Stage(AppModel? m) => m != null && m.SetUpDone ? "finished" : WelcomeStage ?? "Welcome not finished";

    public static ReportFacts Facts(AppModel? m) => new(Version, Build, "Windows " + Environment.OSVersion.Version, Chip(), Translated(), FreeBytes(), Stage(m), ProblemReport.FormatTime(DateTimeOffset.Now));

    public static ReportMeta Meta(AppModel? m) => new("windows", Environment.OSVersion.Version.ToString(), RuntimeInformation.OSArchitecture.ToString().ToLowerInvariant(), Translated() != "no", m != null && m.SetUpDone ? null : Step);

    [DllImport("secur32.dll", CharSet = CharSet.Unicode)] static extern bool GetUserNameEx(int format, System.Text.StringBuilder name, ref uint size);

    /// <summary>The person's full name as Windows has it (the display name), or "".</summary>
    public static string FullName()
    {
        try { var sb = new System.Text.StringBuilder(256); uint n = 256; return GetUserNameEx(3 /* NameDisplay */, sb, ref n) ? sb.ToString() : ""; }
        catch (Exception e) when (e is DllNotFoundException or EntryPointNotFoundException) { return ""; }
    }

    public static string Home => Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);

    public static IReadOnlyList<string> Lines(AppModel? m)
    {
        string log = "";
        try { var f = Path.Combine(Env.SettingsDir, "manly-calendar.log"); if (File.Exists(f)) log = File.ReadAllText(f); } catch (IOException) { }
        var known = (m?.Events.Select(e => e.Title) ?? Enumerable.Empty<string>()).Append(FullName()).Where(t => !string.IsNullOrEmpty(t)).Distinct().ToList();
        return ProblemReport.LastLines(log, Home, Environment.UserName, known);
    }

    public static string Text(AppModel? m) => ProblemReport.Text(Facts(m), Lines(m));

    public static ReportRequest Request(AppModel? m, string note = "", string email = "")
    {
        var facts = Facts(m);
        var lines = Lines(m);
        return new ReportRequest(facts, Meta(m), lines, ProblemReport.Text(facts, lines), note, email);
    }
}

/// <summary>One way to send a report. The kinds are chosen in <see cref="ReportSenders"/>, the only place that knows them, so another way can replace one later.</summary>
public interface IReportSender
{
    string Label { get; }
    /// <summary>Sends (opens) the report and says what happened, in words for the window.</summary>
    Task<string> Send(ReportRequest request);
}

public static class ReportSenders
{
    public static readonly IReportSender Primary = new ServiceSender();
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

    sealed class GitHubIssueSender : IReportSender
    {
        public string Label => "Open GitHub Issue…";
        public Task<string> Send(ReportRequest r) { Copy(r.Report); Open(ProblemReport.IssueUrl(r.Facts)); return Task.FromResult("Paste the details into the issue"); }
    }

    /// <summary>Posts the shown report to the report service (NEXTCAL_REPORT_URL overrides the address).</summary>
    sealed class ServiceSender : IReportSender
    {
        public string Label => "Send Report";
        public async Task<string> Send(ReportRequest r) => (await ReportService.SendAsync(r, Env.Get("NEXTCAL_REPORT_URL")).ConfigureAwait(true)).Text;
    }
}

/// <summary>Report a Problem: the report in a read-only text area, an optional note and email, and Send Report, Open GitHub Issue… and Copy. Nothing is sent until the person presses Send Report.</summary>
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
        var shown = ReportInfo.Request(m);   // exactly what is shown is what is sent: the facts and log are read once, now
        var report = shown.Report;
        ReportRequest request(string n, string e) => shown with { Note = n, Email = e };
        Title = "Report a Problem"; Width = 600; Height = 720; MinWidth = 480; MinHeight = 520;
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
        TextBox Field(string label, string id, bool multi)
        {
            bottom.Children.Add(Ui.Text(label, 12.5, p.Secondary));
            var t = new TextBox { Padding = new Thickness(8, 5, 8, 6), FontSize = 13, Margin = new Thickness(0, 3, 0, 9), Background = Ui.Br(p.Card), Foreground = Ui.Br(p.Text), BorderBrush = Ui.Br(p.Border), CaretBrush = Ui.Br(p.Text), MaxLength = 4000 };
            if (multi) { t.AcceptsReturn = true; t.TextWrapping = TextWrapping.Wrap; t.MinLines = 2; t.MaxLines = 3; t.VerticalScrollBarVisibility = ScrollBarVisibility.Auto; }
            System.Windows.Automation.AutomationProperties.SetAutomationId(t, id); System.Windows.Automation.AutomationProperties.SetName(t, label);
            bottom.Children.Add(t); return t;
        }
        var note = Field("What happened? (optional)", "report-note", true);
        var email = Field("Your email, if you'd like an answer (optional)", "report-email", false);
        var status = Ui.Text("", 12.5, p.Secondary); status.Margin = new Thickness(0, 0, 0, 8); status.MinHeight = 18;
        System.Windows.Automation.AutomationProperties.SetAutomationId(status, "report-status");
        bottom.Children.Add(status);
        bool sending = false;
        async void Send(IReportSender sender)
        {
            if (sending) return;
            if (!ReportService.EmailLooksOk(email.Text)) { status.Text = "Check the email address: it needs an @."; return; }
            sending = true; status.Text = "Sending…";
            try { status.Text = await sender.Send(request(note.Text, email.Text)); } finally { sending = false; }
        }
        // one row at the bottom, right-aligned, one height and one corner style: the quiet buttons, then the main one
        var buttons = new StackPanel { Orientation = System.Windows.Controls.Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        var pad = new Thickness(20, 8, 20, 9);
        var copy = Ui.Btn("Copy", p.Text, p.Button, p.Hover, () => { ReportSenders.Copy(report); status.Text = "Copied"; }, 13.5, null, null, 100, pad);
        var issue = Ui.Btn(ReportSenders.Secondary.Label, p.Text, p.Button, p.Hover, () => Send(ReportSenders.Secondary), 13.5, null, null, 100, pad);
        var send = Ui.Btn(ReportSenders.Primary.Label, Colors.White, p.Accent, p.Accent with { A = 225 }, () => Send(ReportSenders.Primary), 13.5, null, null, 100, pad);
        send.IsDefault = true;   // Enter sends (not inside the note: it takes Enter for a new line)
        copy.Margin = new Thickness(0, 0, 10, 0); issue.Margin = new Thickness(0, 0, 10, 0);
        buttons.Children.Add(copy); buttons.Children.Add(issue); buttons.Children.Add(send);
        bottom.Children.Add(buttons);
        Grid.SetRow(bottom, 2); grid.Children.Add(bottom);
        PreviewKeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape) { e.Handled = true; Close(); } };
        Content = grid;
    }
}

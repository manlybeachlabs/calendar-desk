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

/// <summary>What Windows hands over when the report form opens (docs/spec-report-form.md section 2). Nothing here is sent before Send.</summary>
public static class ReportInfo
{
    /// <summary>The setup step that failed in this run (set by the Welcome window), or null.</summary>
    public static SetupFailureInfo? Failure { get; set; }

    public static string Version => typeof(ReportInfo).Assembly.GetName().Version?.ToString(3) ?? "0.0.0";
    public static string Build => Version.Replace(".", "");

    public static string Home => Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    public static string LogFile => Path.Combine(Env.SettingsDir, "manly-calendar.log");
    public static string SetupLogFile => Path.Combine(Env.SettingsDir, "setup.log");

    public static string Arch => RuntimeInformation.OSArchitecture == Architecture.Arm64 ? "arm64" : RuntimeInformation.OSArchitecture == Architecture.X64 ? "x64" : RuntimeInformation.OSArchitecture.ToString().ToLowerInvariant();

    public static string ProcessorName()
    {
        string name = "";
        try { name = Microsoft.Win32.Registry.GetValue(@"HKEY_LOCAL_MACHINE\HARDWARE\DESCRIPTION\System\CentralProcessor\0", "ProcessorNameString", "") as string ?? ""; }
        catch (Exception e) when (e is System.Security.SecurityException or IOException) { }
        return name.Trim().Length > 0 ? name.Trim() : "unknown processor";
    }

    /// <summary>An x64 process on an Arm machine.</summary>
    public static bool Translated() => RuntimeInformation.ProcessArchitecture == Architecture.X64 && RuntimeInformation.OSArchitecture == Architecture.Arm64;

    /// <summary>Free space of the home volume in GB (bytes / 10^9), one decimal; null when unknown.</summary>
    public static double? FreeGb()
    {
        try { return Math.Round(new DriveInfo(Path.GetPathRoot(Path.GetFullPath(Home))!).AvailableFreeSpace / 1e9, 1, MidpointRounding.AwayFromZero); }
        catch (Exception e) when (e is IOException or ArgumentException or UnauthorizedAccessException) { return null; }
    }

    [DllImport("secur32.dll", CharSet = CharSet.Unicode)] static extern bool GetUserNameEx(int format, System.Text.StringBuilder name, ref uint size);

    /// <summary>The person's full name as Windows has it (the display name), or "".</summary>
    public static string FullName()
    {
        try { var sb = new System.Text.StringBuilder(256); uint n = 256; return GetUserNameEx(3 /* NameDisplay */, sb, ref n) ? sb.ToString() : ""; }
        catch (Exception e) when (e is DllNotFoundException or EntryPointNotFoundException) { return ""; }
    }

    static string? Read(string file) { try { return File.Exists(file) ? File.ReadAllText(file) : null; } catch (IOException) { return null; } }

    public static ScrubLiterals Literals(IEnumerable<string>? titles) => new(titles?.Where(t => !string.IsNullOrEmpty(t)).Distinct().ToList(), FullName(), Environment.MachineName, Environment.UserName);

    /// <summary>The version the tool prints ("firefoxpwa 2.12.0"), or "not installed".</summary>
    static string WebTool(AppModel? m)
    {
        var bin = m?.Pwa.BinaryPath(); if (bin == null) return "not installed";
        try { var (st, o) = Pwa.Run(bin, new[] { "--version" }, timeoutMs: 5000); var l = o.Split('\n', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault()?.Trim(); return st == 0 && !string.IsNullOrEmpty(l) ? l : "installed"; }
        catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException or IOException) { return "installed"; }
    }

    static string Engine(AppModel? m)
    {
        try
        {
            var runtime = m == null ? null : Path.Combine(m.Pwa.BaseDir(), "runtime");
            var exe = runtime != null && Directory.Exists(runtime) ? Directory.EnumerateFiles(runtime, "firefox.exe", SearchOption.AllDirectories).FirstOrDefault() : null;
            if (exe == null) return "not installed";
            var v = FileVersionInfo.GetVersionInfo(exe).ProductVersion;
            return string.IsNullOrEmpty(v) ? "Firefox" : "Firefox " + v;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return "not installed"; }
    }

    /// <summary>Reads the facts, the failed step and the logs once. Slow parts run a tool: call it off the UI thread. <paramref name="titles"/> are the meeting titles the app holds.</summary>
    /// <summary>This run started after an unexpected quit: every form of the run lists it (spec section 5).</summary>
    public static bool CrashFoundAtStart;

    public static (ReportInputs Inputs, DetectInfo Detect) Collect(string trigger, AppModel? m, IEnumerable<string>? titles, bool setUpDone, bool crashed = false)
    {
        var fail = Failure;
        var webTool = WebTool(m); var engine = Engine(m);
        var feedback = trigger == "feedback";
        var inputs = new ReportInputs(trigger, Version, Build, "windows", Environment.OSVersion.Version.ToString(3), Arch, Translated(), FreeGb(),
            "Windows " + Environment.OSVersion.Version.ToString(3), ProcessorName(),
            fail != null && trigger == "error" ? "setup" : setUpDone ? "running" : "welcome", fail != null ? ReportForm.StepName(ProblemReport.IsStep(fail.Step) ? fail.Step : "unknown") : "none",
            fail != null ? ProblemReport.Step(fail.Step).Line : setUpDone ? "finished" : "welcome", webTool, engine,
            Read(SetupLogFile), Read(LogFile), Literals(titles));
        return (inputs, new DetectInfo(feedback ? null : fail, crashed || CrashFoundAtStart, engine == "not installed" || webTool == "not installed"));
    }

    public static ReportForm Form(string trigger, AppModel? m, IEnumerable<string>? titles, bool setUpDone, bool crashed = false)
    {
        var (i, d) = Collect(trigger, m, titles, setUpDone, crashed);
        return ReportForm.Build(i, d);
    }

    /// <summary>The address for Send Feedback…'s GitHub choice: needs only the app and system lines.</summary>
    public static string FeedbackUrl() => ReportForm.FeedbackUrl(new[] { $"App: Calendar Desk {Version} (build {Build})", "System: Windows " + Environment.OSVersion.Version.ToString(3) });
}

public static class ReportSenders
{
    /// <summary>NEXTCAL_REPORT_URL_OUT=&lt;file&gt;: the address that would open is written there instead (tests).</summary>
    public static void Open(string url)
    {
        if (Env.Get("NEXTCAL_REPORT_URL_OUT") is { } f) { try { File.AppendAllText(f, url + "\n"); } catch (IOException) { } return; }
        Pwa.OpenExternalRaw(url);
    }

    public static void Copy(string text)
    {
        try { System.Windows.Clipboard.SetText(text); } catch (Exception e) when (e is COMException or ExternalException or InvalidOperationException or System.Threading.ThreadStateException) { Env.Log("report: the clipboard was busy"); }
    }

    /// <summary>NEXTCAL_REPORT_URL (a test server) or the real address.</summary>
    public static string? ServiceUrl => Env.Get("NEXTCAL_REPORT_URL");
}

/// <summary>Report a Problem and Send Feedback: the form, the file viewer, the feedback chooser and the question after a crash. Nothing is sent until the person presses Send.</summary>
public sealed class ReportWindow : Window
{
    static ReportWindow? _instance;
    static Window? _small, _crash;   // the crash question has a slot of its own: an open chooser never makes it get lost

    /// <summary>Opens the form with this trigger (error | menu | after-crash | feedback). The facts are read once, now (off the UI thread): what is shown is what is sent.</summary>
    public static void ShowReport(AppModel? m, bool? dark = null, string trigger = "menu")
    {
        if (_instance is { IsVisible: true } w) { if (w._f.IsFeedback == (trigger == "feedback")) { w.Activate(); return; } w.Close(); }   // the other kind of form: it is replaced
        var titles = m?.Events.Select(e => e.Title).ToList();
        bool done = m != null && m.SetUpDone;
        var crashed = trigger == "after-crash";
        Task.Run(() => ReportInfo.Form(trigger, m, titles, done, crashed)).ContinueWith(t =>
        {
            if (t.IsFaulted) { Env.Log("report: could not read the facts: " + t.Exception!.GetBaseException().GetType().Name); return; }
            System.Windows.Application.Current.Dispatcher.Invoke(() =>
            {
                if (_instance is { IsVisible: true } w2) { if (w2._f.IsFeedback == t.Result.IsFeedback) { w2.Activate(); return; } w2.Close(); }
                _instance = new ReportWindow(new ReportSession(t.Result, ReportSenders.ServiceUrl), dark) { Topmost = Env.Get("NEXTCAL_TOPMOST") == "1" };
                _instance.Show(); NativeMethods.ForceForeground(_instance);
            });
        });
    }

    public static void ShowFeedback(AppModel? m, bool? dark = null) => ShowReport(m, dark, "feedback");

    /// <summary>Send Feedback…: the chooser. A GitHub issue is recommended; Send a message opens the form in feedback mode.</summary>
    public static void ShowFeedbackChooser(AppModel? m, bool? dark = null)
    {
        if (_small is { IsVisible: true } s) { s.Activate(); return; }
        var p = Theme.Current(dark);
        var w = SmallWindow("Send Feedback", p, dark);
        var col = new StackPanel { Margin = new Thickness(26, 22, 26, 22) };
        col.Children.Add(Ui.Text("Send Feedback", 20, p.Text, FontWeights.SemiBold, Theme.DisplayFont));
        var sub = Ui.Text("How would you like to tell us?", 13.5, p.Secondary); sub.Margin = new Thickness(0, 4, 0, 14); col.Children.Add(sub);
        Button B(string text, bool main, string id, Action a)
        {
            var b = main ? Ui.Btn(text, Colors.White, p.Accent, p.Accent with { A = 225 }, a, 13.5, null, null, 10, new Thickness(18, 8, 18, 9))
                         : Ui.Btn(text, p.Text, p.Button, p.Hover, a, 13.5, null, null, 10, new Thickness(18, 8, 18, 9));
            b.Margin = new Thickness(0, 0, 0, 8); b.HorizontalAlignment = HorizontalAlignment.Stretch;
            System.Windows.Automation.AutomationProperties.SetAutomationId(b, id); return b;
        }
        col.Children.Add(B("Open a GitHub issue (recommended)", true, "feedback-github", () => { w.Close(); ReportSenders.Open(ReportInfo.FeedbackUrl()); }));
        col.Children.Add(B("Send a message", false, "feedback-message", () => { w.Close(); ShowFeedback(m, dark); }));
        col.Children.Add(B("Cancel", false, "feedback-cancel", () => w.Close()));
        w.Content = col; Show(w);
    }

    /// <summary>After a crash: "Calendar Desk quit unexpectedly last time. Send a report?" with Not Now and Review Report….</summary>
    public static void ShowCrashPrompt(AppModel? m, bool? dark = null)
    {
        if (_crash is { IsVisible: true } s) { s.Activate(); return; }
        var p = Theme.Current(dark);
        var w = SmallWindow("Calendar Desk", p, dark);
        var col = new StackPanel { Margin = new Thickness(26, 22, 26, 22) };
        col.Children.Add(Ui.Text("Calendar Desk quit unexpectedly last time. Send a report?", 16, p.Text, FontWeights.SemiBold, Theme.DisplayFont));
        var row = new StackPanel { Orientation = System.Windows.Controls.Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 18, 0, 0) };
        var notNow = Ui.Btn("Not Now", p.Text, p.Button, p.Hover, () => w.Close(), 13.5, null, null, 10, new Thickness(18, 8, 18, 9)); notNow.Margin = new Thickness(0, 0, 10, 0);
        var review = Ui.Btn("Review Report…", Colors.White, p.Accent, p.Accent with { A = 225 }, () => { w.Close(); ShowReport(m, dark, "after-crash"); }, 13.5, null, null, 10, new Thickness(18, 8, 18, 9));
        System.Windows.Automation.AutomationProperties.SetAutomationId(notNow, "crash-not-now"); System.Windows.Automation.AutomationProperties.SetAutomationId(review, "crash-review");
        row.Children.Add(notNow); row.Children.Add(review); col.Children.Add(row);
        w.Content = col; _crash = w; w.Show(); NativeMethods.ForceForeground(w);
    }

    static Window SmallWindow(string title, Theme.Palette p, bool? dark)
    {
        var w = new Window
        {
            Title = title, Width = 440, SizeToContent = SizeToContent.Height, ResizeMode = ResizeMode.NoResize, WindowStartupLocation = WindowStartupLocation.CenterScreen,
            Background = Ui.Br(p.Window), FontFamily = Theme.Font, Topmost = Env.Get("NEXTCAL_TOPMOST") == "1",
            Icon = new BitmapImage(new Uri("pack://application:,,,/Assets/CalendarDesk.ico")),
        };
        w.SourceInitialized += (_, _) => Ui.DarkTitleBar(w, p.Dark);
        w.PreviewKeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape) { e.Handled = true; w.Close(); } };
        return w;
    }

    static void Show(Window w) { _small = w; w.Show(); NativeMethods.ForceForeground(w); }

    // ---------------------------------------------------------------- the form

    readonly ReportSession _s;
    readonly ReportForm _f;
    readonly Theme.Palette _p;
    readonly TextBlock _status;
    readonly TextBox _note, _email;
    readonly StackPanel _buttonsRight = new() { Orientation = System.Windows.Controls.Orientation.Horizontal };
    readonly Button _copyId;

    ReportWindow(ReportSession session, bool? dark)
    {
        _s = session; _f = session.Form; _p = Theme.Current(dark); var p = _p;
        // fits its content like the Mac form (no empty area above the buttons); a long form stops at the limit and scrolls
        Title = _s.Title; Width = 640; SizeToContent = SizeToContent.Height; MaxHeight = ReportSession.FormHeightLimit(SystemParameters.WorkArea.Height); MinWidth = 520; MinHeight = 360;
        WindowStartupLocation = WindowStartupLocation.CenterScreen; Background = Ui.Br(p.Window); FontFamily = Theme.Font;
        Icon = new BitmapImage(new Uri("pack://application:,,,/Assets/CalendarDesk.ico"));
        SourceInitialized += (_, _) => Ui.DarkTitleBar(this, p.Dark);
        void Auto(UIElement e, string id, string name) { System.Windows.Automation.AutomationProperties.SetAutomationId(e, id); System.Windows.Automation.AutomationProperties.SetName(e, name); }

        var grid = new Grid { Margin = new Thickness(26, 22, 26, 20) };
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var head = new StackPanel();
        head.Children.Add(Ui.Text(_s.Title, 22, p.Text, FontWeights.SemiBold, Theme.DisplayFont));
        var notice = Ui.Text(ReportSession.Notice, 13, p.Secondary); notice.Margin = new Thickness(0, 4, 0, 10); Auto(notice, "report-notice", "Notice"); head.Children.Add(notice);
        grid.Children.Add(head);

        var body = new StackPanel { Margin = new Thickness(0, 0, 8, 0) };
        TextBlock Label(string t) { var l = Ui.Text(t, 12.5, p.Secondary, FontWeights.SemiBold); l.Margin = new Thickness(0, 10, 0, 4); return l; }
        TextBox Field(bool multi, string id, string name)
        {
            var t = new TextBox { Padding = new Thickness(8, 5, 8, 6), FontSize = 13, Background = Ui.Br(p.Card), Foreground = Ui.Br(p.Text), BorderBrush = Ui.Br(p.Border), CaretBrush = Ui.Br(p.Text), MaxLength = ReportForm.MaxNote };
            if (multi) { t.AcceptsReturn = true; t.TextWrapping = TextWrapping.Wrap; t.MinLines = 4; t.MaxLines = 6; t.VerticalScrollBarVisibility = ScrollBarVisibility.Auto; }
            Auto(t, id, name); return t;
        }

        if (!_f.IsFeedback)
        {
            body.Children.Add(Label("What we noticed"));
            if (_f.Issues.Count == 0) body.Children.Add(Ui.Text(ReportSession.NoIssues, 13, p.Text));
            int n = 0;
            foreach (var issue in _f.Issues)
            {
                var row = new Grid { Margin = new Thickness(0, 2, 0, 2) };
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) }); row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                var title = Ui.Text(issue.Title, 13, p.Text); title.VerticalAlignment = VerticalAlignment.Center; title.Margin = new Thickness(0, 0, 12, 0); row.Children.Add(title);
                var choice = new StackPanel { Orientation = System.Windows.Controls.Orientation.Horizontal }; Grid.SetColumn(choice, 1);
                foreach (var (text, a) in new[] { ("Yes", Answer.Yes), ("No", Answer.No), ("Not sure", Answer.NotSure) })
                {
                    var rb = new RadioButton { Content = text, GroupName = "issue" + n, IsChecked = issue.Answer == a, Foreground = Ui.Br(p.Text), FontSize = 13, Margin = new Thickness(10, 0, 0, 0), VerticalContentAlignment = VerticalAlignment.Center };
                    var ans = a; rb.Checked += (_, _) => issue.Answer = ans; Auto(rb, $"issue-{n}-{text.Replace(' ', '-').ToLowerInvariant()}", issue.Title + ": " + text);
                    choice.Children.Add(rb);
                }
                row.Children.Add(choice); body.Children.Add(row); n++;
            }
        }
        body.Children.Add(Label(_s.MessageLabel + (_f.IsFeedback ? "" : " (optional)")));
        _note = Field(true, "report-note", _s.MessageLabel); _note.TextChanged += (_, _) => { _f.Note = _note.Text; Update(); }; body.Children.Add(_note);
        body.Children.Add(Label("Your email (optional)"));
        _email = Field(false, "report-email", "Your email"); _email.MaxLength = 254; _email.TextChanged += (_, _) => _f.Email = _email.Text; body.Children.Add(_email);
        var emailNote = Ui.Text(ReportSession.EmailNote, 11.5, p.Secondary); emailNote.Margin = new Thickness(0, 3, 0, 0); body.Children.Add(emailNote);

        body.Children.Add(Label("Files we'll send"));
        foreach (var file in _f.Files)
        {
            var row = new Grid { Margin = new Thickness(0, 3, 0, 3) };
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) }); row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var left = new StackPanel();
            var line1 = new StackPanel { Orientation = System.Windows.Controls.Orientation.Horizontal };
            var cb = new CheckBox { IsChecked = file.Included, Content = file.Name, Foreground = Ui.Br(p.Text), FontSize = 13, FontWeight = FontWeights.SemiBold, VerticalContentAlignment = VerticalAlignment.Center };
            cb.Checked += (_, _) => file.Included = true; cb.Unchecked += (_, _) => file.Included = false; Auto(cb, "file-" + file.Name, file.Name);
            line1.Children.Add(cb);
            var size = Ui.Text(file.SizeText, 12.5, p.Secondary); size.Margin = new Thickness(10, 0, 0, 0); size.VerticalAlignment = VerticalAlignment.Center; Auto(size, "size-" + file.Name, "Size of " + file.Name); line1.Children.Add(size);
            left.Children.Add(line1);
            var removed = Ui.Text(file.RemovedLine, 12, p.Secondary); removed.Margin = new Thickness(22, 1, 0, 0); Auto(removed, "removed-" + file.Name, "Removed from " + file.Name); left.Children.Add(removed);
            row.Children.Add(left);
            var view = Ui.Btn("View", p.Text, p.Button, p.Hover, () => ShowFile(file), 12.5, null, null, 8, new Thickness(12, 4, 12, 5)); Grid.SetColumn(view, 1); view.VerticalAlignment = VerticalAlignment.Center; Auto(view, "view-" + file.Name, "View " + file.Name);
            row.Children.Add(view); body.Children.Add(row);
        }
        var scroll = new ScrollViewer { Content = body, VerticalScrollBarVisibility = ScrollBarVisibility.Auto }; Grid.SetRow(scroll, 1); grid.Children.Add(scroll);

        var bottom = new StackPanel { Margin = new Thickness(0, 12, 0, 0) };
        var statusRow = new StackPanel { Orientation = System.Windows.Controls.Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 10), MinHeight = 24 };
        _status = Ui.Text("", 12.5, p.Secondary); _status.VerticalAlignment = VerticalAlignment.Center; Auto(_status, "report-status", "Status"); statusRow.Children.Add(_status);
        _copyId = Ui.Btn("Copy", p.Text, p.Button, p.Hover, () => { if (_s.ReportId != null) { ReportSenders.Copy(_s.ReportId); } }, 11.5, null, null, 7, new Thickness(9, 2, 9, 3));
        _copyId.Margin = new Thickness(10, 0, 0, 0); _copyId.Visibility = Visibility.Collapsed; Auto(_copyId, "report-copy-id", "Copy report number"); statusRow.Children.Add(_copyId);
        bottom.Children.Add(statusRow);

        var buttons = new Grid();
        buttons.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) }); buttons.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var quiet = new StackPanel { Orientation = System.Windows.Controls.Orientation.Horizontal };
        var pad = new Thickness(18, 8, 18, 9);
        var copy = Ui.Btn("Copy", p.Text, p.Button, p.Hover, () => { _f.Note = _note.Text; ReportSenders.Copy(_f.ReportText()); _s.Copied(); }, 13.5, null, null, 10, pad); copy.Margin = new Thickness(0, 0, 10, 0); Auto(copy, "report-copy", "Copy");
        var gh = Ui.Btn("Open GitHub Issue…", p.Text, p.Button, p.Hover, () => { _f.Note = _note.Text; ReportSenders.Copy(_f.ReportText()); ReportSenders.Open(_f.IssueUrl()); _s.CopiedForIssue(); }, 13.5, null, null, 10, pad); Auto(gh, "report-github", "Open GitHub Issue");
        quiet.Children.Add(copy); quiet.Children.Add(gh); buttons.Children.Add(quiet);
        Grid.SetColumn(_buttonsRight, 1); buttons.Children.Add(_buttonsRight);
        bottom.Children.Add(buttons);
        Grid.SetRow(bottom, 2); grid.Children.Add(bottom);

        _s.Changed += Update;
        PreviewKeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape) { e.Handled = true; Close(); } };
        Closed += (_, _) => _s.Close();
        Content = grid; Update();
    }

    async void Send()
    {
        _f.Note = _note.Text; _f.Email = _email.Text;
        try { await _s.SendAsync(); } catch (Exception e) { Env.Log("report: " + e.GetType().Name); }
    }

    void Update()
    {
        _status.Text = _s.Status;
        _copyId.Visibility = _s.Sent ? Visibility.Visible : Visibility.Collapsed;
        _buttonsRight.Children.Clear();
        var b = Ui.Btn(_s.SendLabel, Colors.White, _p.Accent, _p.Accent with { A = 225 }, Send, 13.5, null, null, 10, new Thickness(22, 8, 22, 9));
        b.IsEnabled = _s.CanPressSend; b.Opacity = b.IsEnabled ? 1 : 0.45; b.IsDefault = b.IsEnabled;
        System.Windows.Automation.AutomationProperties.SetAutomationId(b, "report-send"); System.Windows.Automation.AutomationProperties.SetName(b, _s.SendLabel);
        _buttonsRight.Children.Add(b);
    }

    /// <summary>View: the file's text (the text that is sent), read-only and selectable, monospaced, in a window of its own.</summary>
    void ShowFile(ReportFile file)
    {
        var p = _p;
        var w = new Window { Title = file.Name, Width = 720, Height = 520, Owner = this, WindowStartupLocation = WindowStartupLocation.CenterOwner, Background = Ui.Br(p.Window), FontFamily = Theme.Font };
        w.SourceInitialized += (_, _) => Ui.DarkTitleBar(w, p.Dark);
        var box = new TextBox
        {
            Text = file.Text, IsReadOnly = true, FontFamily = new FontFamily("Cascadia Mono, Consolas"), FontSize = 12, TextWrapping = TextWrapping.NoWrap,
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(10),
            Background = Ui.Br(p.Card), Foreground = Ui.Br(p.Text), BorderBrush = Ui.Br(p.Border), BorderThickness = new Thickness(1), Margin = new Thickness(14),
        };
        System.Windows.Automation.AutomationProperties.SetAutomationId(box, "file-text"); System.Windows.Automation.AutomationProperties.SetName(box, file.Name);
        w.PreviewKeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape) { e.Handled = true; w.Close(); } };
        w.Content = box; w.Show();
    }
}

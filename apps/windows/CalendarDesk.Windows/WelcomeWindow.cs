using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using CalendarDesk.Core;
using Color = System.Windows.Media.Color;
using HorizontalAlignment = System.Windows.HorizontalAlignment;
using Orientation = System.Windows.Controls.Orientation;

namespace CalendarDesk.Windows;

/// <summary>Welcome: checks that firefoxpwa and Firefox are there (installs what is missing), then Sign In to Google in the Calendar window.
/// One screen, one button.</summary>
public sealed class WelcomeWindow : Window
{
    public enum Stage { Install, Installing, InstallFailed, SignInFailed, SignIn, Preparing, Watching, StillWaiting, Done }

    readonly AppModel _m;
    readonly bool _forceSignIn;
    readonly DispatcherTimer _watch = new() { Interval = TimeSpan.FromSeconds(2) };
    readonly StringBuilder _details = new();
    Stage _stage;
    string? _failure;
    SetupFailure? _setupFailure;
    double _progress;
    string? _statusLine;
    DateTime _watchStart;
    string? _staleCookie;
    static WelcomeWindow? _instance;

    public static void ShowWelcome(AppModel m, bool forceSignIn = false, bool? dark = null, Stage? stage = null)
    {
        if (_instance is { IsVisible: true } w) { w.Activate(); return; }
        _instance = new WelcomeWindow(m, forceSignIn, dark, stage) { Topmost = Env.Get("NEXTCAL_TOPMOST") == "1" };
        _instance.Show(); NativeMethods.ForceForeground(_instance);
    }

    readonly bool? _dark;

    WelcomeWindow(AppModel m, bool forceSignIn, bool? dark, Stage? forced)
    {
        _m = m; _forceSignIn = forceSignIn; _dark = dark;
        Title = "Welcome to Calendar Desk"; Width = 520; SizeToContent = SizeToContent.Height; ResizeMode = ResizeMode.NoResize;
        WindowStartupLocation = WindowStartupLocation.CenterScreen; FontFamily = Theme.Font;
        Icon = new BitmapImage(new Uri("pack://application:,,,/Assets/CalendarDesk.ico"));
        SourceInitialized += (_, _) => Ui.DarkTitleBar(this, Theme.Current(_dark).Dark);
        _stage = forced ?? StartStage();
        if (_stage == Stage.Done) _m.MarkSetUpDone();   // already connected: the set-up is finished (as on the Mac)
        _watch.Tick += (_, _) => CheckSignedIn();
        Closed += (_, _) => _watch.Stop();
        Render();
    }

    bool Connected() { try { var d = _m.Pwa.ProfileDir(); return d != null && BrowserSessionProvider.ReadSessionCookies(d).Sapisid.Length > 0; } catch (Exception e) when (e is LiveException or IOException or UnauthorizedAccessException or Microsoft.Data.Sqlite.SqliteException) { return false; } }

    Stage StartStage()
    {
        if (!_forceSignIn && (Connected() || _m.IcsSource() != null)) return Stage.Done;
        if (_m.Requirements.Missing().Count > 0) return Stage.Install;
        return Stage.SignIn;
    }

    void Set(Stage s) { _stage = s; Dispatcher.Invoke(Render); }

    void Render()
    {
        var p = Theme.Current(_dark);
        if (_stage is not (Stage.InstallFailed or Stage.SignInFailed)) ReportInfo.Step = null;
        if (_stage is not (Stage.InstallFailed or Stage.SignInFailed)) ReportInfo.WelcomeStage = _stage == Stage.Done ? null : "Welcome window, " + _stage;
        Background = Ui.Br(p.Window);
        var root = new StackPanel { Margin = new Thickness(36, 28, 36, 28) };
        root.Children.Add(new System.Windows.Controls.Image { Width = 84, Height = 84, Source = new BitmapImage(new Uri($"pack://application:,,,/Assets/calendar-desk-{(p.Dark ? "dark" : "light")}-logo-256.png")), HorizontalAlignment = HorizontalAlignment.Center });
        var title = Ui.Text(_stage == Stage.Installing ? "Setting up Calendar Desk" : "Welcome to Calendar Desk!", 24, p.Text, FontWeights.SemiBold, Theme.DisplayFont);
        title.HorizontalAlignment = HorizontalAlignment.Center; title.Margin = new Thickness(0, 14, 0, 4); root.Children.Add(title);
        var returning = _forceSignIn || _m.SetUpDone;
        var line = _stage switch
        {
            Stage.Install => "First, a few free tools.",
            Stage.InstallFailed => "First, a few free tools.",
            Stage.SignInFailed => returning ? "Sign in to Google again." : "One last step: sign in to Google.",
            Stage.Installing => _statusLine ?? "Getting the tools…",
            Stage.SignIn => returning ? "Sign in to Google again." : "One last step: sign in to Google.",
            Stage.Preparing => returning ? "Sign in to Google again." : "One last step: sign in to Google.",
            Stage.Watching => returning ? "Sign in to Google again." : "One last step: sign in to Google.",
            Stage.StillWaiting => returning ? "Sign in to Google again." : "One last step: sign in to Google.",
            _ => "You're all set. Calendar Desk is in your tray, your next meeting in its tooltip.",
        };
        var l = Ui.Text(line, 15, p.Secondary); l.HorizontalAlignment = HorizontalAlignment.Center; l.TextAlignment = TextAlignment.Center; l.Margin = new Thickness(0, 0, 0, 18); root.Children.Add(l);

        if (_stage is Stage.InstallFailed or Stage.SignInFailed)
        {
            var warn = new Border { CornerRadius = new CornerRadius(10), Background = Ui.Br(Color.FromArgb(p.Dark ? (byte)0x40 : (byte)0x38, 0xFF, 0xB0, 0x20)), Padding = new Thickness(14, 9, 14, 10), Margin = new Thickness(0, 0, 0, 14),
                Child = Ui.Text(_failure ?? "Couldn't open the Calendar Desk window.", 13, p.Text) };
            System.Windows.Automation.AutomationProperties.SetAutomationId(warn, "setup-error"); System.Windows.Automation.AutomationProperties.SetName(warn, _failure ?? "");
            root.Children.Add(warn);
        }
        if (_stage is Stage.Install or Stage.InstallFailed or Stage.Installing)
        {
            var missing = _m.Requirements.Missing();
            var tiles = new StackPanel { Margin = new Thickness(0, 0, 0, 14) };
            foreach (var it in missing)
            {
                var tile = new Border { CornerRadius = new CornerRadius(10), Background = Ui.Br(p.Card), BorderBrush = Ui.Br(p.Border), BorderThickness = new Thickness(1), Padding = new Thickness(14, 9, 14, 10), Margin = new Thickness(0, 0, 0, 8) };
                var sp = new StackPanel(); sp.Children.Add(Ui.Text(Requirements.Name(it), 13.5, p.Text, FontWeights.SemiBold));
                if (_stage != Stage.InstallFailed) sp.Children.Add(Ui.Text(Requirements.Caption(it), 12, p.Secondary));
                tile.Child = sp; tiles.Children.Add(tile);
            }
            if (_stage == Stage.Installing) tiles.Children.Add(new ProgressBar { Height = 6, Minimum = 0, Maximum = 1, Value = _progress, IsIndeterminate = _progress <= 0, Margin = new Thickness(0, 6, 0, 0), Foreground = Ui.Br(p.Accent), Background = Ui.Br(p.Pill), BorderThickness = new Thickness(0) });
            root.Children.Add(tiles);
        }

        UIElement? button = _stage switch
        {
            Stage.InstallFailed => Ui.Btn("Try Again", Colors.White, p.Accent, p.Accent with { A = 225 }, StartInstall, 15, null, null, 12, new Thickness(34, 9, 34, 10)),
            Stage.SignInFailed => Ui.Btn("Try Again", Colors.White, p.Accent, p.Accent with { A = 225 }, StartSignIn, 15, null, null, 12, new Thickness(34, 9, 34, 10)),
            Stage.Install => Ui.Btn("Install", Colors.White, p.Accent, p.Accent with { A = 225 }, StartInstall, 15, null, null, 12, new Thickness(34, 9, 34, 10)),
            Stage.SignIn or Stage.StillWaiting or Stage.Watching => Ui.Btn("Sign In to Google…", Colors.White, p.Accent, p.Accent with { A = 225 }, StartSignIn, 15, null, null, 12, new Thickness(30, 9, 30, 10)),
            Stage.Preparing => Ui.Btn("Sign In to Google…", Colors.White, p.Accent with { A = 120 }, p.Accent with { A = 120 }, () => { }, 15, null, null, 12, new Thickness(30, 9, 30, 10)),
            Stage.Done => Ui.Btn("Done", Colors.White, p.Accent, p.Accent with { A = 225 }, () => Close(), 15, null, null, 12, new Thickness(40, 9, 40, 10)),
            _ => null,
        };
        if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Center; root.Children.Add(b); }
        if (_stage is Stage.InstallFailed or Stage.SignInFailed)
        {
            var report = Ui.Btn("Report a Problem…", p.Text, p.Button, p.Hover, () => ReportWindow.ShowReport(_m, _dark), 13, null, null, 100, new Thickness(18, 6, 18, 7));
            report.HorizontalAlignment = HorizontalAlignment.Center; report.Margin = new Thickness(0, 10, 0, 0);
            System.Windows.Automation.AutomationProperties.SetAutomationId(report, "report-a-problem");
            root.Children.Add(report);
        }

        string? note = _stage switch
        {
            Stage.Install => "Can take a while. All open source and well known.",
            Stage.InstallFailed or Stage.SignInFailed => "The setup log in the settings folder shows what went wrong.",
            Stage.Preparing => "Getting things ready…",
            Stage.Watching => "Waiting for you to sign in…",
            Stage.StillWaiting => "Window closed? Click Sign In to Google again.",
            _ => null,
        };
        if (note != null) { var n = Ui.Text(note, 12.5, p.Secondary); n.HorizontalAlignment = HorizontalAlignment.Center; n.Margin = new Thickness(0, 12, 0, 0); root.Children.Add(n); }
        if (_stage is Stage.Install or Stage.SignIn)
        {
            var small = Ui.Text(_stage == Stage.SignIn
                ? "Calendar Desk reads your calendar with your own Google sign-in, in the Calendar window. Nothing leaves this PC."
                : "Firefox PWA runs Google Calendar in its own window; Firefox is Mozilla's browser engine, checked before use.", 11, p.Secondary);
            small.HorizontalAlignment = HorizontalAlignment.Center; small.TextAlignment = TextAlignment.Center; small.Margin = new Thickness(0, 14, 0, 0); root.Children.Add(small);
        }
        var made = Ui.Text("Made by Manly Beach Labs", 11, p.Secondary); made.HorizontalAlignment = HorizontalAlignment.Center; made.Margin = new Thickness(0, 18, 0, 0); made.Cursor = System.Windows.Input.Cursors.Hand;
        made.MouseLeftButtonUp += (_, _) => _m.Pwa.OpenLink(BrandLinks.FirstRunWebsite); root.Children.Add(made);
        Content = root;
    }

    // ---- install ----

    void Log(string s) { lock (_details) _details.AppendLine(s); try { File.AppendAllText(Path.Combine(_m.Ctx.ConfigDir, "CalendarDesk-install.log"), s + "\n"); } catch (IOException) { } }

    void StartInstall()
    {
        _stage = Stage.Installing; _statusLine = "Getting the tools…"; _progress = 0; Render();
        Task.Run(() =>
        {
            try
            {
                var missing = _m.Requirements.Missing();
                if (missing.Contains(Requirements.Item.FirefoxPwa))
                {
                    Dispatcher.Invoke(() => { _statusLine = "Step 1 of 3: Firefox PWA."; Render(); });
                    _m.Requirements.InstallFirefoxPwa(Log, d => Dispatcher.Invoke(() => { _progress = d; Render(); }));
                }
                if (_m.Requirements.Missing().Contains(Requirements.Item.Firefox))
                {
                    Dispatcher.Invoke(() => { _statusLine = "Step 2 of 3: Firefox from Mozilla."; _progress = 0; Render(); });
                    _m.Requirements.InstallFirefox(Log);
                }
                Dispatcher.Invoke(() => { _statusLine = "Step 3 of 3: the Calendar window."; Render(); });
                _m.Pwa.SetUp(Log);
                Set(Stage.SignIn);
            }
            catch (Exception e)
            {
                var f = Failure(e);
                Dispatcher.Invoke(() => { _stage = Stage.InstallFailed; ShowFailure(f); Render(); });
            }
        });
    }

    /// <summary>Any exception of the set-up as a typed failure; logs it (filtered) in the spec's format.</summary>
    static SetupFailure Failure(Exception e)
    {
        var f = e as SetupFailure ?? new SetupFailure("unknown", "", null, e.Message);
        Pwa.LogFailure(f);
        return f;
    }

    void ShowFailure(SetupFailure f)
    {
        _setupFailure = f; _failure = f.Line; ReportInfo.WelcomeStage = f.Stage; ReportInfo.Step = ProblemReport.IsStep(f.Step) ? f.Step : null;
        Log("Failed: " + ProblemReport.Filter(f.Stage + ": " + f.Output, ReportInfo.Home, Environment.UserName, null));
    }

    // ---- sign in ----

    static string? Fingerprint(string? profile)
    {
        try { return profile == null ? null : BrowserSessionProvider.ReadSessionCookies(profile).Sapisid; } catch (Exception e) when (e is LiveException or IOException or UnauthorizedAccessException or Microsoft.Data.Sqlite.SqliteException) { return null; }
    }

    void StartSignIn()
    {
        _stage = Stage.Preparing; Render();
        Task.Run(() =>
        {
            SetupFailure? failed = null;
            try { if (_m.Pwa.Site() == null || Pwa.FakeFailStep != null) _m.Pwa.SetUp(Log); }
            catch (Exception e) when (e is SetupFailure or InvalidOperationException or IOException or UnauthorizedAccessException) { failed = Failure(e); }
            Dispatcher.Invoke(() =>
            {
                if (failed != null) { _stage = Stage.SignInFailed; ShowFailure(failed); Render(); return; }
                _staleCookie = _forceSignIn ? Fingerprint(_m.Pwa.ProfileDir()) : null;
                _m.Pwa.OpenInCalendarApp(Url.Parse(Pwa.StartUrl));
                _watchStart = DateTime.UtcNow; _stage = Stage.Watching; Render(); _watch.Start();
            });
        });
    }

    bool _checking;

    void CheckSignedIn()
    {
        if (_checking) return;
        _checking = true;
        var profile = _m.Pwa.ProfileDir();
        Task.Run(() => Fingerprint(profile)).ContinueWith(t => { Dispatcher.Invoke(() => { _checking = false; AfterCheck(t.IsFaulted ? null : t.Result); }); });
    }

    void AfterCheck(string? fp)
    {
        bool signedIn = fp != null && (_staleCookie == null || fp != _staleCookie);
        if (signedIn)
        {
            _watch.Stop(); _m.MarkSetUpDone(); LiveGuard.Reset(_m.Ctx); _m.Poll(RefreshGate.Trigger.Setup);
            _stage = Stage.Done; Render(); return;
        }
        if ((DateTime.UtcNow - _watchStart).TotalSeconds > 120 && _stage == Stage.Watching) { _stage = Stage.StillWaiting; Render(); }
    }
}

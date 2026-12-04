using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Threading;
using CalendarDesk.Core;

namespace CalendarDesk.Windows;

/// <summary>Calendar Desk for Windows: a tray icon (notification area), reminders, Settings and Welcome. One copy only: a second start hands
/// over (opens the Calendar window, or Settings with --show-settings) and ends.
/// Command line (tests): --menu prints the tray menu as text; --capture &lt;what&gt; &lt;png&gt; [delay ms] saves a real screenshot of
/// menu | notice | full | settings | welcome | welcome-signin, then quits; --login = started at login (no window).</summary>
public static class Program
{
    const string MutexName = @"Local\ManlyBeachLabs.CalendarDesk";
    static AppModel _model = null!;
    static ReminderCenter _rc = null!;
    static TrayController _tray = null!;
    static DateIconService _dateIcon = null!;
    static System.Windows.Application _app = null!;
    static readonly CrashMarker _marker = new(Env.SettingsDir);
    static bool _markerOn;

    [STAThread]
    public static int Main(string[] args)
    {
        var started = SafeStartTime();
        if (args.Contains("--menu")) return TextMenu();
        if (Array.IndexOf(args, "--date-icon") is var di && di >= 0 && di + 3 < args.Length)   // --date-icon <out.png|out.ico> <yyyy-MM-dd> <light|dark> [size]
        {
            var d = DateTime.Parse(args[di + 2], System.Globalization.CultureInfo.InvariantCulture); bool dk = args[di + 3] == "dark";
            File.WriteAllBytes(args[di + 1], args[di + 1].EndsWith(".ico") ? DateIcon.Ico(d, dk) : DateIcon.Png(DateIcon.Render(d, dk, di + 4 < args.Length ? int.Parse(args[di + 4]) : 256)));
            return 0;
        }
        if (Array.IndexOf(args, "--date-icon-debug") is var sp && sp >= 0 && sp + 3 < args.Length) return DateIconDebug(args[sp + 1], DateTime.Parse(args[sp + 2], System.Globalization.CultureInfo.InvariantCulture), args[sp + 3] == "dark", args.Contains("--hold"));
        if (args.Contains("--uninstall-cleanup")) { var m0 = new AppModel(); Pwa.UninstallCleanup(m0.Pwa, m0.Ctx); return 0; }

        using var mutex = new Mutex(true, MutexName, out bool first);
        if (!first && !args.Contains("--allow-second"))
        {
            try { using var ev = EventWaitHandle.OpenExisting(MutexName + (args.Contains("--show-settings") ? ".Settings" : ".Open")); ev.Set(); } catch (Exception e) when (e is WaitHandleCannotBeOpenedException or UnauthorizedAccessException) { }
            return 0;
        }

        _app = new System.Windows.Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        _app.DispatcherUnhandledException += (_, e) => { Env.Log("unhandled: " + e.Exception); e.Handled = true; };
        System.Windows.Forms.Application.ThreadException += (_, e) => Env.Log("winforms: " + e.Exception);
        SynchronizationContext.SetSynchronizationContext(new DispatcherSynchronizationContext(_app.Dispatcher));
        _model = new AppModel();
        ProblemReport.FullNameProvider = ReportInfo.FullName;
        ProblemReport.TitleProvider = () => _model.Events.Select(e => e.Title);
        bool testMode = args.Contains("--capture");   // test modes never read or write the crash marker
        _markerOn = !testMode; bool crashed = _markerOn && _marker.StartRun();
        // Every normal way out removes the marker: Windows ending the session (logoff, shutdown, an installer closing the app
        // through the Restart Manager), the application's own exit, and the process exit.
        _app.SessionEnding += (_, _) => { if (_markerOn) _marker.CleanQuit(); };
        _app.Exit += (_, _) => { if (_markerOn) _marker.CleanQuit(); };
        AppDomain.CurrentDomain.ProcessExit += (_, _) => { if (_markerOn) _marker.CleanQuit(); };
        if (Env.Get("NEXTCAL_FAKE_SETUP") is { } fs) _model.SetUpOverride = fs == "pending";
        _rc = new ReminderCenter(_model);
        _tray = new TrayController(_model, _rc)
        {
            OnSettings = ShowSettings, OnReportProblem = () => ReportWindow.ShowReport(_model), OnSendFeedback = () => ReportWindow.ShowFeedbackChooser(_model), OnSignIn = () => WelcomeWindow.ShowWelcome(_model, forceSignIn: true), OnQuit = Quit,
        };
        _rc.ShowSettings = ShowSettings; _rc.OpenTrayMenu = () => _tray.ShowMenu();
        _rc.SignalChanged += _tray.Refresh;
        _model.Changed += () => { _rc.Update(_model.Events); _tray.Refresh(); };
        Env.Log($"tray visible {(DateTime.Now - started).TotalMilliseconds:F0} ms after the process started");

        // the first look at the calendar, then every 5 minutes; the tooltip text is refreshed every 20 seconds
        _rc.Update(_model.Events);   // the saved list of the last good read: reminders and the menu have it before the first read ends
        _model.Poll(RefreshGate.Trigger.Start);
        var poll = new DispatcherTimer { Interval = RefreshGate.TimerInterval }; poll.Tick += (_, _) => _model.Poll(RefreshGate.Trigger.Timer); poll.Start();
        // while offline: read again by itself after 30 seconds, then every 55 seconds (OfflineBackoff), and 2 seconds after Windows says the network is back
        var retry = new DispatcherTimer { Interval = TimeSpan.FromSeconds(5) }; retry.Tick += (_, _) => { if (_model.State.RetryDue(_model.Ctx.Now)) _model.Poll(RefreshGate.Trigger.Retry); }; retry.Start();
        System.Net.NetworkInformation.NetworkChange.NetworkAvailabilityChanged += (_, e) =>
        {
            if (!e.IsAvailable) return;
            _app.Dispatcher.BeginInvoke(() =>
            {
                if (!_model.Offline) return;
                var once = new DispatcherTimer(DispatcherPriority.Background, _app.Dispatcher) { Interval = TimeSpan.FromSeconds(2) };
                once.Tick += (_, _) => { once.Stop(); if (_model.Offline) _model.Poll(RefreshGate.Trigger.Retry); };
                once.Start();
            });
        };
        var title = new DispatcherTimer { Interval = TimeSpan.FromSeconds(20) }; title.Tick += (_, _) => _tray.Refresh(); title.Start();
        _rc.Start();
        _dateIcon = new DateIconService(_model); _dateIcon.Start();
        _model.Pwa.SetUpFinished += _dateIcon.Refresh;
        Listen(MutexName + ".Open", () => _model.Pwa.OpenInCalendarApp(null));
        Listen(MutexName + ".Settings", ShowSettings);
        Microsoft.Win32.SystemEvents.PowerModeChanged += (_, e) => { if (e.Mode == Microsoft.Win32.PowerModes.Resume) _app.Dispatcher.BeginInvoke(() => { _rc.Evaluate(); _dateIcon.Changed(); var once = new DispatcherTimer(DispatcherPriority.Background, _app.Dispatcher) { Interval = TimeSpan.FromSeconds(5) }; once.Tick += (_, _) => { once.Stop(); _model.Poll(RefreshGate.Trigger.Setup); }; once.Start(); }); };
        Microsoft.Win32.SystemEvents.SessionSwitch += (_, e) =>
        {
            if (e.Reason == Microsoft.Win32.SessionSwitchReason.SessionLock) _rc.Situation = _rc.Situation with { DisplayAsleep = true };
            else if (e.Reason == Microsoft.Win32.SessionSwitchReason.SessionUnlock) { _rc.Situation = _rc.Situation with { DisplayAsleep = false }; _app.Dispatcher.BeginInvoke(_dateIcon.Changed); }
            _app.Dispatcher.BeginInvoke(() => _rc.Evaluate());
        };
        Microsoft.Win32.SystemEvents.TimeChanged += (_, _) => _app.Dispatcher.BeginInvoke(() =>
        {
            if (Env.Get("NEXTCAL_TZ") == null) { TimeZoneInfo.ClearCachedData(); _model.Ctx.Zone = TimeZoneInfo.Local; }   // the person travelled: the date follows the new zone
            _dateIcon.Changed();
        });
        Microsoft.Win32.SystemEvents.UserPreferenceChanged += (_, _) => _app.Dispatcher.BeginInvoke(() => { _tray.Refresh(); _dateIcon.Refresh(); });

        if (args.Contains("--backdrop")) Capturer.Backdrop(args.Contains("--dark") || Theme.AppsDark);
        var setUp = !_model.SetUpPending;
        if (_model.SetUpPending) WelcomeWindow.ShowWelcome(_model);
        else if (!args.Contains("--login") && !args.Contains("--show-settings") && !args.Contains("--tray-only") && Env.Get("NEXTCAL_ICS_FILES") == null && Env.Get("NEXTCAL_ICS_FILE") == null)
            _model.Pwa.OpenInCalendarApp(null);   // opening Calendar Desk opens the Calendar window (not at login)
        if (args.Contains("--show-settings")) ShowSettings();
        ReportInfo.CrashFoundAtStart = crashed;
        if (crashed) AfterCrash(args);
        if (Env.Get("NEXTCAL_OPEN_REPORT") is { } openReport) _app.Dispatcher.BeginInvoke(() => OpenReportState(openReport), DispatcherPriority.ApplicationIdle);

        int ci = Array.IndexOf(args, "--capture");
        if (ci >= 0 && ci + 2 < args.Length) Capturer.Schedule(_app, _model, _rc, _tray, args[ci + 1], args[ci + 2], ci + 3 < args.Length && int.TryParse(args[ci + 3], out var d) ? d : 1500, args.Contains("--dark"));
        _app.Run();
        return 0;
    }

    /// <summary>Developer check of the date icon on the Calendar window of a test setup: --date-icon-debug link|window|overlay|clear|info yyyy-MM-dd light|dark [--hold].</summary>
    static int DateIconDebug(string mode, DateTime date, bool dark, bool hold)
    {
        var m = new AppModel(); var site = m.Pwa.Site(); if (site == null) { Console.WriteLine("no Calendar window set up"); return 2; }
        var wins = WindowIcon.FindWindows(site.Value.Id); var sw = Stopwatch.StartNew();
        Console.WriteLine($"site {site.Value.Id}; windows {wins.Count}; links {string.Join(" | ", WindowIcon.LinksOf(site.Value.Id))}");
        foreach (var w in wins) Console.WriteLine($"  hwnd {w} title \"{WindowIcon.TitleOf(w)}\"");
        if (mode == "info") foreach (var l in Directory.EnumerateFiles(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "Calendar*.lnk")) { var r = WindowIcon.ReadLink(l); Console.WriteLine($"  {l}: aumid {r.Aumid} args {r.Args} icon {r.Icon},{r.Index}"); }
        var keep = new List<IntPtr>();
        switch (mode)
        {
            case "link":
                var dir = Path.Combine(m.Ctx.ConfigDir, "icons"); Directory.CreateDirectory(dir);
                var ico = Path.Combine(dir, $"date-{date:yyyy-MM-dd}-{(dark ? "dark" : "light")}.ico"); File.WriteAllBytes(ico, DateIcon.Ico(date, dark));
                foreach (var l in WindowIcon.LinksOf(site.Value.Id)) { WindowIcon.SetLinkIcon(l, ico); Console.WriteLine("  icon of " + Path.GetFileName(l) + " -> " + ico); }
                WindowIcon.NotifyIconsChanged(); break;
            case "window":
                foreach (var w in wins) { var (b, s) = WindowIcon.SetWindowIcon(w, sz => DateIcon.Png(DateIcon.Render(date, dark, sz))); keep.Add(b); keep.Add(s); Console.WriteLine("  window icon set on " + w); }
                break;
            case "overlay":
                var small = WindowIcon.HIcon(DateIcon.Png(DateIcon.Render(date, dark, 32))); keep.Add(small);
                foreach (var w in wins) Console.WriteLine($"  overlay on {w}: HRESULT 0x{WindowIcon.SetOverlay(w, small, $"{date:ddd d}"):X8}");
                break;
            case "clear":
                foreach (var w in wins) Console.WriteLine($"  overlay cleared on {w}: HRESULT 0x{WindowIcon.SetOverlay(w, IntPtr.Zero, ""):X8}");
                break;
        }
        Console.WriteLine($"done in {sw.ElapsedMilliseconds} ms");
        if (hold) Thread.Sleep(60_000);
        return 0;
    }

    static DateTime SafeStartTime() { try { return Process.GetCurrentProcess().StartTime; } catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { return DateTime.Now; } }

    static int TextMenu()
    {
        using var stdout = new StreamWriter(Console.OpenStandardOutput(), new System.Text.UTF8Encoding(false)) { AutoFlush = true };   // a window-less program has no console to set an encoding on
        var model = new AppModel();
        if (Env.Get("NEXTCAL_FAKE_SETUP") is { } fs) model.SetUpOverride = fs == "pending";
        var r = model.Read();
        if (r.Events != null) { var f = typeof(AppModel); }
        var input = new MenuInput { Events = r.Events ?? new(), LastUpdated = r.Events != null ? model.Ctx.Now : null, LastError = r.Problem, Source = r.Source, SetUpPending = model.SetUpPending };
        var look = MenuBuilder.Look(model.Ctx, input);
        foreach (var l in MenuText.Render(look, MenuBuilder.Build(model.Ctx, model.Registry, input))) stdout.WriteLine(l);
        return 0;
    }

    static void ShowSettings() => SettingsWindow.ShowSettings(_model, _rc, () => WelcomeWindow.ShowWelcome(_model, forceSignIn: true));

    static void Listen(string name, Action onSignal)
    {
        var ev = new EventWaitHandle(false, EventResetMode.AutoReset, name);
        var t = new Thread(() => { while (true) { ev.WaitOne(); _app.Dispatcher.BeginInvoke(onSignal); } }) { IsBackground = true, Name = "hand-over" };
        t.Start();
    }

    /// <summary>About a second after start, also on top of Welcome, a small window asks once about the crash.</summary>
    static void AfterCrash(string[] args)
    {
        var t = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(CrashMarker.PromptDelayMs) };
        t.Tick += (_, _) => { t.Stop(); ReportWindow.ShowCrashPrompt(_model); };
        t.Start();
    }

    /// <summary>NEXTCAL_OPEN_REPORT=error|menu|feedback|feedback-chooser|after-crash-prompt: opens that state (for pictures).</summary>
    static void OpenReportState(string what)
    {
        switch (what)
        {
            case "error": ReportInfo.Failure ??= new SetupFailureInfo("site", "firefoxpwa site install", 1); ReportWindow.ShowReport(_model, null, "error"); break;
            case "menu": ReportWindow.ShowReport(_model, null, "menu"); break;
            case "feedback": ReportWindow.ShowFeedback(_model); break;
            case "feedback-chooser": ReportWindow.ShowFeedbackChooser(_model); break;
            case "after-crash-prompt": ReportWindow.ShowCrashPrompt(_model); break;
        }
    }

    /// <summary>One Quit for the whole app: the Calendar window is asked to quit first, then this program quits.</summary>
    public static void Quit()
    {
        if (Env.OpenLog is { } log) { try { File.AppendAllText(log, "quit calendar-app\n"); } catch (IOException) { } }
        else _model.Pwa.QuitWindow();
        if (_markerOn) _marker.CleanQuit();   // a clean quit
        _tray.Dispose();
        _app.Shutdown();
    }
}

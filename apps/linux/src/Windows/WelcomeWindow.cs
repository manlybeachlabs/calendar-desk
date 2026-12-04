namespace CalendarDesk.Linux;

/// <summary>Welcome: checks firefoxpwa and Mozilla's Firefox, installs what is missing, then Sign In to Google (the Calendar window).</summary>
public sealed class WelcomeWindow
{
    readonly Adw.Window _win; readonly Gtk.Label _line, _note, _err; readonly Gtk.Button _button, _report; readonly Gtk.Box _tiles; readonly Gtk.Spinner _spin;
    readonly Action _signedIn, _reportProblem; SetupFailure? _failure; readonly AppSettings _settings; List<Requirement> _missing = new();
    public Adw.Window Window => _win;

    public WelcomeWindow(Adw.Application app, AppSettings s, Action onSignIn, Action reportProblem)
    {
        _settings = s; _signedIn = onSignIn; _reportProblem = reportProblem;
        _win = Adw.Window.New(); _win.SetApplication(app); _win.SetTitle("Welcome to Calendar Desk"); _win.SetDefaultSize(480, 520);
        var root = Adw.ToolbarView.New(); root.AddTopBar(Adw.HeaderBar.New());
        var box = Gtk.Box.New(Gtk.Orientation.Vertical, 14); box.SetMarginTop(8); box.SetMarginBottom(24); box.SetMarginStart(32); box.SetMarginEnd(32); box.SetValign(Gtk.Align.Center);
        var icon = Gtk.Image.NewFromIconName("calendar-desk"); icon.SetPixelSize(96); box.Append(icon);
        var title = Gtk.Label.New("Welcome to Calendar Desk!"); title.AddCssClass("title-1"); title.SetWrap(true); title.SetJustify(Gtk.Justification.Center); box.Append(title);
        _line = Gtk.Label.New(""); _line.SetWrap(true); _line.SetJustify(Gtk.Justification.Center); box.Append(_line);
        _button = Gtk.Button.NewWithLabel("Install"); _button.AddCssClass("suggested-action"); _button.AddCssClass("pill"); _button.SetHalign(Gtk.Align.Center); _button.SetSizeRequest(260, -1);
        _button.OnClicked += (_, _) => Act(); box.Append(_button);
        _err = Gtk.Label.New(""); _err.SetWrap(true); _err.SetJustify(Gtk.Justification.Center); _err.AddCssClass("warning"); _err.SetName("setup-error"); _err.SetVisible(false); box.Append(_err);
        var noteRow = Gtk.Box.New(Gtk.Orientation.Horizontal, 8); noteRow.SetHalign(Gtk.Align.Center);
        _spin = Gtk.Spinner.New(); _spin.SetVisible(false); _note = Gtk.Label.New(""); _note.AddCssClass("dim-label"); _note.SetWrap(true);
        noteRow.Append(_spin); noteRow.Append(_note); box.Append(noteRow);
        _report = Gtk.Button.NewWithLabel("Report a Problem…"); _report.AddCssClass("pill"); _report.SetHalign(Gtk.Align.Center); _report.SetName("report-a-problem"); _report.SetVisible(false);
        _report.OnClicked += (_, _) => _reportProblem(); box.Append(_report);
        _tiles = Gtk.Box.New(Gtk.Orientation.Horizontal, 12); _tiles.SetHalign(Gtk.Align.Center); box.Append(_tiles);
        var made = Gtk.Label.New($"Made by {CalendarDesk.Core.Brand.Name}"); made.AddCssClass("caption"); made.AddCssClass("dim-label"); made.SetMarginTop(10); box.Append(made);
        root.SetContent(box); _win.SetContent(root);
        Refresh();
    }

    public void Show() { Refresh(); _win.Present(); }

    bool _busy;
    void Refresh()
    {
        _missing = Requirements.Missing();
        while (_tiles.GetFirstChild() is { } c) _tiles.Remove(c);
        if (_missing.Count > 0)
        {
            _line.SetLabel("First, a few free tools."); _button.SetLabel("Install"); _note.SetLabel("Can take a while.");
            foreach (var r in _missing)
            {
                var t = Gtk.Box.New(Gtk.Orientation.Vertical, 2); t.AddCssClass("card"); t.SetMarginTop(4);
                var n = Gtk.Label.New(Requirements.Name(r)); n.AddCssClass("heading"); n.SetMarginTop(8); n.SetMarginStart(12); n.SetMarginEnd(12);
                var cap = Gtk.Label.New(Requirements.Caption(r)); cap.AddCssClass("caption"); cap.SetMarginBottom(8); cap.SetMarginStart(12); cap.SetMarginEnd(12);
                t.Append(n); t.Append(cap); _tiles.Append(t);
            }
        }
        else { _line.SetLabel("One last step: sign in to your Google Calendar."); _button.SetLabel("Sign In to Google…"); _note.SetLabel("A window opens. Sign in once."); }
        _err.SetVisible(_failure != null); _report.SetVisible(_failure != null);
        if (_failure != null) { _err.SetLabel(_failure.Line); _button.SetLabel("Try Again"); }
        _button.SetSensitive(!_busy);
    }

    void Act()
    {
        if (_busy) return;
        _busy = true; _button.SetSensitive(false); _spin.SetVisible(true); _spin.Start();
        var missing = _missing.Count > 0;
        if (missing || CalendarSetup.SetupLogger == null || CalendarSetup.SetupLogFinished) CalendarSetup.StartSetupLog();   // the install and the Calendar window steps of one setup share one log
        System.Threading.Tasks.Task.Run(() =>
        {
            SetupFailure? fail = null;
            try
            {
                if (missing) Requirements.Install(l => GLib.Functions.IdleAdd(0, () => { if (l.Length > 0) _note.SetLabel(l.Length > 80 ? l[..80] : l); return false; }));
                else { CalendarSetup.Setup(); CalendarSetup.FinishSetupLog(); }
            }
            catch (Exception e)
            {
                fail = SetupFailure.From(e, null, null);
                CalendarSetup.LogFailure(fail);
            }
            GLib.Functions.IdleAdd(0, () =>
            {
                _busy = false; _spin.Stop(); _spin.SetVisible(false);
                _failure = fail;
                ReportInfo.Failure = fail == null ? null : new CalendarDesk.Core.SetupFailureInfo(fail.Step, fail.Command, fail.Exit);
                if (fail != null) { Refresh(); _note.SetLabel("The log file shows what went wrong."); return false; }
                if (missing) { Refresh(); return false; }
                _settings.SetupDone = true; _settings.Save(); _note.SetLabel("Waiting for you to sign in…"); _button.SetSensitive(true);
                _signedIn(); return false;
            });
        });
    }
}

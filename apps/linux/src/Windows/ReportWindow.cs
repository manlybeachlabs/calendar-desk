using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>Report a Problem and Send Feedback: the form, the file viewer, the feedback chooser and the question after a crash. Nothing is sent until the person presses Send.</summary>
public sealed class ReportWindow
{
    static Adw.Window? _form, _small, _crash;   // the crash question has its own slot: an open chooser never makes it get lost
    static bool _formFeedback;

    static void Clip(Gtk.Widget w, string t) { try { w.GetClipboard().SetText(t); } catch (Exception e) { Env.Log("report: the clipboard was not available: " + e.GetType().Name); } }

    /// <summary>Opens the form with this trigger (error | menu | after-crash | feedback). The facts are read once, now, off the UI thread: what is shown is what is sent.</summary>
    public static void Show(Adw.Application app, Func<bool> setupDone, Func<IEnumerable<string>>? known = null, string trigger = "menu")
    {
        if (_form != null) { if (_formFeedback == (trigger == "feedback")) { _form.Present(); return; } _form.Close(); }   // the other kind of form: it is replaced
        var done = setupDone(); var titles = known?.Invoke()?.ToList();
        var crashed = trigger == "after-crash";
        System.Threading.Tasks.Task.Run(() => ReportInfo.Form(trigger, titles, done, crashed)).ContinueWith(t =>
            GLib.Functions.IdleAdd(0, () =>
            {
                if (t.IsFaulted) { Env.Log("report: could not read the facts: " + t.Exception!.GetBaseException().GetType().Name); return false; }
                if (_form != null) { if (_formFeedback == t.Result.IsFeedback) { _form.Present(); return false; } _form.Close(); }
                _formFeedback = t.Result.IsFeedback; Build(app, new ReportSession(t.Result, ReportSenders.ServiceUrl)); return false;
            }));
    }

    public static void ShowFeedback(Adw.Application app, Func<bool> setupDone, Func<IEnumerable<string>>? known = null) => Show(app, setupDone, known, "feedback");

    static Adw.Window Small(Adw.Application app, string title, int w)
    {
        var win = Adw.Window.New(); win.SetApplication(app); win.SetTitle(title); win.SetDefaultSize(w, -1); win.SetResizable(false);
        var keys = Gtk.EventControllerKey.New();
        keys.OnKeyPressed += (_, e) => { if (e.Keyval == 0xff1b) { win.Close(); return true; } return false; };
        ((Gtk.Widget)win).AddController(keys);
        return win;
    }

    static Gtk.Box Column() { var b = Gtk.Box.New(Gtk.Orientation.Vertical, 10); b.SetMarginTop(8); b.SetMarginBottom(22); b.SetMarginStart(24); b.SetMarginEnd(24); return b; }

    static Gtk.Button Btn(string label, string name, bool main, bool stretch, Action a)
    {
        var b = Gtk.Button.NewWithLabel(label); b.AddCssClass("pill"); b.SetName(name); if (main) b.AddCssClass("suggested-action");
        if (stretch) b.SetHexpand(true);
        b.OnClicked += (_, _) => a(); return b;
    }

    /// <summary>Send Feedback…: a GitHub issue is recommended; Send a message opens the form in feedback mode.</summary>
    public static void ShowFeedbackChooser(Adw.Application app, Action sendMessage)
    {
        if (_small != null) { _small.Present(); return; }
        var win = Small(app, "Send Feedback", 420); var root = Adw.ToolbarView.New(); root.AddTopBar(Adw.HeaderBar.New());
        var col = Column();
        var title = Gtk.Label.New("Send Feedback"); title.AddCssClass("title-2"); title.SetHalign(Gtk.Align.Start); col.Append(title);
        var sub = Gtk.Label.New("How would you like to tell us?"); sub.AddCssClass("dim-label"); sub.SetHalign(Gtk.Align.Start); col.Append(sub);
        col.Append(Btn("Open a GitHub issue (recommended)", "feedback-github", true, true, () => { win.Close(); ReportSenders.Open(ReportInfo.FeedbackUrl()); }));
        col.Append(Btn("Send a message", "feedback-message", false, true, () => { win.Close(); sendMessage(); }));
        col.Append(Btn("Cancel", "feedback-cancel", false, true, () => win.Close()));
        root.SetContent(col); win.SetContent(root); _small = win; win.OnCloseRequest += (_, _) => { _small = null; return false; }; win.Present();
    }

    /// <summary>After a crash: "Calendar Desk quit unexpectedly last time. Send a report?" with Not Now and Review Report….</summary>
    public static void ShowCrashPrompt(Adw.Application app, Action review)
    {
        if (_crash != null) { _crash.Present(); return; }
        var win = Small(app, "Calendar Desk", 440); var root = Adw.ToolbarView.New(); root.AddTopBar(Adw.HeaderBar.New());
        var col = Column();
        var q = Gtk.Label.New("Calendar Desk quit unexpectedly last time. Send a report?"); q.AddCssClass("title-4"); q.SetWrap(true); q.SetHalign(Gtk.Align.Start); q.SetName("crash-question"); col.Append(q);
        var row = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); row.SetHalign(Gtk.Align.End); row.SetMarginTop(8);
        row.Append(Btn("Not Now", "crash-not-now", false, false, () => win.Close()));
        row.Append(Btn("Review Report…", "crash-review", true, false, () => { win.Close(); review(); }));
        col.Append(row);
        root.SetContent(col); win.SetContent(root); _crash = win; win.OnCloseRequest += (_, _) => { _crash = null; return false; }; win.Present();
    }

    /// <summary>View: the file's text (the text that is sent), read-only and selectable, monospaced, in a window of its own.</summary>
    static void ViewFile(Adw.Application app, ReportFile file)
    {
        var win = Adw.Window.New(); win.SetApplication(app); win.SetTitle(file.Name); win.SetDefaultSize(720, 520);
        var root = Adw.ToolbarView.New(); root.AddTopBar(Adw.HeaderBar.New());
        var view = Gtk.TextView.New(); view.SetEditable(false); view.SetCursorVisible(false); view.SetMonospace(true); view.SetWrapMode(Gtk.WrapMode.None);
        view.SetLeftMargin(10); view.SetRightMargin(10); view.SetTopMargin(8); view.SetBottomMargin(8); view.GetBuffer().SetText(file.Text, -1); view.SetName("file-text");
        var scroll = Gtk.ScrolledWindow.New(); scroll.SetChild(view); scroll.SetVexpand(true); root.SetContent(scroll); win.SetContent(root);
        var keys = Gtk.EventControllerKey.New();
        keys.OnKeyPressed += (_, e) => { if (e.Keyval == 0xff1b) { win.Close(); return true; } return false; };
        ((Gtk.Widget)win).AddController(keys);
        win.Present();
    }

    /// <summary>The first monitor's height (0 when unknown).</summary>
    static double ScreenHeight()
    {
        var d = Gdk.Display.GetDefault(); if (d?.GetMonitors().GetObject(0) is not Gdk.Monitor m) return 0;
        m.GetGeometry(out var g); return g.Height;
    }

    static Gtk.Label Dim(string t) { var l = Gtk.Label.New(t); l.AddCssClass("dim-label"); l.SetHalign(Gtk.Align.Start); l.SetWrap(true); l.SetXalign(0); return l; }

    static void Build(Adw.Application app, ReportSession session)
    {
        var f = session.Form;
        var win = Adw.Window.New(); win.SetApplication(app); win.SetTitle(session.Title); win.SetDefaultSize(640, -1);   // fits its content like the Mac form
        var root = Adw.ToolbarView.New(); root.AddTopBar(Adw.HeaderBar.New());
        var outer = Gtk.Box.New(Gtk.Orientation.Vertical, 8); outer.SetMarginTop(6); outer.SetMarginBottom(20); outer.SetMarginStart(24); outer.SetMarginEnd(24);
        var title = Gtk.Label.New(session.Title); title.AddCssClass("title-2"); title.SetHalign(Gtk.Align.Start); outer.Append(title);
        var notice = Dim(ReportSession.Notice); notice.SetName("report-notice"); outer.Append(notice);

        var body = Gtk.Box.New(Gtk.Orientation.Vertical, 6);
        Gtk.Label Head(string t) { var l = Gtk.Label.New(t); l.AddCssClass("heading"); l.SetHalign(Gtk.Align.Start); l.SetMarginTop(10); return l; }
        if (!f.IsFeedback)
        {
            body.Append(Head("What we noticed"));
            if (f.Issues.Count == 0) { var none = Gtk.Label.New(ReportSession.NoIssues); none.SetHalign(Gtk.Align.Start); body.Append(none); }
            int n = 0;
            foreach (var issue in f.Issues)
            {
                var row = Gtk.Box.New(Gtk.Orientation.Horizontal, 10);
                var t = Gtk.Label.New(issue.Title); t.SetWrap(true); t.SetXalign(0); t.SetHexpand(true); t.SetHalign(Gtk.Align.Start); row.Append(t);
                Gtk.CheckButton? first = null;
                foreach (var (text, a) in new[] { ("Yes", Answer.Yes), ("No", Answer.No), ("Not sure", Answer.NotSure) })
                {
                    var rb = Gtk.CheckButton.NewWithLabel(text); rb.SetName($"issue-{n}-{text.Replace(' ', '-').ToLowerInvariant()}");
                    if (first == null) first = rb; else rb.SetGroup(first);
                    rb.SetActive(issue.Answer == a); var ans = a; var iss = issue;
                    rb.OnToggled += (_, _) => { if (rb.GetActive()) iss.Answer = ans; };
                    row.Append(rb);
                }
                body.Append(row); n++;
            }
        }
        body.Append(Head(session.MessageLabel + (f.IsFeedback ? "" : " (optional)")));
        var note = Gtk.TextView.New(); note.SetName("report-note"); note.SetWrapMode(Gtk.WrapMode.WordChar); note.SetLeftMargin(8); note.SetRightMargin(8); note.SetTopMargin(6); note.SetBottomMargin(6);
        var noteScroll = Gtk.ScrolledWindow.New(); noteScroll.SetChild(note); noteScroll.SetMinContentHeight(96); noteScroll.SetMaxContentHeight(140); noteScroll.AddCssClass("cd-field"); body.Append(noteScroll);
        body.Append(Head("Your email (optional)"));
        var email = Gtk.Entry.New(); email.SetName("report-email"); email.SetMaxLength(254); body.Append(email);
        body.Append(Dim(ReportSession.EmailNote));
        body.Append(Head("Files we'll send"));
        foreach (var file in f.Files)
        {
            var row = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); row.SetMarginTop(2);
            var left = Gtk.Box.New(Gtk.Orientation.Vertical, 1); left.SetHexpand(true);
            var line1 = Gtk.Box.New(Gtk.Orientation.Horizontal, 10);
            var cb = Gtk.CheckButton.NewWithLabel(file.Name); cb.SetActive(file.Included); cb.SetName("file-" + file.Name); cb.OnToggled += (_, _) => file.Included = cb.GetActive(); line1.Append(cb);
            var size = Dim(file.SizeText); size.SetName("size-" + file.Name); line1.Append(size);
            left.Append(line1);
            var removed = Dim(file.RemovedLine); removed.SetMarginStart(28); removed.SetName("removed-" + file.Name); left.Append(removed);
            row.Append(left);
            var view = Gtk.Button.NewWithLabel("View"); view.SetValign(Gtk.Align.Center); view.SetName("view-" + file.Name); view.OnClicked += (_, _) => ViewFile(app, file); row.Append(view);
            body.Append(row);
        }
        // the body takes its natural height (no empty area above the buttons) up to the limit, then scrolls; 260 is what is around it (header bar, title, status, buttons)
        var scroll = Gtk.ScrolledWindow.New(); scroll.SetChild(body); scroll.SetVexpand(true); scroll.SetPropagateNaturalHeight(true); scroll.SetMaxContentHeight((int)ReportSession.FormHeightLimit(ScreenHeight()) - 260); outer.Append(scroll);

        var statusRow = Gtk.Box.New(Gtk.Orientation.Horizontal, 8); statusRow.SetSizeRequest(-1, 34);   // as tall as the line with its Copy button: the form fits its content, so the row must not grow after a send
        var status = Dim(""); status.SetName("report-status"); status.SetVexpand(false); statusRow.Append(status);
        var copyId = Gtk.Button.NewWithLabel("Copy"); copyId.AddCssClass("flat"); copyId.SetName("report-copy-id"); copyId.SetVisible(false); copyId.OnClicked += (_, _) => { if (session.ReportId != null) Clip(win, session.ReportId); };
        statusRow.Append(copyId); outer.Append(statusRow);

        string NoteText() { note.GetBuffer().GetBounds(out var s, out var e); return note.GetBuffer().GetText(s, e, false); }
        void Sync() { f.Note = NoteText(); f.Email = email.GetText(); }
        var buttons = Gtk.Box.New(Gtk.Orientation.Horizontal, 10);
        var quiet = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); quiet.SetHexpand(true);
        quiet.Append(Btn("Copy", "report-copy", false, false, () => { Sync(); Clip(win, f.ReportText()); session.Copied(); }));
        quiet.Append(Btn("Open GitHub Issue…", "report-github", false, false, () => { Sync(); Clip(win, f.ReportText()); ReportSenders.Open(f.IssueUrl()); session.CopiedForIssue(); }));
        buttons.Append(quiet);
        var send = Btn(session.SendLabel, "report-send", true, false, () => { Sync(); _ = session.SendAsync(); });
        buttons.Append(send); outer.Append(buttons);
        win.SetDefaultWidget(send);

        void Update()
        {
            status.SetLabel(session.Status); copyId.SetVisible(session.Sent);
            send.SetLabel(session.SendLabel); send.SetSensitive(session.CanPressSend);
        }
        session.Changed += Update;
        note.GetBuffer().OnChanged += (_, _) => { f.Note = NoteText(); Update(); };
        email.OnChanged += (_, _) => f.Email = email.GetText();
        var keys = Gtk.EventControllerKey.New();
        keys.OnKeyPressed += (_, e) => { if (e.Keyval == 0xff1b) { win.Close(); return true; } return false; };
        ((Gtk.Widget)win).AddController(keys);
        win.OnCloseRequest += (_, _) => { session.Close(); _form = null; return false; };
        root.SetContent(outer); win.SetContent(root); _form = win; Update(); win.Present();
    }
}

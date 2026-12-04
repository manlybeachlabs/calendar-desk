using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>Report a Problem: the report in a read-only text area, an optional note and email, and Send Report, Open GitHub Issue… and Copy. Nothing is sent until the person presses Send Report.</summary>
public sealed class ReportWindow
{
    public static void Show(Adw.Application app, Func<bool> setupDone, Func<IEnumerable<string>>? known = null)
    {
        var done = setupDone();
        var titles = known?.Invoke()?.ToList();
        var shown = ReportInfo.Request(done, titles);   // exactly what is shown is what is sent: the facts and log are read once, now
        var report = shown.Report;
        var win = Adw.Window.New(); win.SetApplication(app); win.SetTitle("Report a Problem"); win.SetDefaultSize(620, 720);
        var root = Adw.ToolbarView.New(); root.AddTopBar(Adw.HeaderBar.New());
        var box = Gtk.Box.New(Gtk.Orientation.Vertical, 10); box.SetMarginTop(6); box.SetMarginBottom(20); box.SetMarginStart(24); box.SetMarginEnd(24);
        var title = Gtk.Label.New("Report a Problem"); title.AddCssClass("title-2"); title.SetHalign(Gtk.Align.Start); box.Append(title);
        var sub = Gtk.Label.New("Check the details below. Nothing is sent until you choose to."); sub.AddCssClass("dim-label"); sub.SetHalign(Gtk.Align.Start); sub.SetWrap(true); box.Append(sub);
        var view = Gtk.TextView.New(); view.SetEditable(false); view.SetCursorVisible(false); view.SetMonospace(true); view.SetWrapMode(Gtk.WrapMode.None);
        view.SetLeftMargin(10); view.SetRightMargin(10); view.SetTopMargin(8); view.SetBottomMargin(8); view.GetBuffer().SetText(report, -1); view.SetName("report-text");
        var scroll = Gtk.ScrolledWindow.New(); scroll.SetChild(view); scroll.SetVexpand(true); scroll.AddCssClass("card"); box.Append(scroll);
        var noteLabel = Gtk.Label.New("What happened? (optional)"); noteLabel.AddCssClass("dim-label"); noteLabel.SetHalign(Gtk.Align.Start); box.Append(noteLabel);
        var note = Gtk.TextView.New(); note.SetName("report-note"); note.SetWrapMode(Gtk.WrapMode.WordChar); note.SetLeftMargin(8); note.SetRightMargin(8); note.SetTopMargin(6); note.SetBottomMargin(6);
        var noteScroll = Gtk.ScrolledWindow.New(); noteScroll.SetChild(note); noteScroll.SetMinContentHeight(60); noteScroll.SetMaxContentHeight(80); noteScroll.AddCssClass("card"); box.Append(noteScroll);
        var emailLabel = Gtk.Label.New("Your email, if you'd like an answer (optional)"); emailLabel.AddCssClass("dim-label"); emailLabel.SetHalign(Gtk.Align.Start); box.Append(emailLabel);
        var email = Gtk.Entry.New(); email.SetName("report-email"); email.SetMaxLength(320); email.SetActivatesDefault(true); box.Append(email);
        var status = Gtk.Label.New(""); status.AddCssClass("dim-label"); status.SetHalign(Gtk.Align.Start); status.SetWrap(true); status.SetName("report-status"); box.Append(status);
        void Copy(string t) { try { win.GetClipboard().SetText(t); } catch (Exception e) { Env.Log("report: the clipboard was not available: " + e.GetType().Name); } }
        string NoteText() { note.GetBuffer().GetBounds(out var s, out var e); return note.GetBuffer().GetText(s, e, false); }
        bool sending = false;
        void Send(IReportSender sender)
        {
            if (sending) return;
            if (!ReportService.EmailLooksOk(email.GetText())) { status.SetLabel("Check the email address: it needs an @."); return; }
            sending = true; status.SetLabel("Sending…");
            var req = shown with { Note = NoteText(), Email = email.GetText() };
            var task = sender.Send(req, Copy);
            task.ContinueWith(t => GLib.Functions.IdleAdd(0, () => { sending = false; status.SetLabel(t.IsCompletedSuccessfully ? t.Result : ReportService.FailedText); return false; }));
        }
        // one row at the bottom, right-aligned, one height and one corner style: the quiet buttons, then the main one
        var row = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); row.SetHalign(Gtk.Align.End);
        var copy = Gtk.Button.NewWithLabel("Copy"); copy.AddCssClass("pill"); copy.OnClicked += (_, _) => { Copy(report); status.SetLabel("Copied"); };
        var second = Gtk.Button.NewWithLabel(ReportSenders.Secondary.Label); second.AddCssClass("pill"); second.OnClicked += (_, _) => Send(ReportSenders.Secondary);
        var primary = Gtk.Button.NewWithLabel(ReportSenders.Primary.Label); primary.AddCssClass("suggested-action"); primary.AddCssClass("pill"); primary.OnClicked += (_, _) => Send(ReportSenders.Primary);
        row.Append(copy); row.Append(second); row.Append(primary); box.Append(row);
        win.SetDefaultWidget(primary);   // Enter sends (not inside the note: it takes Enter for a new line)
        var keys = Gtk.EventControllerKey.New();
        keys.OnKeyPressed += (_, e) => { if (e.Keyval == 0xff1b) { win.Close(); return true; } return false; };
        ((Gtk.Widget)win).AddController(keys);
        root.SetContent(box); win.SetContent(root); win.Present();
    }
}

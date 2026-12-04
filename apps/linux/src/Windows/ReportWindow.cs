using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>Report a Problem: the report in a read-only text area, an optional note and email, and Send Report, Open GitHub Issue… and Copy. Nothing is sent until the person presses Send Report.</summary>
public sealed class ReportWindow
{
    public static void Show(Adw.Application app, Func<bool> setupDone, Func<IEnumerable<string>>? known = null)
    {
        var done = setupDone();
        var titles = known?.Invoke()?.ToList();
        var report = ReportInfo.Text(done, titles);
        var win = Adw.Window.New(); win.SetApplication(app); win.SetTitle("Report a Problem"); win.SetDefaultSize(620, 640);
        var root = Adw.ToolbarView.New(); root.AddTopBar(Adw.HeaderBar.New());
        var box = Gtk.Box.New(Gtk.Orientation.Vertical, 10); box.SetMarginTop(6); box.SetMarginBottom(20); box.SetMarginStart(24); box.SetMarginEnd(24);
        var title = Gtk.Label.New("Report a Problem"); title.AddCssClass("title-2"); title.SetHalign(Gtk.Align.Start); box.Append(title);
        var sub = Gtk.Label.New("Check the details below. Nothing is sent until you choose to."); sub.AddCssClass("dim-label"); sub.SetHalign(Gtk.Align.Start); sub.SetWrap(true); box.Append(sub);
        var view = Gtk.TextView.New(); view.SetEditable(false); view.SetCursorVisible(false); view.SetMonospace(true); view.SetWrapMode(Gtk.WrapMode.None);
        view.SetLeftMargin(10); view.SetRightMargin(10); view.SetTopMargin(8); view.SetBottomMargin(8); view.GetBuffer().SetText(report, -1); view.SetName("report-text");
        var scroll = Gtk.ScrolledWindow.New(); scroll.SetChild(view); scroll.SetVexpand(true); scroll.AddCssClass("card"); box.Append(scroll);
        Gtk.Entry Field(string label, string name)
        {
            var l = Gtk.Label.New(label); l.AddCssClass("dim-label"); l.SetHalign(Gtk.Align.Start); box.Append(l);
            var e = Gtk.Entry.New(); e.SetName(name); e.SetMaxLength(2000); box.Append(e); return e;
        }
        var note = Field("What happened? (optional)", "report-note");
        var email = Field("Your email, if you'd like an answer (optional)", "report-email");
        var status = Gtk.Label.New(""); status.AddCssClass("dim-label"); status.SetHalign(Gtk.Align.Start); status.SetWrap(true); status.SetName("report-status"); box.Append(status);
        void Copy(string t) { try { win.GetClipboard().SetText(t); } catch (Exception e) { Env.Log("report: the clipboard was not available: " + e.GetType().Name); } }
        bool sending = false;
        void Send(IReportSender sender)
        {
            if (sending) return;
            if (!ReportService.EmailLooksOk(email.GetText())) { status.SetLabel("Check the email address: it needs an @."); return; }
            sending = true; status.SetLabel("Sending…");
            var req = ReportInfo.Request(done, titles, note.GetText(), email.GetText()) with { Report = report };
            var task = sender.Send(req, Copy);
            task.ContinueWith(t => GLib.Functions.IdleAdd(0, () => { sending = false; status.SetLabel(t.IsCompletedSuccessfully ? t.Result : ReportService.FailedText); return false; }));
        }
        var row = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); row.SetHalign(Gtk.Align.Start);
        var primary = Gtk.Button.NewWithLabel(ReportSenders.Primary.Label); primary.AddCssClass("suggested-action"); primary.AddCssClass("pill");
        primary.OnClicked += (_, _) => Send(ReportSenders.Primary);
        var second = Gtk.Button.NewWithLabel(ReportSenders.Secondary.Label); second.AddCssClass("pill");
        second.OnClicked += (_, _) => Send(ReportSenders.Secondary);
        var copy = Gtk.Button.NewWithLabel("Copy"); copy.AddCssClass("pill"); copy.OnClicked += (_, _) => { Copy(report); status.SetLabel("Copied"); };
        row.Append(primary); row.Append(second); row.Append(copy); box.Append(row);
        root.SetContent(box); win.SetContent(root); win.Present();
    }
}

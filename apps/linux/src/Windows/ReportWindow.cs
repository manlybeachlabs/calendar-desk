using CalendarDesk.Core;
namespace CalendarDesk.Linux;

/// <summary>Report a Problem: the report in a read-only text area, with Email Report…, Open GitHub Issue… and Copy. Nothing is sent by the app.</summary>
public sealed class ReportWindow
{
    public static void Show(Adw.Application app, Func<bool> setupDone, Func<IEnumerable<string>>? known = null)
    {
        var done = setupDone();
        var facts = ReportInfo.Facts(done);
        var report = ReportInfo.Text(done, known?.Invoke());
        var win = Adw.Window.New(); win.SetApplication(app); win.SetTitle("Report a Problem"); win.SetDefaultSize(620, 640);
        var root = Adw.ToolbarView.New(); root.AddTopBar(Adw.HeaderBar.New());
        var box = Gtk.Box.New(Gtk.Orientation.Vertical, 10); box.SetMarginTop(6); box.SetMarginBottom(20); box.SetMarginStart(24); box.SetMarginEnd(24);
        var title = Gtk.Label.New("Report a Problem"); title.AddCssClass("title-2"); title.SetHalign(Gtk.Align.Start); box.Append(title);
        var sub = Gtk.Label.New("Check the details below. Nothing is sent until you choose to."); sub.AddCssClass("dim-label"); sub.SetHalign(Gtk.Align.Start); sub.SetWrap(true); box.Append(sub);
        var view = Gtk.TextView.New(); view.SetEditable(false); view.SetCursorVisible(false); view.SetMonospace(true); view.SetWrapMode(Gtk.WrapMode.None);
        view.SetLeftMargin(10); view.SetRightMargin(10); view.SetTopMargin(8); view.SetBottomMargin(8); view.GetBuffer().SetText(report, -1); view.SetName("report-text");
        var scroll = Gtk.ScrolledWindow.New(); scroll.SetChild(view); scroll.SetVexpand(true); scroll.AddCssClass("card"); box.Append(scroll);
        var status = Gtk.Label.New(""); status.AddCssClass("dim-label"); status.SetHalign(Gtk.Align.Start); status.SetWrap(true); status.SetName("report-status"); box.Append(status);
        void Copy(string t) { try { win.GetClipboard().SetText(t); } catch (Exception e) { Env.Log("report: the clipboard was not available: " + e.GetType().Name); } }
        var row = Gtk.Box.New(Gtk.Orientation.Horizontal, 10); row.SetHalign(Gtk.Align.Start);
        var primary = Gtk.Button.NewWithLabel(ReportSenders.Primary.Label); primary.AddCssClass("suggested-action"); primary.AddCssClass("pill");
        primary.OnClicked += (_, _) => status.SetLabel(ReportSenders.Primary.Send(facts, report, Copy) ?? ReportSenders.Primary.Done);
        var second = Gtk.Button.NewWithLabel(ReportSenders.Secondary.Label); second.AddCssClass("pill");
        second.OnClicked += (_, _) => status.SetLabel(ReportSenders.Secondary.Send(facts, report, Copy) ?? ReportSenders.Secondary.Done);
        var copy = Gtk.Button.NewWithLabel("Copy"); copy.AddCssClass("pill"); copy.OnClicked += (_, _) => { Copy(report); status.SetLabel("Copied"); };
        row.Append(primary); row.Append(second); row.Append(copy); box.Append(row);
        root.SetContent(box); win.SetContent(root); win.Present();
    }
}

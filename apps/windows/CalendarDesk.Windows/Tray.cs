using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Linq;
using System.Reflection;
using System.Windows.Forms;
using CalendarDesk.Core;

namespace CalendarDesk.Windows;

/// <summary>The tray (notification area) icon: the calendar mark with a lightning bolt; the idle umbrella and moon; the reminder glow and red.</summary>
public static class TrayIcons
{
    public enum Kind { Mark, Umbrella, Moon, Glow, Red, RedDim }

    public static Kind For(string symbol) => symbol switch { "beach.umbrella.fill" => Kind.Umbrella, "moon.stars.fill" => Kind.Moon, _ => Kind.Mark };

    public static Icon Make(Kind kind, bool darkTaskbar, int size)
    {
        using var bmp = new Bitmap(size, size, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality; g.Clear(Color.Transparent);
            Draw(g, kind, darkTaskbar, size);
        }
        var h = bmp.GetHicon();
        try { using var tmp = Icon.FromHandle(h); return (Icon)tmp.Clone(); } finally { DestroyIcon(h); }
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);

    static PointF[] Bolt(float s, float ox, float oy, float w, float h) => new[]
    {
        new PointF(ox + w * 0.58f, oy), new PointF(ox + w * 0.12f, oy + h * 0.58f), new PointF(ox + w * 0.46f, oy + h * 0.58f),
        new PointF(ox + w * 0.36f, oy + h), new PointF(ox + w * 0.88f, oy + h * 0.36f), new PointF(ox + w * 0.54f, oy + h * 0.36f),
    };

    static void Draw(Graphics g, Kind kind, bool dark, int size)
    {
        float s = size / 16f;
        var ink = dark ? Color.FromArgb(245, 245, 247) : Color.FromArgb(28, 28, 32);
        switch (kind)
        {
            case Kind.Umbrella:
                {
                    using var pen = new Pen(ink, 1.3f * s);
                    using var fill = new SolidBrush(ink);
                    g.FillPie(fill, 1.5f * s, 2.5f * s, 13f * s, 11f * s, 180, 180);
                    g.DrawLine(pen, 8 * s, 7.5f * s, 8 * s, 13.2f * s);
                    g.DrawArc(pen, 6 * s, 11.2f * s, 2f * s, 2.4f * s, 0, 180);
                    break;
                }
            case Kind.Moon:
                {
                    using var fill = new SolidBrush(ink);
                    using var path = new GraphicsPath();
                    path.AddEllipse(2.5f * s, 2.5f * s, 11f * s, 11f * s);
                    using var cut = new GraphicsPath(); cut.AddEllipse(6f * s, 0.5f * s, 10f * s, 10f * s);
                    using var r1 = new Region(path); r1.Exclude(cut);
                    g.FillRegion(fill, r1);
                    g.FillEllipse(fill, 10.4f * s, 9.6f * s, 1.8f * s, 1.8f * s);
                    g.FillEllipse(fill, 12.6f * s, 6.4f * s, 1.3f * s, 1.3f * s);
                    break;
                }
            default:
                {
                    Color body = kind switch { Kind.Glow => Color.FromArgb(121, 97, 227), Kind.Red => Color.FromArgb(229, 52, 47), Kind.RedDim => Color.FromArgb(150, 36, 34), _ => Color.Empty };
                    var rect = new RectangleF(1.6f * s, 2.6f * s, 12.8f * s, 12f * s);
                    using var path = Rounded(rect, 3f * s);
                    if (!body.IsEmpty)
                    {
                        using var b = new SolidBrush(body); g.FillPath(b, path);
                        using var white = new SolidBrush(Color.White);
                        g.FillPolygon(white, Bolt(s, 4.6f * s, 4.6f * s, 6.8f * s, 8f * s));
                        using var ring = new Pen(Color.White, 1.2f * s);
                        g.DrawLine(ring, 5 * s, 1.2f * s, 5 * s, 3.6f * s); g.DrawLine(ring, 11 * s, 1.2f * s, 11 * s, 3.6f * s);
                    }
                    else
                    {
                        using var pen = new Pen(ink, 1.25f * s);
                        g.DrawPath(pen, path);
                        g.DrawLine(pen, 1.6f * s, 5.6f * s, 14.4f * s, 5.6f * s);
                        g.DrawLine(pen, 5 * s, 1.2f * s, 5 * s, 3.6f * s); g.DrawLine(pen, 11 * s, 1.2f * s, 11 * s, 3.6f * s);
                        using var fill = new SolidBrush(ink);
                        g.FillPolygon(fill, Bolt(s, 5.1f * s, 6.5f * s, 5.8f * s, 6.8f * s));
                    }
                    break;
                }
        }
    }

    static GraphicsPath Rounded(RectangleF r, float rad)
    {
        var p = new GraphicsPath(); float d = rad * 2;
        p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90); p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure(); return p;
    }

    /// <summary>A small glyph (Segoe Fluent Icons) as a menu image.</summary>
    public static Bitmap GlyphImage(string glyph, Color color, int size)
    {
        var bmp = new Bitmap(size, size, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(bmp);
        g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit; g.Clear(Color.Transparent);
        using var font = new Font("Segoe Fluent Icons", size * 0.72f, FontStyle.Regular, GraphicsUnit.Pixel);
        using var f2 = font.Name == "Segoe Fluent Icons" ? font : new Font("Segoe MDL2 Assets", size * 0.72f, FontStyle.Regular, GraphicsUnit.Pixel);
        using var br = new SolidBrush(color);
        var sz = g.MeasureString(glyph, f2);
        g.DrawString(glyph, f2, br, (size - sz.Width) / 2 + 0.5f, (size - sz.Height) / 2 + 0.5f);
        return bmp;
    }
}

/// <summary>One event row of the tray menu: the row opens the event in the Calendar window, the Join pill at its right starts the call
/// (hold Alt or Shift while choosing the row to join from the keyboard).</summary>
sealed class EventRowItem : ToolStripMenuItem
{
    public Url? JoinUrl { get; }
    public Color PillBack, PillText;
    public EventRowItem(string text, Url? join) : base(text) { JoinUrl = join; Padding = new Padding(2, 3, join != null ? 62 : 2, 3); }

    Rectangle PillRect => new(Bounds.Width - 62, (Bounds.Height - 20) / 2, 52, 20);

    Point _last;
    protected override void OnMouseMove(MouseEventArgs e) { _last = e.Location; base.OnMouseMove(e); }
    protected override void OnMouseDown(MouseEventArgs e) { _last = e.Location; base.OnMouseDown(e); }

    /// <summary>True when the last mouse position over this row (hover or press) was on the Join pill. The click event comes after the menu
    /// has started to close, so the position is remembered from the mouse events before it.</summary>
    public bool MouseOnJoin() => JoinUrl != null && PillRect.Contains(_last);

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        if (JoinUrl == null) return;
        var g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        var r = PillRect;
        using var path = new GraphicsPath(); int d = 20;
        path.AddArc(r.X, r.Y, d, d, 90, 180); path.AddArc(r.Right - d, r.Y, d, d, 270, 180); path.CloseFigure();
        using (var b = new SolidBrush(PillBack)) g.FillPath(b, path);
        using var f = new Font("Segoe UI Variable Text", 8.5f, FontStyle.Bold);
        TextRenderer.DrawText(g, "Join", f, r, PillText, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
    }
}

/// <summary>Paints the tray menu light or dark with Windows 11 look: flat items, rounded corners (set on the window), no left margin.</summary>
sealed class MenuRenderer : ToolStripProfessionalRenderer
{
    readonly Theme.Palette _p;
    public MenuRenderer(Theme.Palette p) : base(new MenuColors(p)) { _p = p; RoundedEdges = false; }

    static Color D(System.Windows.Media.Color c) => Color.FromArgb(c.A, c.R, c.G, c.B);

    protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e)
    {
        if (e.Item is ToolStripSeparator || !e.Item.Enabled && e.Item.Tag as string == "header") return;
        var r = new Rectangle(4, 1, e.Item.Width - 8, e.Item.Height - 2);
        if (e.Item.Selected && e.Item.Enabled)
        {
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using var b = new SolidBrush(D(_p.Hover) is var c && _p.Dark ? Color.FromArgb(70, 255, 255, 255) : Color.FromArgb(18, 0, 0, 0));
            using var path = RoundedRect(r, 6); e.Graphics.FillPath(b, path);
        }
    }

    protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e) { using var b = new SolidBrush(D(_p.Card)); e.Graphics.FillRectangle(b, e.AffectedBounds); }
    protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e) { using var pen = new Pen(D(_p.Border)); e.Graphics.DrawRectangle(pen, 0, 0, e.ToolStrip.Width - 1, e.ToolStrip.Height - 1); }
    protected override void OnRenderImageMargin(ToolStripRenderEventArgs e) { }
    protected override void OnRenderSeparator(ToolStripSeparatorRenderEventArgs e)
    {
        using var pen = new Pen(D(_p.Border)); int y = e.Item.Height / 2; e.Graphics.DrawLine(pen, 10, y, e.Item.Width - 10, y);
    }
    protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e)
    {
        e.TextColor = !e.Item.Enabled ? D(_p.Secondary) : D(_p.Text);
        if (e.Item.Tag as string == "header") e.TextColor = D(_p.Secondary);
        if (e.Item.Tag as string == "link") e.TextColor = D(_p.Secondary);
        base.OnRenderItemText(e);
    }
    protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) { e.ArrowColor = D(_p.Secondary); base.OnRenderArrow(e); }

    static GraphicsPath RoundedRect(Rectangle r, int rad)
    {
        var p = new GraphicsPath(); int d = rad * 2;
        p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90); p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure(); return p;
    }

    sealed class MenuColors : ProfessionalColorTable
    {
        readonly Theme.Palette _p;
        public MenuColors(Theme.Palette p) { _p = p; UseSystemColors = false; }
        public override Color ToolStripDropDownBackground => D(_p.Card);
        public override Color MenuBorder => D(_p.Border);
        public override Color MenuItemBorder => Color.Transparent;
        public override Color MenuItemSelected => Color.Transparent;
        public override Color ImageMarginGradientBegin => D(_p.Card);
        public override Color ImageMarginGradientMiddle => D(_p.Card);
        public override Color ImageMarginGradientEnd => D(_p.Card);
        public override Color SeparatorDark => D(_p.Border);
        public override Color SeparatorLight => D(_p.Border);
    }
}

/// <summary>The tray icon with its menu and tooltip, driven by the AppModel (what to show) and the ReminderCenter (the signal).</summary>
public sealed class TrayController : IDisposable
{
    readonly AppModel _m;
    readonly ReminderCenter _rc;
    readonly NotifyIcon _ni = new();
    readonly ContextMenuStrip _menu = new();
    readonly System.Windows.Forms.Timer _breath = new() { Interval = 650 };
    readonly Dictionary<(TrayIcons.Kind, bool, int), Icon> _icons = new();
    bool _dim;
    string _lastKey = "";

    public Action? OnSettings { get; set; }
    public Action? OnReportProblem { get; set; }
    public Action? OnSendFeedback { get; set; }
    public Action? OnSignIn { get; set; }
    public Action? OnQuit { get; set; }

    public TrayController(AppModel m, ReminderCenter rc)
    {
        _m = m; _rc = rc;
        _menu.Opening += (_, e) => { try { _rc.BarClicked(); Rebuild(); _m.Poll(RefreshGate.Trigger.MenuOpen); e.Cancel = _menu.Items.Count == 0; } catch (Exception ex) { Env.Log("menu: " + ex); } };
        _menu.Closed += (_, e) => Env.Log("menu closed: " + e.CloseReason);
        _menu.Renderer = new MenuRenderer(Theme.Current());
        _menu.ShowImageMargin = true; _menu.ShowCheckMargin = false; _menu.Font = new Font("Segoe UI Variable Text", 9.5f);
        _menu.Name = "CalendarDeskMenu";
        _menu.HandleCreated += (_, _) => Ui.RoundCornersHandle(_menu.Handle);
        _menu.VisibleChanged += (_, _) => { if (_menu.Visible) Ui.RoundCornersHandle(_menu.Handle); };
        _ni.ContextMenuStrip = _menu;
        _ni.MouseUp += (_, e) => { if (e.Button == MouseButtons.Left) { _rc.BarClicked(); ShowMenu(); } };
        _ni.Text = "Calendar Desk";
        _breath.Tick += (_, _) => { _dim = !_dim; Refresh(); };
        Refresh();
        _ni.Visible = true;
    }

    public void ShowMenu()
    {
        // NotifyIcon opens its menu only for the right button; the left button asks for the same thing
        typeof(NotifyIcon).GetMethod("ShowContextMenu", BindingFlags.Instance | BindingFlags.NonPublic)?.Invoke(_ni, null);
    }

    public ContextMenuStrip Menu => _menu;
    public NotifyIcon Notify => _ni;

    Icon IconFor(TrayIcons.Kind k)
    {
        int size = SystemInformation.SmallIconSize.Width; bool dark = Theme.TaskbarDark;
        if (!_icons.TryGetValue((k, dark, size), out var ic)) _icons[(k, dark, size)] = ic = TrayIcons.Make(k, dark, size);
        return ic;
    }

    /// <summary>Icon and tooltip: the reminder signal while it runs, else the next meeting.</summary>
    public void Refresh()
    {
        var look = _m.Look;
        var o = _rc.Output;
        string text = look.Text.Replace(BarText.IsolateStart, "").Replace(BarText.IsolateEnd, "");
        TrayIcons.Kind kind = TrayIcons.For(look.Symbol);
        string tip = text.Length == 0 ? "Calendar Desk" + (look.Tooltip != null ? ": " + look.Tooltip : "") : "Calendar Desk: " + text;
        if (o.Signal != BarSignal.None)
        {
            tip = "Calendar Desk: " + (o.BarTitle ?? text).Replace(BarText.IsolateStart, "").Replace(BarText.IsolateEnd, "");
            kind = o.Signal == BarSignal.Glow ? TrayIcons.Kind.Glow : (o.Signal == BarSignal.NowBreathing && _dim ? TrayIcons.Kind.RedDim : TrayIcons.Kind.Red);
            if (o.Signal == BarSignal.NowBreathing) { if (!_breath.Enabled) _breath.Start(); } else _breath.Stop();
        }
        else { _breath.Stop(); _dim = false; }
        var key = kind + "|" + tip + "|" + Theme.TaskbarDark;
        if (key == _lastKey) return;
        _lastKey = key;
        _ni.Icon = IconFor(kind);
        _ni.Text = tip.Length > 120 ? tip[..119] + "…" : tip;
    }

    /// <summary>A menu would read an ampersand as a keyboard mnemonic: it is doubled.</summary>
    static string Esc(string s) => s.Replace("&", "&&");

    static string Shortcut(string key) => key switch { "," => "Ctrl+,", "" => "", _ => "Ctrl+" + key.ToUpperInvariant() };

    void Rebuild()
    {
        var p = Theme.Current();
        _menu.Renderer = new MenuRenderer(p);
        _menu.BackColor = System.Drawing.Color.FromArgb(p.Card.R, p.Card.G, p.Card.B);
        _menu.MinimumSize = new Size((int)(400 * _menu.DeviceDpi / 96.0), 0);
        foreach (var i in _menu.Items.Cast<ToolStripItem>().ToList()) i.Dispose();   // a copy: Dispose takes the item out of the collection
        _menu.Items.Clear();
        var fg = System.Drawing.Color.FromArgb(p.Text.R, p.Text.G, p.Text.B);
        var sec = System.Drawing.Color.FromArgb(p.Secondary.R, p.Secondary.G, p.Secondary.B);
        int icon = (int)(16 * _menu.DeviceDpi / 96.0);
        foreach (var e in _m.Menu())
        {
            if (e.IsAlternate) continue;   // the Alt version of a row: here Alt-click on the row does the same
            if (e.Separator) { _menu.Items.Add(new ToolStripSeparator()); continue; }
            if (e.Header) { _menu.Items.Add(new ToolStripMenuItem(Esc(e.Title)) { Enabled = false, Tag = "header", Font = new Font(_menu.Font, FontStyle.Bold) }); continue; }
            if (!e.Enabled) { _menu.Items.Add(new ToolStripMenuItem(Esc(e.Title)) { Enabled = false, Tag = e.Title.StartsWith("  ") ? "quiet" : null }); continue; }
            ToolStripMenuItem item;
            if (e.IsEventRow)
            {
                var row = new EventRowItem(Esc(e.Title), e.JoinUrl) { PillBack = System.Drawing.Color.FromArgb(p.Accent.R, p.Accent.G, p.Accent.B), PillText = System.Drawing.Color.White };
                if (e.Who != null && e.ColorHex != null) row.Image = Dot(e.ColorHex, icon);
                item = row;
                item.AccessibleDescription = e.Spoken;
                item.Click += (_, _) =>
                {
                    bool joinKey = (Control.ModifierKeys & (Keys.Alt | Keys.Shift)) != 0;
                    if (e.JoinUrl != null && (row.MouseOnJoin() || joinKey)) _m.Pwa.OpenLink(e.JoinUrl);
                    else _m.Pwa.OpenInCalendarApp(e.Target);
                };
            }
            else
            {
                item = new ToolStripMenuItem(Esc(e.Title));
                if (e.Indent > 0) { item.Padding = new Padding(22, 2, 2, 2); item.Tag = "link"; item.Font = new Font(_menu.Font.FontFamily, 9f); }
                if (e.Icon != null) item.Image = TrayIcons.GlyphImage(Ui.Glyph(e.Icon), e.Indent > 0 ? sec : fg, icon);
                if (e.Tooltip != null) item.ToolTipText = e.Tooltip;
                var entry = e;
                item.Click += (_, _) => Act(entry);
                if (e.Key.Length > 0) { item.ShowShortcutKeys = true; item.ShortcutKeyDisplayString = Shortcut(e.Key); }
            }
            _menu.Items.Add(item);
            if (e.Action == MenuAction.ReportProblem)   // Send Feedback… right under Report a Problem…
            {
                var fb = new ToolStripMenuItem(Esc("Send Feedback…")) { Name = "SendFeedback" };
                if (e.Icon != null) fb.Image = TrayIcons.GlyphImage(Ui.Glyph("bubble.left"), e.Indent > 0 ? sec : fg, icon);
                fb.Click += (_, _) => OnSendFeedback?.Invoke();
                _menu.Items.Add(fb);
            }
        }
    }

    static Bitmap Dot(string hex, int size)
    {
        var bmp = new Bitmap(size, size); using var g = Graphics.FromImage(bmp); g.SmoothingMode = SmoothingMode.AntiAlias;
        System.Drawing.Color c; try { c = ColorTranslator.FromHtml(hex); } catch (Exception e) when (e is ArgumentException or FormatException) { c = System.Drawing.Color.Gray; }
        using var b = new SolidBrush(c); g.FillEllipse(b, size * 0.24f, size * 0.24f, size * 0.52f, size * 0.52f); return bmp;
    }

    void Act(MenuEntry e)
    {
        switch (e.Action)
        {
            case MenuAction.OpenEvent: _m.Pwa.OpenInCalendarApp(e.Target); break;
            case MenuAction.Join: if (e.JoinUrl != null) _m.Pwa.OpenLink(e.JoinUrl); break;
            case MenuAction.OpenLink: if (e.Target != null) _m.Pwa.OpenLink(e.Target); break;
            case MenuAction.OpenCalendar: _m.Pwa.OpenInCalendarApp(null); break;
            case MenuAction.Refresh: if (!_m.Poll(RefreshGate.Trigger.Manual)) { _m.RefusedRefresh = true; } break;
            case MenuAction.SignIn: OnSignIn?.Invoke(); break;
            case MenuAction.TurnOnLive: LiveSetting.Set(_m.Ctx, true); _m.Poll(RefreshGate.Trigger.Setup); break;
            case MenuAction.CheckForUpdates: UpdateDialog.Show(); break;   // no self-update: says how to update and offers the releases page
            case MenuAction.Settings: OnSettings?.Invoke(); break;
            case MenuAction.ReportProblem: OnReportProblem?.Invoke(); break;
            case MenuAction.Quit: OnQuit?.Invoke(); break;
        }
    }

    public void Dispose() { _breath.Stop(); _ni.Visible = false; _ni.Dispose(); _menu.Dispose(); foreach (var i in _icons.Values) i.Dispose(); }
}

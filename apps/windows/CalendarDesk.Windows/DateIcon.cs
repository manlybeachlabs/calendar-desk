using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace CalendarDesk.Windows;

/// <summary>Today's date as the icon of the Calendar window: the same picture as the Mac's Dock icon (a calendar tile, a purple band with the
/// weekday in capitals, the day as large as fits below it), light and dark. English weekday so it never depends on the PC's language.</summary>
public static class DateIcon
{
    public static (string Weekday, string Day) Parts(DateTime date) =>
        (date.ToString("ddd", CultureInfo.InvariantCulture).ToUpperInvariant(), date.Day.ToString(CultureInfo.InvariantCulture));

    static Color Hex(uint v, byte a = 255) => Color.FromArgb(a, (byte)(v >> 16), (byte)(v >> 8), (byte)v);
    static LinearGradientBrush Grad(Color top, Color bottom) => new(top, bottom, 90);

    /// <summary>The sizes of the .ico: the taskbar uses 24 or 32 at normal scale, larger at high DPI; 256 for the Start menu.</summary>
    public static readonly int[] Sizes = { 16, 20, 24, 32, 40, 48, 64, 256 };

    public static BitmapSource Render(DateTime date, bool dark, int size)
    {
        var (wd, day) = Parts(date);
        var bodyTop = dark ? Hex(0x302E42) : Hex(0xFFFFFF); var bodyBottom = dark ? Hex(0x222131) : Hex(0xF4F4FA);
        var purpleTop = dark ? Hex(0x7961E3) : Hex(0x6450D5); var purpleBottom = dark ? Hex(0x4D36B6) : Hex(0x34218F);
        var border = dark ? Hex(0x393847) : Hex(0xE4E3F0); var ink = dark ? Hex(0xF7F7FC) : Hex(0x18243A);
        // the drawing is made on a 1024 grid, like the Mac artwork; small sizes use the whole tile (no margin) so the letters stay readable
        double k = size / 1024.0; bool small = size <= 48;
        double m = small ? 24 : 100, w = 1024 - 2 * m, radius = small ? 150 : 185;
        double bandBottom = m + w * (small ? 0.34 : 0.359);
        var dv = new DrawingVisual();
        using (var dc = dv.RenderOpen())
        {
            dc.PushTransform(new ScaleTransform(k, k));
            var tile = new Rect(m, m, w, w);
            var tileGeo = new RectangleGeometry(tile, radius, radius);
            dc.DrawGeometry(Grad(bodyTop, bodyBottom), new Pen(new SolidColorBrush(border), small ? 0 : 2), tileGeo);
            dc.PushClip(tileGeo);
            dc.DrawRectangle(Grad(purpleTop, purpleBottom), null, new Rect(m, m, w, bandBottom - m));
            dc.Pop();
            var tf = new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.ExtraBold, FontStretches.Normal);
            var tfDay = new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal);
            double wdSize = small ? 250 : 196;
            var wdText = new FormattedText(wd, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, tf, wdSize, Brushes.White, 1.0);
            if (wdText.Width > w * 0.92) wdText.SetFontSize(wdSize * w * 0.92 / wdText.Width);
            double bandMid = (m + bandBottom) / 2 + (small ? 4 : 8);
            dc.DrawText(wdText, new Point(m + w / 2 - wdText.Width / 2, bandMid - wdText.Height / 2));
            double daySize = small ? 620 : 440;
            var dayText = new FormattedText(day, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, tfDay, daySize, new SolidColorBrush(ink), 1.0);
            double maxW = w * 0.88; if (dayText.Width > maxW) dayText.SetFontSize(daySize * maxW / dayText.Width);
            double bodyMid = (bandBottom + m + w) / 2;
            dc.DrawText(dayText, new Point(m + w / 2 - dayText.Width / 2, bodyMid - dayText.Height / 2 + 6));
            dc.Pop();
        }
        var bmp = new RenderTargetBitmap(size, size, 96, 96, PixelFormats.Pbgra32);
        bmp.Render(dv); bmp.Freeze();
        return bmp;
    }

    public static byte[] Png(BitmapSource s) { var e = new PngBitmapEncoder(); e.Frames.Add(BitmapFrame.Create(s)); using var ms = new MemoryStream(); e.Save(ms); return ms.ToArray(); }

    /// <summary>A .ico with every size as an embedded PNG (Windows Vista and later read these).</summary>
    public static byte[] Ico(DateTime date, bool dark)
    {
        var pngs = new List<(int Size, byte[] Data)>();
        foreach (var s in Sizes) pngs.Add((s, Png(Render(date, dark, s))));
        using var ms = new MemoryStream(); using var w = new BinaryWriter(ms);
        w.Write((ushort)0); w.Write((ushort)1); w.Write((ushort)pngs.Count);
        int offset = 6 + 16 * pngs.Count;
        foreach (var (size, data) in pngs)
        {
            w.Write((byte)(size >= 256 ? 0 : size)); w.Write((byte)(size >= 256 ? 0 : size)); w.Write((byte)0); w.Write((byte)0);
            w.Write((ushort)1); w.Write((ushort)32); w.Write(data.Length); w.Write(offset); offset += data.Length;
        }
        foreach (var (_, data) in pngs) w.Write(data);
        w.Flush(); return ms.ToArray();
    }
}

using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Threading;
using CalendarDesk.Core;

namespace CalendarDesk.Windows;

/// <summary>Keeps today's date on the icon of the Calendar window: the .ico of the web app's shortcuts (Start menu entry, taskbar pin) is replaced and
/// Windows is told, so the taskbar button shows the weekday and the day (about a second later, no restart). It runs at start, at midnight,
/// when the PC wakes from sleep or the session unlocks, when Windows switches between light and dark, and every 30 seconds as a safety net
/// (cheap: nothing is written unless the date, the theme or a shortcut's icon differs).</summary>
public sealed class DateIconService
{
    readonly AppModel _m;
    readonly object _gate = new();
    DispatcherTimer? _midnight, _tick;
    System.Collections.Generic.List<string> _links = new();
    int _ticks;
    public DateIconService(AppModel m) { _m = m; }

    /// <summary>The first midnight after <paramref name="now"/> in <paramref name="zone"/>.</summary>
    public static DateTimeOffset NextMidnight(DateTimeOffset now, TimeZoneInfo zone)
    {
        var local = TimeZoneInfo.ConvertTime(now, zone).DateTime.Date.AddDays(1);
        var unspecified = DateTime.SpecifyKind(local, DateTimeKind.Unspecified);
        if (zone.IsInvalidTime(unspecified)) unspecified = unspecified.AddHours(1);   // a day that starts in a clock gap
        var off = zone.IsAmbiguousTime(unspecified) ? zone.GetAmbiguousTimeOffsets(unspecified).Max() : zone.GetUtcOffset(unspecified);
        return new DateTimeOffset(unspecified, off);
    }

    public static string IconFileName(DateTime date, bool dark) => $"date-{date:yyyy-MM-dd}-{(dark ? "dark" : "light")}.ico";
    string IconDir => Path.Combine(_m.Ctx.ConfigDir, "icons");

    /// <summary>Starts the timers (UI thread) and the first refresh.</summary>
    public void Start()
    {
        _tick = new DispatcherTimer { Interval = TimeSpan.FromSeconds(30) }; _tick.Tick += (_, _) => Refresh(rescan: ++_ticks % 20 == 0);   // the shortcuts are searched again every 10 minutes, the known ones checked every 30 seconds
        _tick.Start();
        ScheduleMidnight();
        Refresh();
    }

    void ScheduleMidnight()
    {
        _midnight?.Stop();
        var wait = NextMidnight(_m.Ctx.Now, _m.Ctx.Zone) - _m.Ctx.Now + TimeSpan.FromMilliseconds(500);
        if (wait > TimeSpan.FromHours(25)) wait = TimeSpan.FromHours(25);
        _midnight = new DispatcherTimer { Interval = wait };
        _midnight.Tick += (_, _) => { _midnight!.Stop(); Refresh(); ScheduleMidnight(); };
        _midnight.Start();
    }

    /// <summary>After sleep, unlock or a theme change: timers may have been missed, so the midnight timer is set again too.</summary>
    public void Changed() { ScheduleMidnight(); Refresh(); }

    /// <summary>Applies today's icon, off the UI thread.</summary>
    public void Refresh() => Refresh(rescan: true);
    void Refresh(bool rescan) => Task.Run(() => { try { Apply(rescan); } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Runtime.InteropServices.COMException or InvalidOperationException) { Env.Log("date icon: " + e.GetType().Name); } });

    /// <summary>True when something changed. Needs the Calendar window's web app (before that there is nothing to change).</summary>
    public bool Apply(bool rescan = true)
    {
        lock (_gate)
        {
            if (_m.Pwa.Site() is not { } site) return false;
            var sw = Stopwatch.StartNew();
            var date = _m.Ctx.ToLocal(_m.Ctx.Now).Date; bool dark = Theme.TaskbarDark;
            Directory.CreateDirectory(IconDir);
            var file = Path.Combine(IconDir, IconFileName(date, dark));
            if (!File.Exists(file)) WpfRun.OnSta(() => File.WriteAllBytes(file, DateIcon.Ico(date, dark)));
            bool changed = false, allDone = true;
            if (rescan || _links.Count == 0 || _links.Any(l => !File.Exists(l))) _links = WindowIcon.LinksOf(site.Id);
            foreach (var lnk in _links)
            {
                try
                {
                    if (string.Equals(WindowIcon.ReadLink(lnk).Icon, file, StringComparison.OrdinalIgnoreCase)) continue;
                    WindowIcon.SetLinkIcon(lnk, file); changed = true;
                }
                catch (Exception e) when (e is System.Runtime.InteropServices.COMException or IOException or UnauthorizedAccessException) { allDone = false; Env.Log("date icon: a shortcut could not be changed"); }
            }
            if (changed)
            {
                WindowIcon.NotifyIconsChanged();
                Env.Log($"date icon: {date:yyyy-MM-dd} {(dark ? "dark" : "light")} applied in {sw.ElapsedMilliseconds} ms");
            }
            if (changed && allDone)   // yesterday's file stays while any shortcut still points at it
            {
                foreach (var old in Directory.EnumerateFiles(IconDir, "date-*.ico").Where(f => !string.Equals(f, file, StringComparison.OrdinalIgnoreCase)))
                { try { File.Delete(old); } catch (IOException) { } }
            }
            return changed;
        }
    }
}

/// <summary>WPF drawing needs an STA thread; the date icon is made on a worker thread, so it gets its own.</summary>
static class WpfRun
{
    public static void OnSta(Action a)
    {
        Exception? err = null;
        var t = new System.Threading.Thread(() => { try { a(); } catch (Exception e) { err = e; } }); t.SetApartmentState(System.Threading.ApartmentState.STA); t.Start(); t.Join();
        if (err != null) throw new InvalidOperationException("drawing failed", err);
    }
}

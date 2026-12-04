using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using CalendarDesk.Core;

namespace CalendarDesk.Windows;

/// <summary>The app's state: the calendars, what was last read, and the reads themselves. One per process. UI code calls it on the UI thread;
/// the reads run on a worker and report back through <see cref="Changed"/> (raised on the thread that created the model's dispatcher).</summary>
public sealed class AppModel
{
    public CoreContext Ctx { get; }
    public CalendarRegistry Registry { get; }
    public Pwa Pwa { get; }
    public Requirements Requirements { get; }
    public RefreshGate Gate { get; } = new();

    /// <summary>The meetings of the last good read (or the saved list from before the restart) and how the last read went.</summary>
    public MeetingState State { get; }
    public List<Event> Events { get; private set; } = new();
    public List<Event> LoadedRaw => State.Raw;
    public DateTimeOffset? LastUpdated => State.LastUpdated;
    public string? LastError => State.LastError;
    public string? Source => State.Source;
    public bool Offline => State.Offline;
    public DateTimeOffset? LastLiveRead { get; private set; }
    public bool RefusedRefresh { get; set; }
    public bool? SetUpOverride { get; set; }

    /// <summary>Raised on the UI thread after a read or a tick change.</summary>
    public event Action? Changed;
    readonly SynchronizationContext? _ui;

    public AppModel()
    {
        Ctx = Env.MakeContext();
        Directory.CreateDirectory(Ctx.ConfigDir);
        Registry = new CalendarRegistry(Ctx);
        if (Env.Get("NEXTCAL_ICS_FILES") is { } files) Registry.Fake = FakeAccounts.Parse(files);
        State = new MeetingState(Ctx);
        State.Restore(SavedMeetings.Load(Ctx), Registry);   // the list of the last good read shows at once, also with no network
        Events = Registry.ApplyCalendarChoices(State.Raw);
        Pwa = new Pwa(Ctx);
        Requirements = new Requirements(Pwa);
        _ui = SynchronizationContext.Current;
    }

    // ---- the first-run flag ----
    string FirstRunFlag => Path.Combine(Ctx.ConfigDir, "first-run-done");
    public bool SetUpDone => File.Exists(FirstRunFlag);
    public bool SetUpPending => SetUpOverride ?? !SetUpDone;
    public void MarkSetUpDone() { PrivateFile.Write(Ctx, FirstRunFlag, "done\n"); }

    /// <summary>Providers in priority order. Live (the Calendar window's Google session) first when its profile exists and live updates are on;
    /// the private calendar address is the fallback. NEXTCAL_ICS_FILE forces that file only; NEXTCAL_ICS_FILES the fake accounts.</summary>
    public List<IEventProvider> Providers()
    {
        if (Registry.Fake != null) return new() { new FakeIcsFilesProvider(Registry) };
        var p = new List<IEventProvider>();
        var forced = Env.Get("NEXTCAL_ICS_FILE");
        var fakeLive = Env.Get("NEXTCAL_FAKE_HTTP_STATUS") != null;
        if (forced == null && LiveSetting.IsOn(Ctx) && (BrowserSessionProvider.HasProfile(Pwa) || fakeLive)) p.Add(new BrowserSessionProvider(Pwa, Registry));
        if (IcsSource() is { } s) p.Add(new IcsProvider(s));
        return p;
    }

    string IcsUrlFile => Path.Combine(Ctx.ConfigDir, "ics-url.txt");
    public string? IcsSource()
    {
        if (Env.Get("NEXTCAL_ICS_FILE") is { } f) return f;
        try { var t = File.ReadAllText(IcsUrlFile).Trim(); return t.Length == 0 ? null : t; } catch (IOException) { return null; }
    }
    public void SetIcsSource(string? s) { if (string.IsNullOrWhiteSpace(s)) { try { File.Delete(IcsUrlFile); } catch (IOException) { } } else PrivateFile.Write(Ctx, IcsUrlFile, s.Trim() + "\n"); }

    /// <summary>One read, with the live guard: after three refusals live mode pauses for an hour and the private address takes over.</summary>
    public LoadResult Read()
    {
        var (from, to) = Loader.Window(Ctx);
        var providers = Providers();
        bool hasAddress = providers.Any(p => p is IcsProvider);
        var errors = new List<string>(); string? liveNote = null; var kinds = new FailureKinds();
        foreach (var p in providers)
        {
            bool live = p is BrowserSessionProvider;
            var guard = LiveGuard.Load(Ctx);
            if (live && guard.IsPaused(Ctx.Now))
            {
                liveNote = hasAddress ? Plain.PausedWithAddress : Plain.PausedUntil(Formats.Time(Ctx, guard.PausedUntil ?? Ctx.Now));
                errors.Add(liveNote); continue;
            }
            try
            {
                var raw = p.Fetch(Ctx, from, to);
                var events = Registry.ApplyCalendarChoices(raw);
                if (live) { guard.RecordSuccess(); guard.Save(Ctx); }
                return new LoadResult(events, p.Name, errors, liveNote, raw);
            }
            catch (Exception e)
            {
                kinds.Add(e);
                Env.Log($"{p.Name}: {Loader.SafeErrorText(e, (p as IcsProvider)?.Source)}");
                if (live)
                {
                    int? status = e is LiveException { Kind: LiveErrorKind.Http } le ? le.Status : null;
                    bool paused = guard.RecordFailure(status, Ctx.Now); guard.Save(Ctx);
                    liveNote = paused ? (hasAddress ? Plain.PausedWithAddress : Plain.PausedUntil(Formats.Time(Ctx, guard.PausedUntil ?? Ctx.Now)))
                                      : (hasAddress ? Plain.LiveFailedWithAddress : Plain.Live(e));
                    errors.Add(paused ? liveNote : Plain.Live(e));
                }
                else errors.Add(Plain.Address(e));
            }
        }
        return kinds.Failed(errors, errors.LastOrDefault() ?? (LiveSetting.IsOn(Ctx) ? Plain.NoSource : Plain.LiveOff));
    }

    readonly ReadSlot _slot = new();

    /// <summary>Starts a read when the gate allows it. Returns false when it was turned away.</summary>
    public bool Poll(RefreshGate.Trigger trigger)
    {
        // while offline the person gets a retry every 30 seconds without the one-minute gate, like the timer
        if (trigger != RefreshGate.Trigger.Retry && !Gate.Allow(trigger, Ctx.Now)) return false;
        // a retry (or the network coming back) that finds a read running reads once more when it ends: the menu is right within a minute
        if (!_slot.TryBegin(askAgain: trigger == RefreshGate.Trigger.Retry)) return true;
        Task.Run(() =>
        {
            LoadResult r; bool again;
            try { r = Read(); }
            catch (Exception e) { Env.Log("read failed: " + e.GetType().Name); r = new LoadResult(null, null, new() { Plain.LiveOther }, Plain.LiveOther); }
            finally { again = _slot.Finish(); }
            Post(() =>
            {
                State.Apply(r, Ctx.Now);
                Events = Registry.ApplyCalendarChoices(State.Raw);
                if (r.Events != null && r.Problem == null && r.Source == "calendar-app") LastLiveRead = Ctx.Now;
                RefusedRefresh = false;
                Changed?.Invoke();
                if (again) Poll(RefreshGate.Trigger.Retry);
            });
        });
        return true;
    }

    /// <summary>A calendar was ticked or unticked in Settings: meetings of an unticked calendar leave at once from the data already loaded;
    /// a tick asks for a read.</summary>
    public void CalendarTicked(bool on)
    {
        Events = Registry.ApplyCalendarChoices(State.Raw);
        Changed?.Invoke();
        if (on) Poll(RefreshGate.Trigger.Setup);
    }

    /// <summary>Runs on the UI thread (the context the model was made on) so windows can be touched from Changed.</summary>
    public void Post(Action a) { if (_ui != null) _ui.Post(_ => a(), null); else a(); }

    // ---- what the tray shows ----
    public MenuInput MenuInput => new()
    {
        Events = Events, LastUpdated = LastUpdated, LastError = LastError, Offline = Offline, Source = Source, SetUpPending = SetUpPending, RefusedRefresh = RefusedRefresh,
        HeightBudget = Env.Get("NEXTCAL_SCREEN_HEIGHT") is { } h && double.TryParse(h, out var d) ? d : null,
    };
    public BarLook Look => MenuBuilder.Look(Ctx, MenuInput);
    public List<MenuEntry> Menu() => MenuBuilder.WithReportItem(MenuBuilder.Build(Ctx, Registry, MenuInput));
}

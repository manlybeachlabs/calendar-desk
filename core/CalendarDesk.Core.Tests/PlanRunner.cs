using System.Globalization;
using CalendarDesk.Core;

namespace CalendarDesk.Core.Tests;

/// <summary>The reminder rules driven with a fake clock, printed as text (the Mac app's --reminder-plan --steps). Step language:
/// HH:MM[:SS] | A..B/20s | notice join|open|dismiss [N] | notice dismiss-all | notice details [N] | full join|open [N] | full dismiss|snooze|settings|link |
/// key return|2|3|esc|s[@secs] | click-bar | display-sleep|display-wake|lock|unlock | mic-on|mic-off | settings k=v... | settings-file damaged|delete |
/// label calendar=X account=Y | shortcut[@HH:MM:SS] | shortcut-taken | settings shortcut=KEYS|off | reload FILE | relaunch. An action may end with @HH:MM:SS.</summary>
public static class PlanRunner
{
    static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

    public static List<string> Run(Scenario s, string stepsText, bool logLines = false)
    {
        var ctx = s.Ctx;
        var steps = stepsText.Split(new[] { ';', '\n' }).Select(x => { var t = x; var h = t.IndexOf('#'); if (h >= 0) t = t[..h]; return t.Trim(); }).Where(x => x.Length > 0).ToList();
        var o = new List<string>();
        var openLog = new List<string>();
        var day = ctx.StartOfDay(s.BaseNow);
        var clock = s.BaseNow;
        var settings = ReminderSettingsStore.Load(ctx);
        var engine = new ReminderEngine(ctx, s.Registry, ReminderStateStore.Load(ctx));
        var env = new ReminderEnv();
        var events = new List<Event>();
        (string Calendar, string Account)? label = null;
        var lease = new ShortcutLease();
        bool shortcutLine = false, takenNext = false;

        string Tf(DateTimeOffset t) => ctx.ToLocal(t).ToString("HH:mm:ss", Inv);

        void Load()
        {
            var r = s.Load();
            events = Annotate(s, r.Events ?? new());
            if (label is { } l) events = events.Select(e => e with { Origin = e.Origin with { CalendarName = l.Calendar, Account = l.Account } }).ToList();
        }
        DateTimeOffset? ParseTime(string t)
        {
            var p = t.Split(':').Select(x => double.TryParse(x, NumberStyles.Float, Inv, out var d) ? (double?)d : null).Where(x => x.HasValue).Select(x => x!.Value).ToArray();
            if (p.Length < 2) return null;
            return day.AddSeconds(p[0] * 3600 + p[1] * 60 + (p.Length > 2 ? p[2] : 0));
        }
        static string RowText(ReminderRow r) => $"{r.Title} ({r.Detail}) \"{r.Pill}\" " + (r.Service != null ? $"[Join {r.Service}]" : "[Open Event, No call link]");

        void Show(string header, List<string>? extra = null)
        {
            var outp = engine.Evaluate(clock, events, settings, env);
            if (engine.TakeStateChanged()) ReminderStateStore.Save(ctx, engine.State);
            o.Add($"{Tf(clock)}{(header.Length == 0 ? "" : " " + header)}");
            foreach (var l in extra ?? new()) o.Add($"    {l}");
            var rows = outp.Notice.Select(RowText).ToList();
            if (outp.NoticeMore > 0) rows.Add($"+{outp.NoticeMore} more · open the menu");
            o.Add("    notice: " + (rows.Count == 0 ? "-" : string.Join(" | ", rows)) + (rows.Count > 1 || outp.NoticeMore > 0 ? "   [Dismiss All]" : (rows.Count == 0 ? "" : "   [Dismiss]")));
            var bar = outp.Signal == BarSignal.None ? "none (usual title)" : $"{outp.Signal.Name()} \"{(outp.BarTitle ?? "").Replace(BarText.IsolateStart, "").Replace(BarText.IsolateEnd, "")}\"";
            string full = "-";
            if (outp.Full is { } c)
            {
                full = (c.Rows.Count > 1 ? $"{c.Rows.Count} MEETINGS STARTING NOW" : "STARTING NOW") + ": "
                    + string.Join(", ", c.Rows.Select((r, i) => $"{(i == 0 ? "return" : (i + 1).ToString())}={(r.Service != null ? "Join " + r.Service : "Open Event")} {r.Title}"))
                    + (c.More > 0 ? $", +{c.More} more · open the menu" : "") + "; esc=Dismiss" + (c.Rows.Count > 1 ? " All" : "") + (c.CanSnooze ? ", s=Snooze 1 minute" : "");
            }
            o.Add($"    bar: {bar}   full: {full}");
            // the join shortcut: held only while a reminder shows (REQ-KEY-01); a registration another app blocks is Taken (REQ-KEY-04)
            var act = lease.Step(JoinShortcut.ShouldHold(settings, outp), settings.JoinShortcut);
            if (act.Register != null) { lease.Result(!takenNext); takenNext = false; }
            if (shortcutLine)
                o.Add("    shortcut: " + (lease.Held is { } h ? $"held {h}" : lease.Taken is { } tk ? $"taken by another app (not stolen): {tk}" : settings.JoinShortcut == JoinShortcut.Off ? "off" : "free"));
            o.Add($"    sound: {outp.Sound ?? "-"}   next: " + (outp.Next is { } n ? $"{Tf(n.Date)} {n.What}" : "-"));
            foreach (var w in outp.Why) o.Add($"    why: {w}");
            if (logLines) foreach (var e in outp.Shown) o.Add("    log: " + ReminderLog.Line(e.Kind, e.Key, e.Scheduled, clock));
        }
        List<string> Opened() { var l = openLog.Select(x => $"opens: {x}").ToList(); openLog.Clear(); return l; }
        (ReminderRow, Event)? Target(string kind, int n)
        {
            var rows = kind == "full" ? (engine.LastOutput.Full?.Rows ?? new()) : engine.LastOutput.Notice;
            if (n < 1 || n > rows.Count) return null;
            return engine.Event(rows[n - 1].Key) is { } e ? (rows[n - 1], e) : null;
        }
        void Open(Event e, bool join)
        {
            if (join && s.Registry.AccountJoinUrl(e) is { } u) openLog.Add(Reports.OpenLink(u));
            else openLog.Add("calendar-app " + ((s.Registry.AccountPageUrl(e) ?? Links.WeekViewUrl(ctx, null, e.Start))?.AbsoluteString ?? "(bring to front)"));
        }

        Load();
        o.Add($"plan: {events.Count} events, settings {settings.Summary}");

        foreach (var raw in steps)
        {
            var step = raw; DateTimeOffset? at = null;
            var ai = step.LastIndexOf('@');
            if (ai >= 0 && step[(ai + 1)..].Contains(':') && ParseTime(step[(ai + 1)..]) is { } atd) { at = atd; step = step[..ai].Trim(); }
            if (at is { } a0) clock = a0;
            var w = step.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            if (w.Length == 0) continue;
            var head = w[0];
            var dd = step.IndexOf("..", StringComparison.Ordinal);
            if (char.IsDigit(head[0]) && dd >= 0)
            {
                var from = ParseTime(step[..dd]);
                var rest = step[(dd + 2)..].Split('/');
                var unit = rest.Length > 1 ? rest[1] : "60s";
                var stride = (double.TryParse(unit[..^1], NumberStyles.Float, Inv, out var sv) ? sv : 60) * (unit.EndsWith('m') ? 60 : 1);
                if (from is { } a && ParseTime(rest[0]) is { } b && stride > 0)
                    for (var t = a; t <= b; t = t.AddSeconds(stride)) { clock = t; Show(""); }
                continue;
            }
            if (ParseTime(head) is { } d && w.Length == 1) { clock = d; Show(""); continue; }
            if (at != null) Show("");   // the state at that moment, then the action
            var extra = new List<string>();
            switch (head)
            {
                case "notice" or "full":
                    {
                        var sub = w.Length > 1 ? w[1] : ""; var n = w.Length > 2 ? (int.TryParse(w[2], out var nn) ? nn : 1) : 1;
                        var cardKeys = (engine.LastOutput.Full?.Rows ?? new()).Select(r => r.Key).ToList();
                        switch (head, sub)
                        {
                            case ("notice", "join" or "open") or ("full", "join" or "open"):
                                if (Target(head, n) is { } t1)
                                {
                                    Open(t1.Item2, sub == "join");
                                    if (head == "full") engine.JoinedFromCard(t1.Item1.Key, cardKeys, clock); else engine.Acted(new[] { t1.Item1.Key }, clock);
                                    extra.AddRange(Opened());
                                }
                                else extra.Add("no such row");
                                break;
                            case ("notice", "dismiss"):
                                if (Target("notice", n) is { } t2) engine.Acted(new[] { t2.Item1.Key }, clock); else extra.Add("no such row");
                                break;
                            case ("notice", "dismiss-all"): engine.Acted(engine.LastOutput.NoticeKeys, clock); break;
                            case ("full", "dismiss"): engine.DismissCard(cardKeys, clock); break;
                            case ("full", "settings" or "link"):
                                if (engine.LastOutput.Full != null) engine.FullToNotice(cardKeys); else extra.Add("no full-screen card");
                                break;
                            case ("notice", "details"):
                                if (Target("notice", n) is { } t3) { Open(t3.Item2, false); extra.AddRange(Opened()); extra.Add("the notice stays (details are not acted on)"); } else extra.Add("no such row");
                                break;
                            case ("full", "snooze"):
                                if (engine.LastOutput.Full?.CanSnooze == true) engine.Snooze(cardKeys, clock); else extra.Add("no Snooze on this card");
                                break;
                            default: extra.Add("unknown step"); break;
                        }
                        break;
                    }
                case "key":
                    {
                        var spec = (w.Length > 1 ? w[1] : "").Split('@', 2);
                        var since = spec.Length > 1 ? (double.TryParse(spec[1], NumberStyles.Float, Inv, out var sv) ? sv : 0) : (clock - (engine.FullShownAt ?? clock)).TotalSeconds;
                        var key = spec[0];
                        if (engine.LastOutput.Full is { } card)
                        {
                            var act = ReminderKeys.Action(key, card.Rows.Count, card.CanSnooze, since);
                            var keys = card.Rows.Select(r => r.Key).ToList();
                            switch (act.Kind)
                            {
                                case FullScreenActionKind.Ignored: extra.Add($"key {key} {since.ToString(Inv)}s after the card appeared: ignored"); break;
                                case FullScreenActionKind.Dismiss: engine.DismissCard(keys, clock); extra.Add("key esc: Dismiss" + (keys.Count > 1 ? " All" : "")); break;
                                case FullScreenActionKind.Snooze: engine.Snooze(keys, clock); extra.Add("key s: Snooze 1 minute"); break;
                                case FullScreenActionKind.Settings: engine.FullToNotice(keys); extra.Add("key ,: Settings (opens Settings & More at Reminders; the meetings move to the notice)"); break;
                                case FullScreenActionKind.Join:
                                    extra.Add($"key {key}: {(card.Rows[act.Index].Service == null ? "Open Event" : "Join")} {card.Rows[act.Index].Title}");
                                    if (engine.Event(keys[act.Index]) is { } ev) Open(ev, true);
                                    engine.JoinedFromCard(keys[act.Index], keys, clock); extra.AddRange(Opened());
                                    break;
                            }
                        }
                        else extra.Add($"key {key}: no full-screen card (ignored)");
                        break;
                    }
                case "shortcut-taken": shortcutLine = true; takenNext = true; extra.Add("the next registration of the shortcut fails (another app holds it)"); break;
                case "shortcut":
                    {
                        shortcutLine = true;
                        var tg = lease.Held != null ? JoinShortcut.Target(engine.LastOutput) : null;
                        if (tg == null) { extra.Add("shortcut pressed: not held, the keys go to the app in front"); break; }
                        var cardKeys = tg.FromCard ? (engine.LastOutput.Full?.Rows ?? new()).Select(r => r.Key).ToList() : new List<string>();
                        if (engine.Event(tg.Key) is { } ev) Open(ev, true);
                        engine.JoinedByShortcut(tg.Key, cardKeys, clock);
                        extra.AddRange(Opened());
                        break;
                    }
                case "click-bar": engine.ClickedBar(clock); break;
                case "display-sleep" or "lock": env = env with { DisplayAsleep = true }; break;
                case "display-wake" or "unlock": env = env with { DisplayAsleep = false }; break;
                case "mic-on": env = env with { MicInUse = true }; break;
                case "mic-off": env = env with { MicInUse = false }; break;
                case "settings":
                    {
                        var st = settings;
                        foreach (var kv in w.Skip(1))
                        {
                            var p = kv.Split('=', 2); if (p.Length != 2) continue;
                            switch (p[0])
                            {
                                case "lead": st = st with { LeadMinutes = p[1] == "off" ? null : (int.TryParse(p[1], out var lm) ? lm : null) }; break;
                                case "animate": st = st with { AnimateBar = p[1] == "on" }; break;
                                case "cover": st = st with { CoverScreen = p[1] == "on", CoverChosen = true }; break;
                                case "mic": st = st with { NotWhileMicInUse = p[1] == "on" }; break;
                                case "sound": st = st with { Sound = p[1] == "none" ? "No sound" : p[1] }; break;
                                case "shortcut": st = st.WithShortcut(p[1]); shortcutLine = true; break;
                            }
                        }
                        ReminderSettingsStore.Save(ctx, st); settings = ReminderSettingsStore.Load(ctx);
                        extra.Add($"settings saved and read back: {settings.Summary}");
                        break;
                    }
                case "settings-file":
                    if (w.Length > 1 && w[1] == "damaged") File.WriteAllText(ReminderSettingsStore.File(ctx), "{ not json");
                    else if (File.Exists(ReminderSettingsStore.File(ctx))) File.Delete(ReminderSettingsStore.File(ctx));
                    settings = ReminderSettingsStore.Load(ctx);
                    extra.Add($"settings file {(w.Length > 1 ? w[1] : "?")}: {settings.Summary}");
                    break;
                case "label":
                    {
                        var l = label ?? ("", "");
                        foreach (var kv in w.Skip(1)) { var p = kv.Split('=', 2); if (p.Length == 2) { if (p[0] == "calendar") l.Calendar = p[1]; else if (p[0] == "account") l.Account = p[1]; } }
                        label = l; Load(); extra.Add($"labelled: {l.Calendar} · {l.Account}");
                        break;
                    }
                case "reload":
                    s.IcsFile = MacTests.Fixture(w.Length > 1 ? w[1] : "");
                    Load(); extra.Add($"read {(w.Length > 1 ? w[1] : "")}: {events.Count} events");
                    break;
                case "relaunch":
                    settings = ReminderSettingsStore.Load(ctx);
                    engine = new ReminderEngine(ctx, s.Registry, ReminderStateStore.Load(ctx));
                    env = new ReminderEnv(); lease = new ShortcutLease();
                    Load(); extra.Add($"relaunched: settings {settings.Summary}, acted on {engine.State.Acted.Count}");
                    break;
                default: extra.Add($"unknown step \"{head}\""); break;
            }
            Show(raw, extra);
        }
        return o;
    }

    /// <summary>The answer and the type of a meeting from a local ICS file (the single test file has no account): the PARTSTAT of the attendee
    /// NEXTCAL_SELF (default me@example.com) and X-GOOGLE-EVENT-TYPE are copied onto events that carry neither yet.</summary>
    static List<Event> Annotate(Scenario s, List<Event> events)
    {
        if (s.IcsFile == null || !File.Exists(s.IcsFile)) return events;
        var me = (Environment.GetEnvironmentVariable("NEXTCAL_SELF") ?? "me@example.com").ToLowerInvariant();
        var info = new Dictionary<string, (Response, string)>();
        foreach (var r in Ics.Parse(File.ReadAllText(s.IcsFile)))
        {
            if (r.First("UID") is not { } uid) continue;
            var resp = Response.None;
            if (r.TryGetValue("ATTENDEE", out var atts))
                foreach (var a in atts.Where(a => a.Value.ToLowerInvariant().Replace("mailto:", "") == me))
                    switch ((a.Params.TryGetValue("PARTSTAT", out var p) ? p : "").ToUpperInvariant())
                    {
                        case "ACCEPTED": resp = Response.Accepted; break;
                        case "TENTATIVE": resp = Response.Tentative; break;
                        case "DECLINED": resp = Response.Declined; break;
                        case "NEEDS-ACTION": resp = Response.NeedsAction; break;
                    }
            info[uid.Value] = (resp, r.First("X-GOOGLE-EVENT-TYPE")?.Value ?? "default");
        }
        return events.Select(e =>
        {
            if (e.Origin.Response != Response.None || e.Origin.EventType != "default" || !info.TryGetValue(e.Uid, out var i)) return e;
            return e with { Origin = e.Origin with { Response = i.Item1, EventType = i.Item2 } };
        }).ToList();
    }

    /// <summary>The key table of the full-screen card (--reminder-keys).</summary>
    public static List<string> KeyTable()
    {
        static string Name(FullScreenAction a) => a.Kind switch
        {
            FullScreenActionKind.Join => $"Join {a.Index + 1}", FullScreenActionKind.Dismiss => "Dismiss", FullScreenActionKind.Snooze => "Snooze",
            FullScreenActionKind.Settings => "Settings", _ => "ignored",
        };
        var keys = new[] { "return", "2", "3", "esc", "s", ",", "x" };
        var o = new List<string> { $"a key under {ReminderKeys.KeyGuard.ToString(Inv)} s after the card appeared: ignored (every key, every card)" };
        o.Add("  at 0.59 s: " + string.Join(", ", keys.Select(k => Name(ReminderKeys.Action(k, 3, true, 0.59)))));
        o.Add("from 0.6 s:  key | 1 meeting | 2 meetings | 3 meetings | 1 meeting, no Snooze left");
        foreach (var k in keys)
            o.Add($"  {k} | " + string.Join(" | ", new[] { (1, true), (2, true), (3, true), (1, false) }.Select(c => Name(ReminderKeys.Action(k, c.Item1, c.Item2, 0.6)))));
        return o;
    }
}

import Foundation

// Providers in priority order. The first one that succeeds wins; the ICS address is only a fallback.
// (They are not merged: a stale ICS feed would bring back events already deleted in Google.)
// NEXTCAL_ICS_FILE forces ICS-only, which keeps tests deterministic.
func makeProviders() -> [EventProvider] {
    var p: [EventProvider] = []
    let env = ProcessInfo.processInfo.environment
    let fakeLive = !(env["NEXTCAL_FAKE_HTTP_STATUS"] ?? "").isEmpty
    if let fake = FakeAccounts.calendars { return [FakeICSFilesProvider(calendars: fake)] }   // NEXTCAL_ICS_FILES: fake accounts only (REQ-ACC-12)
    // Live updates switched off in Settings: Google is never called, whatever else is set up
    if env["NEXTCAL_ICS_FILE"] == nil, LiveSetting.isOn, calendarProfileDir() != nil || fakeLive { p.append(BrowserSessionProvider()) }
    if let s = Config.icsSource() { p.append(ICSProvider(source: s)) }
    return p
}

/// `errors` and `problem` are plain sentences (see `Plain`); technical detail has gone to manly-calendar.log.
/// `raw`: what was read (declined copies and every ticked calendar), so a tick change can filter again without a read (REQ-ACC-05).
/// `offline`: the read failed and every failure was a network failure (nothing reached Google or the address), so the saved list is still right.
/// `signedOut`: the live provider found no profile or no sign-in cookie: a real sign-out, so the saved list goes.
struct LoadResult { var events: [Event]?; var source: String?; var errors: [String]; var problem: String? = nil; var raw: [Event]? = nil
                    var offline = false; var signedOut = false }

/// A failure that means "no network": the system's own network errors, a dead proxy, and our own `LiveError(kind: .offline)`.
func isNetworkFailure(_ error: Error, depth: Int = 0) -> Bool {
    if let e = error as? LiveError { return e.kind == .offline }
    let ns = error as NSError
    switch ns.domain {
    case NSURLErrorDomain:
        let codes = [NSURLErrorNotConnectedToInternet, NSURLErrorTimedOut, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
                     NSURLErrorNetworkConnectionLost, NSURLErrorDNSLookupFailed, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff,
                     NSURLErrorCannotLoadFromNetwork]
        if codes.contains(ns.code) { return true }
    case "kCFErrorDomainCFNetwork":   // host not found (1, 2), SOCKS and proxy errors (302, 306 to 311: no proxy answer, its script failed, the proxy refused or needs a login)
        if [1, 2, 302, 306, 307, 308, 309, 310, 311].contains(ns.code) { return true }
    case NSPOSIXErrorDomain:   // network down or unreachable, connection refused, host unreachable, timed out
        if [50, 51, 60, 61, 64, 65].contains(ns.code) { return true }
    default: break
    }
    if depth < 4, let under = ns.userInfo[NSUnderlyingErrorKey] as? Error, ns.domain == NSURLErrorDomain { return isNetworkFailure(under, depth: depth + 1) }   // a dead proxy hides one level down
    return false
}

func loadEvents(from: Date, to: Date) -> LoadResult {
    let providers = makeProviders()
    let hasAddress = providers.contains { $0 is ICSProvider }
    var errors: [String] = []
    var networkFailures: [Bool] = []   // one entry per real failure (a paused live read is no failure of the network): true = no network
    var signedOut = false
    var liveNote: String?   // why live mode is not the source this time (shown when the address takes over)
    for p in providers {
        let live = p is BrowserSessionProvider
        var guardState = LiveGuardStore.load()
        if live, guardState.isPaused(at: now()) {
            liveNote = hasAddress ? Plain.pausedWithAddress : Plain.pausedUntil(menuTime(guardState.pausedUntil ?? now()))
            errors.append(liveNote!)
            continue
        }
        do {
            let raw = try p.fetch(from: from, to: to)
            let events = applyCalendarChoices(raw)
            if live { guardState.recordSuccess(); LiveGuardStore.save(guardState) }
            return LoadResult(events: events, source: p.name, errors: errors, problem: liveNote, raw: raw)
        } catch {
            var detail = "\(p.name): \(safeErrorText(error, hiding: (p as? ICSProvider)?.source))"
            if let ics = p as? ICSProvider, !ics.source.lowercased().hasPrefix("http"), !ics.source.lowercased().hasPrefix("webcal") { detail += " [\(ics.source)]" }   // a local file may be named; the private web address never is
            logDetail(detail)
            networkFailures.append(isNetworkFailure(error))
            if live {
                if let le = error as? LiveError, le.kind == .notSignedIn { signedOut = true }
                let status = (error as? LiveError).flatMap { $0.kind == .http ? $0.status : nil }
                let paused = guardState.recordFailure(status: status, at: now())
                LiveGuardStore.save(guardState)
                liveNote = paused ? (hasAddress ? Plain.pausedWithAddress : Plain.pausedUntil(menuTime(guardState.pausedUntil ?? now())))
                                  : (hasAddress ? Plain.liveFailedWithAddress : Plain.live(error))
                errors.append(paused ? liveNote! : Plain.live(error))
            } else {
                errors.append(Plain.address(error))
            }
        }
    }
    return LoadResult(events: nil, source: nil, errors: errors, problem: errors.last ?? (LiveSetting.isOn ? Plain.noSource : Plain.liveOff),
                      offline: !networkFailures.isEmpty && !networkFailures.contains(false), signedOut: signedOut)
}

func window() -> (Date, Date) {
    let start = Calendar.current.startOfDay(for: now())
    return (start, Calendar.current.date(byAdding: .day, value: 3, to: start)!)
}

/// What may be written to manly-calendar.log about an error. Never `"\(error)"`: a network error carries the address it failed on
/// (NSErrorFailingURLKey), and the private calendar address is a secret. Only the domain, the code and the system's own
/// sentence are kept, and the address or its host are cut out of that sentence if it names them.
func safeErrorText(_ error: Error, hiding secret: String? = nil) -> String {
    if let e = error as? LiveError { return "live \(e.kind) \(e.status) \(e.detail)" }
    let ns = error as NSError
    var text = "\(ns.domain) \(ns.code): \(ns.localizedDescription)"
    var secrets: [String] = []
    if let s = secret, s.lowercased().hasPrefix("http") || s.lowercased().hasPrefix("webcal") {
        secrets.append(s)
        if let u = URL(string: s.replacingOccurrences(of: "webcal://", with: "https://")) {
            if let h = u.host { secrets.append(h) }
            secrets += u.path.split(separator: "/").map(String.init).filter { $0.count > 3 }
        }
    }
    for s in secrets { text = text.replacingOccurrences(of: s, with: "[address]", options: .caseInsensitive) }
    return text
}

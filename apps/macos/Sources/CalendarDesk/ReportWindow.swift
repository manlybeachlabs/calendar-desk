import Cocoa

// MARK: - Report a Problem…: the window, and the one place that decides how a report leaves
// Nothing is sent until the person presses Send Report (or sends the GitHub issue themselves); the window says what happened.
// How a report is sent is ONE small piece (`ReportSender`): the implementations and the choice are all in this file.

/// What a send leaves the window to say.
struct ReportOutcome { let line: String; let sent: Bool }

/// The JSON the report service takes (docs/spec-report-problem.md, section 2). Pure.
enum ReportPayload {
    static let logLimit = 48 * 1024
    private static func cut(_ s: String, _ n: Int) -> String {
        let u = Array(s.unicodeScalars); return u.count <= n ? s : String(String.UnicodeScalarView(u[0..<(n - 1)])) + "…"
    }
    /// The oldest lines go until the lines (UTF-8 bytes) fit in the limit; a single line over the limit is cut.
    static func fit(_ lines: [String], limit: Int = logLimit) -> [String] {
        var out = lines.filter { !$0.isEmpty }
        func size() -> Int { out.reduce(0) { $0 + $1.utf8.count } }
        while size() > limit, out.count > 1 { out.removeFirst() }
        if size() > limit, var only = out.first {
            while only.utf8.count > limit { only = String(only.dropLast(max(1, (only.utf8.count - limit) / 4 + 1))) }
            out = [only]
        }
        return out
    }
    static func json(_ f: ReportFacts, log: [String], note: String, email: String) -> Data {
        var d: [String: Any] = [
            "app": "Calendar Desk", "version": f.version, "build": cut(f.build, 40), "os": "macos",
            "os_version": f.system.hasPrefix("macOS ") ? String(f.system.dropFirst(6)) : f.system, "arch": f.arch,
            "translated": f.translated.hasPrefix("yes"), "free_gb": f.freeBytes > 0 ? ((Double(f.freeBytes) / 1e8).rounded() / 10) as Any : NSNull(),
            "stage": cut(f.stage, 80), "step": f.step.map { cut($0, 80) } as Any? ?? NSNull(),
            "message": cut(note, 4000), "log": fit(log),
        ]
        let e = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !e.isEmpty { d["email"] = cut(e, 320) }
        return (try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
    }
}

/// Calendar Desk's report service. `NEXTCAL_REPORT_URL` replaces the address (tests).
enum ReportService {
    static let url = "https://reports.manlybeachlabs.com/v1/report"
    static let failureLine = Strings.reportFailed
    static var address: URL? { URL(string: ProcessInfo.processInfo.environment["NEXTCAL_REPORT_URL"].flatMap { $0.isEmpty ? nil : $0 } ?? url) }

    /// A string or a number, as the core takes it; null, a boolean, empty and anything else is no id.
    private static func idText(_ v: Any?) -> String? {
        if let s = v as? String { return s.isEmpty ? nil : s }
        if let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.stringValue }
        return nil
    }
    /// Pure. The line for an answer (status nil: no answer at all).
    static func outcome(status: Int?, body: Data?) -> ReportOutcome {
        let j = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        if let s = status {
            if s == 200 || s == 201, let id = idText(j?["id"]) { return ReportOutcome(line: Strings.reportSent(id), sent: true) }
            if [400, 413, 429, 503].contains(s), let m = j?["error"] as? String, !m.isEmpty { return ReportOutcome(line: m, sent: false) }
        }
        return ReportOutcome(line: failureLine, sent: false)
    }

    static func send(_ body: Data, done: @escaping (ReportOutcome) -> Void) {
        guard let u = address else { done(ReportOutcome(line: failureLine, sent: false)); return }
        var r = URLRequest(url: u, timeoutInterval: 15)
        r.httpMethod = "POST"; r.httpBody = body
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("CalendarDesk/\(ProblemReport.currentFacts().version) (macos)", forHTTPHeaderField: "User-Agent")
        let cfg = URLSessionConfiguration.ephemeral; cfg.timeoutIntervalForRequest = 15; cfg.timeoutIntervalForResource = 15
        URLSession(configuration: cfg).dataTask(with: r) { data, resp, _ in
            done(outcome(status: (resp as? HTTPURLResponse)?.statusCode, body: data))
        }.resume()
    }
    static func sendAndWait(_ body: Data) -> ReportOutcome {
        let sem = DispatchSemaphore(value: 0); var result = ReportOutcome(line: failureLine, sent: false)
        send(body) { result = $0; sem.signal() }
        sem.wait(); return result
    }
}

/// One way to send a report; the window asks it, shows its line. Another way replaces these in `ReportSenders`.
protocol ReportSender {
    var title: String { get }
    func send(_ r: ReportDraft, done: @escaping (ReportOutcome) -> Void)
}

/// What the window holds when a button is pressed.
struct ReportDraft { let facts: ReportFacts, text: String, log: [String], note: String, email: String }

enum ReportClipboard {
    static func copy(_ text: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
    /// Developer only: NEXTCAL_REPORT_URL_OUT=<file> gets the address that would have opened, instead of the browser opening.
    static var devOut: URL? { Config.envPath("NEXTCAL_REPORT_URL_OUT") }
}

/// Send Report: the report service.
struct ServiceSender: ReportSender {
    let title = Strings.reportSend
    func send(_ r: ReportDraft, done: @escaping (ReportOutcome) -> Void) {
        let email = r.email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !email.isEmpty, !email.contains("@") { done(ReportOutcome(line: Strings.reportBadEmail, sent: false)); return }
        ReportService.send(ReportPayload.json(r.facts, log: r.log, note: r.note, email: r.email)) { o in DispatchQueue.main.async { done(o) } }
    }
}

/// GitHub: the report is copied, the new-issue page opens in the browser.
struct GitHubSender: ReportSender {
    let title = Strings.reportOpenIssue
    func send(_ r: ReportDraft, done: @escaping (ReportOutcome) -> Void) {
        ReportClipboard.copy(r.text)
        let url = ProblemReport.issueURL(r.facts)
        if let out = ReportClipboard.devOut { try? Data((url + "\n").utf8).write(to: out, options: .atomic) }
        else if let u = URL(string: url) { NSWorkspace.shared.open(u) }
        done(ReportOutcome(line: Strings.reportPaste, sent: false))
    }
}

struct CopySender: ReportSender {
    let title = Strings.reportCopy
    func send(_ r: ReportDraft, done: @escaping (ReportOutcome) -> Void) { ReportClipboard.copy(r.text); done(ReportOutcome(line: Strings.reportCopied, sent: false)) }
}

/// The choice, in one spot: the main way, the second way, and Copy.
enum ReportSenders {
    static let primary: ReportSender = ServiceSender()
    static let secondary: ReportSender = GitHubSender()
    static let copy: ReportSender = CopySender()
}

/// One button of the report window's row: all the same height and corner style. The main one is a white pill with a purple label;
/// the others are translucent white with a white label.
final class ReportPill: NSButton {
    var isMain = false
    override var intrinsicContentSize: NSSize {
        let w = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]).size().width
        return NSSize(width: ceil(w) + 36, height: 30)
    }
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }
    private var pill: NSBezierPath { NSBezierPath(roundedRect: bounds, xRadius: 15, yRadius: 15) }
    override var isEnabled: Bool { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        let dim: CGFloat = isEnabled ? 1 : 0.6
        (isMain ? NSColor.white.withAlphaComponent((isHighlighted ? 0.85 : 1) * dim) : NSColor.white.withAlphaComponent(isHighlighted ? 0.34 : 0.22)).setFill(); pill.fill()
        let para = NSMutableParagraphStyle(); para.alignment = .center
        let t = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                                                               .foregroundColor: (isMain ? WelcomeButton.labelColor : NSColor.white).withAlphaComponent(dim), .paragraphStyle: para])
        t.draw(in: NSRect(x: 6, y: (bounds.height - t.size().height) / 2, width: bounds.width - 12, height: t.size().height))
    }
    override func drawFocusRingMask() { pill.fill() }
    override var focusRingMaskBounds: NSRect { bounds }
}

final class ReportWindow: NSObject, NSWindowDelegate, NSTextViewDelegate {
    static var current: ReportWindow?
    private var window: NSWindow?
    private let facts: ReportFacts
    private let report: String
    private let log: [String]
    private let noteView = NSTextView(), emailField = NSTextField()
    private let notePlaceholder = NSTextField(labelWithString: Strings.reportNoteHint)
    private let status = NSTextField(wrappingLabelWithString: "")
    private var buttons: [(NSButton, ReportSender)] = []

    static func show() {
        if let c = current, let w = c.window { w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let r = ProblemReport.current()
        let c = ReportWindow(facts: r.facts, report: r.text, log: r.log)
        current = c; c.build(); c.window?.center(); (c.window as? AppWindow)?.presentInFront()
    }

    init(facts: ReportFacts, report: String, log: [String]) { self.facts = facts; self.report = report; self.log = log }

    private func build() {
        let title = NSTextField(labelWithString: Strings.reportTitle); title.font = .systemFont(ofSize: 24, weight: .semibold); title.textColor = .white
        let line = NSTextField(wrappingLabelWithString: Strings.reportLine); line.font = .systemFont(ofSize: 14)
        line.textColor = NSColor.white.withAlphaComponent(0.92); line.alignment = .center; line.preferredMaxLayoutWidth = 460; line.isSelectable = false

        let text = NSTextView(); text.isEditable = false; text.isSelectable = true; text.isRichText = false; text.drawsBackground = false
        text.textColor = NSColor.white.withAlphaComponent(0.9); text.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        text.textContainerInset = NSSize(width: 8, height: 8); text.string = report
        text.isVerticallyResizable = true; text.isHorizontallyResizable = false; text.autoresizingMask = [.width]; text.textContainer?.widthTracksTextView = true
        text.setAccessibilityLabel("Report details")
        let scroll = NSScrollView(); scroll.documentView = text; scroll.hasVerticalScroller = true; scroll.borderType = .noBorder
        scroll.drawsBackground = true; scroll.backgroundColor = NSColor.black.withAlphaComponent(0.32)
        scroll.wantsLayer = true; scroll.layer?.cornerRadius = 10; scroll.layer?.masksToBounds = true
        scroll.translatesAutoresizingMaskIntoConstraints = false; scroll.setAccessibilityIdentifier("report-text")
        scroll.heightAnchor.constraint(equalToConstant: 200).isActive = true; scroll.widthAnchor.constraint(equalToConstant: 480).isActive = true

        // the note: a small text area (Return adds a line there, so it never sends by accident)
        noteView.isEditable = true; noteView.isRichText = false; noteView.drawsBackground = false; noteView.font = .systemFont(ofSize: 13); noteView.textColor = .white
        noteView.insertionPointColor = .white; noteView.textContainerInset = NSSize(width: 6, height: 6); noteView.delegate = self
        noteView.isVerticallyResizable = true; noteView.isHorizontallyResizable = false; noteView.autoresizingMask = [.width]; noteView.textContainer?.widthTracksTextView = true
        noteView.setAccessibilityLabel(Strings.reportNoteHint); noteView.setAccessibilityIdentifier("report-note")
        let noteScroll = NSScrollView(); noteScroll.documentView = noteView; noteScroll.hasVerticalScroller = true; noteScroll.borderType = .noBorder
        noteScroll.drawsBackground = true; noteScroll.backgroundColor = NSColor.white.withAlphaComponent(0.16)
        noteScroll.wantsLayer = true; noteScroll.layer?.cornerRadius = 8; noteScroll.layer?.masksToBounds = true
        noteScroll.translatesAutoresizingMaskIntoConstraints = false
        noteScroll.heightAnchor.constraint(equalToConstant: 56).isActive = true; noteScroll.widthAnchor.constraint(equalToConstant: 480).isActive = true
        notePlaceholder.font = .systemFont(ofSize: 13); notePlaceholder.textColor = NSColor.white.withAlphaComponent(0.6); notePlaceholder.translatesAutoresizingMaskIntoConstraints = false
        notePlaceholder.setAccessibilityElement(false)
        noteScroll.addSubview(notePlaceholder)
        NSLayoutConstraint.activate([notePlaceholder.leadingAnchor.constraint(equalTo: noteScroll.leadingAnchor, constant: 11), notePlaceholder.topAnchor.constraint(equalTo: noteScroll.topAnchor, constant: 6)])
        emailField.placeholderString = Strings.reportEmailHint; emailField.bezelStyle = .roundedBezel; emailField.isEditable = true; emailField.font = .systemFont(ofSize: 13)
        emailField.translatesAutoresizingMaskIntoConstraints = false; emailField.widthAnchor.constraint(equalToConstant: 480).isActive = true
        emailField.setAccessibilityIdentifier("report-email"); emailField.setAccessibilityLabel(Strings.reportEmailHint)

        func pill(_ sender: ReportSender, id: String, main: Bool = false) -> ReportPill {
            let b = ReportPill(title: sender.title, target: self, action: #selector(clicked(_:))); b.isBordered = false; b.isMain = main
            b.setAccessibilityIdentifier(id); buttons.append((b, sender)); return b
        }
        let copy = pill(ReportSenders.copy, id: "report-copy"), second = pill(ReportSenders.secondary, id: "report-secondary")
        let primary = pill(ReportSenders.primary, id: "report-primary", main: true); primary.keyEquivalent = "\r"   // the default button: Return in the email field sends
        status.font = .systemFont(ofSize: 13); status.textColor = .white; status.alignment = .right; status.setAccessibilityIdentifier("report-status")
        status.stringValue = " "   // keeps its line, so nothing moves when it speaks
        status.preferredMaxLayoutWidth = 480; status.isSelectable = false
        let spacer = NSView(); spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [spacer, copy, second, primary]); row.orientation = .horizontal; row.spacing = 10; row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false; row.widthAnchor.constraint(equalToConstant: 480).isActive = true
        status.translatesAutoresizingMaskIntoConstraints = false; status.widthAnchor.constraint(equalToConstant: 480).isActive = true

        let stack = NSStackView(views: [title, line, scroll, noteScroll, emailField, status, row])
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 14
        stack.setCustomSpacing(6, after: title); stack.setCustomSpacing(18, after: line); stack.setCustomSpacing(14, after: scroll); stack.setCustomSpacing(10, after: noteScroll); stack.setCustomSpacing(8, after: emailField); stack.setCustomSpacing(8, after: status)
        stack.edgeInsets = NSEdgeInsets(top: 44, left: 40, bottom: 22, right: 40); stack.translatesAutoresizingMaskIntoConstraints = false

        let w = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 560), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = Strings.reportTitle; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isMovableByWindowBackground = true
        w.appearance = NSAppearance(named: .darkAqua); w.isReleasedWhenClosed = false; w.delegate = self
        let content = WelcomeBackdropView(); content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor), stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor), stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 560),
        ])
        w.contentView = content; w.setContentSize(NSSize(width: 560, height: stack.fittingSize.height))
        window = w
    }

    func textDidChange(_ notification: Notification) { notePlaceholder.isHidden = !noteView.string.isEmpty }

    @objc private func clicked(_ b: NSButton) {
        guard let sender = buttons.first(where: { $0.0 === b })?.1 else { return }
        let draft = ReportDraft(facts: facts, text: report, log: log, note: noteView.string, email: emailField.stringValue)
        if sender is ServiceSender { status.stringValue = Strings.reportSending; b.isEnabled = false }
        sender.send(draft) { [weak self, weak b] o in
            guard let self else { return }
            b?.isEnabled = true
            self.status.stringValue = o.line
            NSAccessibility.post(element: self.status, notification: .announcementRequested, userInfo: [.announcement: o.line])
        }
    }

    func windowWillClose(_ notification: Notification) { window?.delegate = nil; window = nil; ReportWindow.current = nil }
}

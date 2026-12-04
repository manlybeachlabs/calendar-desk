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
            "translated": f.translated.hasPrefix("yes"), "free_gb": (Double(f.freeBytes) / 1e8).rounded() / 10,
            "stage": cut(f.stage, 80), "step": f.step.map { cut($0, 80) } as Any? ?? NSNull(),
            "message": cut(note, 4000), "log": fit(log),
        ]
        let e = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !e.isEmpty { d["email"] = e }
        return (try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
    }
}

/// Calendar Desk's report service. `NEXTCAL_REPORT_URL` replaces the address (tests).
enum ReportService {
    static let url = "https://reports.manlybeachlabs.com/v1/report"
    static let failureLine = Strings.reportFailed
    static var address: URL? { URL(string: ProcessInfo.processInfo.environment["NEXTCAL_REPORT_URL"].flatMap { $0.isEmpty ? nil : $0 } ?? url) }

    /// Pure. The line for an answer (status nil: no answer at all).
    static func outcome(status: Int?, body: Data?) -> ReportOutcome {
        let j = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        if let s = status {
            if s == 200 || s == 201, let id = j?["id"].map({ "\($0)" }), !id.isEmpty { return ReportOutcome(line: Strings.reportSent(id), sent: true) }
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
        if !r.email.isEmpty, !r.email.contains("@") { done(ReportOutcome(line: Strings.reportBadEmail, sent: false)); return }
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

/// A small white pill with a purple label (the Welcome window's button, smaller).
final class ReportPill: NSButton {
    override var intrinsicContentSize: NSSize {
        let w = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]).size().width
        return NSSize(width: ceil(w) + 36, height: 30)
    }
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }
    private var pill: NSBezierPath { NSBezierPath(roundedRect: bounds, xRadius: 15, yRadius: 15) }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.withAlphaComponent(isHighlighted ? 0.85 : 1).setFill(); pill.fill()
        let para = NSMutableParagraphStyle(); para.alignment = .center
        let t = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: WelcomeButton.labelColor, .paragraphStyle: para])
        t.draw(in: NSRect(x: 6, y: (bounds.height - t.size().height) / 2, width: bounds.width - 12, height: t.size().height))
    }
    override func drawFocusRingMask() { pill.fill() }
    override var focusRingMaskBounds: NSRect { bounds }
}

final class ReportWindow: NSObject, NSWindowDelegate {
    static var current: ReportWindow?
    private var window: NSWindow?
    private let facts: ReportFacts
    private let report: String
    private let log: [String]
    private let noteField = NSTextField(), emailField = NSTextField()
    private let status = NSTextField(labelWithString: "")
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

        for (f, hint, id) in [(noteField, Strings.reportNoteHint, "report-note"), (emailField, Strings.reportEmailHint, "report-email")] {
            f.placeholderString = hint; f.bezelStyle = .roundedBezel; f.isEditable = true; f.font = .systemFont(ofSize: 13)
            f.translatesAutoresizingMaskIntoConstraints = false; f.widthAnchor.constraint(equalToConstant: 480).isActive = true; f.setAccessibilityIdentifier(id)
            f.setAccessibilityLabel(hint)
        }
        let primary = WelcomeButton(title: ReportSenders.primary.title, target: self, action: #selector(clicked(_:))); primary.setAccessibilityIdentifier("report-primary")
        primary.keyEquivalent = "\r"; primary.translatesAutoresizingMaskIntoConstraints = false
        buttons.append((primary, ReportSenders.primary))
        let second = ReportPill(title: ReportSenders.secondary.title, target: self, action: #selector(clicked(_:))); second.isBordered = false; second.setAccessibilityIdentifier("report-secondary")
        let copy = ReportPill(title: ReportSenders.copy.title, target: self, action: #selector(clicked(_:))); copy.isBordered = false; copy.setAccessibilityIdentifier("report-copy")
        buttons.append((second, ReportSenders.secondary)); buttons.append((copy, ReportSenders.copy))
        let row = NSStackView(views: [copy, second]); row.orientation = .horizontal; row.spacing = 12

        status.font = .systemFont(ofSize: 13); status.textColor = .white; status.alignment = .center; status.setAccessibilityIdentifier("report-status")
        status.stringValue = " "   // keeps its line, so nothing moves when it speaks

        let stack = NSStackView(views: [title, line, scroll, noteField, emailField, primary, row, status])
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 14
        stack.setCustomSpacing(6, after: title); stack.setCustomSpacing(18, after: line); stack.setCustomSpacing(10, after: scroll); stack.setCustomSpacing(10, after: noteField); stack.setCustomSpacing(18, after: emailField)
        stack.edgeInsets = NSEdgeInsets(top: 44, left: 40, bottom: 22, right: 40); stack.translatesAutoresizingMaskIntoConstraints = false

        let w = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 640), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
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

    @objc private func clicked(_ b: NSButton) {
        guard let sender = buttons.first(where: { $0.0 === b })?.1 else { return }
        let draft = ReportDraft(facts: facts, text: report, log: log, note: noteField.stringValue, email: emailField.stringValue)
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

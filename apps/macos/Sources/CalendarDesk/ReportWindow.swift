import Cocoa

// MARK: - Report a Problem… / Send Feedback…: the service client and the form (docs/spec-report-form.md)
// Nothing is sent until the person presses Send; the window says what happened. ReportWindow.swift holds the app's one POST:
// the report to Calendar Desk's own report service (the challenge is a GET).

/// What a send leaves the window to say.
struct ReportOutcome { let line: String; let sent: Bool; var id: String? = nil; var offerGitHub = false }

/// Calendar Desk's report service. `NEXTCAL_REPORT_URL` replaces the report address (tests); the challenge address is the same with
/// `/v1/report` replaced by `/v1/challenge`.
enum ReportService {
    static let url = "https://reports.manlybeachlabs.com/v1/report"
    static var reportAddress: String { ProcessInfo.processInfo.environment["NEXTCAL_REPORT_URL"].flatMap { $0.isEmpty ? nil : $0 } ?? url }
    static var challengeAddress: String { reportAddress.replacingOccurrences(of: "/v1/report", with: "/v1/challenge") }
    static let failureLine = Strings.reportFailed

    /// A string or a number; null, a boolean, empty and anything else is no id.
    private static func idText(_ v: Any?) -> String? {
        if let s = v as? String { return s.isEmpty ? nil : s }
        if let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.stringValue }
        return nil
    }
    /// Pure. The line for an answer (status nil: no answer at all).
    static func outcome(status: Int?, body: Data?) -> ReportOutcome {
        let j = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        if let s = status {
            if s == 200 || s == 201, let id = idText(j?["id"]) { return ReportOutcome(line: Strings.reportSent(id), sent: true, id: id) }
            if [400, 413, 429, 503].contains(s), let m = j?["error"] as? String, !m.isEmpty {
                let gh = s == 429 || s == 503
                return ReportOutcome(line: Strings.reportRefused(m, github: gh), sent: false, offerGitHub: gh)
            }
        }
        return ReportOutcome(line: failureLine, sent: false)
    }

    private static var sessions: [TimeInterval: URLSession] = [:]
    private static let sessionLock = NSLock()
    /// One session per timeout, made once and reused.
    private static func session(_ timeout: TimeInterval) -> URLSession {
        sessionLock.lock(); defer { sessionLock.unlock() }
        if let s = sessions[timeout] { return s }
        let cfg = URLSessionConfiguration.ephemeral; cfg.timeoutIntervalForRequest = timeout; cfg.timeoutIntervalForResource = timeout
        let s = URLSession(configuration: cfg); sessions[timeout] = s
        return s
    }
    private static var userAgent: String { "CalendarDesk/\(ProblemReport.version) (macos)" }

    /// A new challenge, checked: (challenge, difficulty), nil when there is none or it is not valid. Timeout 15 s.
    private static func challenge(done: @escaping ((String, Int)?) -> Void) {
        guard let u = URL(string: challengeAddress) else { done(nil); return }
        var r = URLRequest(url: u, timeoutInterval: 15)
        r.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        session(15).dataTask(with: r) { data, resp, _ in
            guard (resp as? HTTPURLResponse)?.statusCode == 200, let data,
                  let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let c = j["challenge"] as? String else { done(nil); return }
            let answered = (j["difficulty"] as? NSNumber)?.intValue ?? 0
            guard let d = ReportBuilder.checkChallenge(c, answered: answered) else { done(nil); return }
            done((c, d))
        }.resume()
    }

    /// Challenge, solve (off the main thread), POST. `done` runs on a background queue.
    static func send(_ content: ReportContent, _ answers: ReportBuilder.Answers, done: @escaping (ReportOutcome) -> Void) {
        let fail = ReportOutcome(line: failureLine, sent: false)
        challenge { got in
            guard let (c, d) = got else { done(fail); return }
            DispatchQueue.global(qos: .userInitiated).async {
                guard let n = ReportBuilder.solve(challenge: c, difficulty: d), let u = URL(string: reportAddress) else { done(fail); return }
                var a = answers; a.challenge = c; a.nonce = String(n)
                let body = Data(ReportBuilder.payload(content, a).json.utf8)
                var r = URLRequest(url: u, timeoutInterval: 30)
                r.httpMethod = "POST"; r.httpBody = body
                r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                r.setValue(userAgent, forHTTPHeaderField: "User-Agent")
                session(30).dataTask(with: r) { data, resp, _ in
                    done(outcome(status: (resp as? HTTPURLResponse)?.statusCode, body: data))
                }.resume()
            }
        }
    }
    static func sendAndWait(_ content: ReportContent, _ answers: ReportBuilder.Answers) -> ReportOutcome {
        let sem = DispatchSemaphore(value: 0); var result = ReportOutcome(line: failureLine, sent: false)
        send(content, answers) { result = $0; sem.signal() }
        sem.wait(); return result
    }
}

enum ReportClipboard {
    static func copy(_ text: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
    /// Developer only: NEXTCAL_REPORT_URL_OUT=<file> gets the address that would have opened, instead of the browser opening.
    static var devOut: URL? { Config.envPath("NEXTCAL_REPORT_URL_OUT") }
    static func open(_ url: String) {
        if let out = devOut { try? Data((url + "\n").utf8).write(to: out, options: .atomic) }
        else if let u = URL(string: url) { NSWorkspace.shared.open(u) }
    }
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


/// One file's text in a small read-only window of its own (View).
final class ReportFileViewer {
    static func show(_ file: ReportFile, near parent: NSWindow?) -> NSWindow {
        let text = NSTextView(); text.isEditable = false; text.isSelectable = true; text.isRichText = false
        text.font = .monospacedSystemFont(ofSize: 11, weight: .regular); text.textContainerInset = NSSize(width: 8, height: 8)
        text.string = file.text
        text.isVerticallyResizable = true; text.isHorizontallyResizable = false; text.autoresizingMask = [.width]; text.textContainer?.widthTracksTextView = true
        text.setAccessibilityLabel(file.name); text.setAccessibilityIdentifier("report-view-text")
        let scroll = NSScrollView(); scroll.documentView = text; scroll.hasVerticalScroller = true; scroll.borderType = .noBorder
        let w = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 360), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = file.name; w.contentView = scroll; w.isReleasedWhenClosed = false; w.minSize = NSSize(width: 320, height: 160)
        if let p = parent { w.setFrameTopLeftPoint(NSPoint(x: p.frame.minX + 30, y: p.frame.maxY - 30)) } else { w.center() }
        w.presentInFront()
        return w
    }
}

final class ReportWindow: NSObject, NSWindowDelegate, NSTextViewDelegate, NSTextFieldDelegate {
    static var current: ReportWindow?
    private var window: NSWindow?
    private var content: ReportContent
    private let noteView = NSTextView(), emailField = NSTextField()
    private let notePlaceholder = NSTextField(labelWithString: "")
    private let status = NSTextField(wrappingLabelWithString: " ")
    private let sentCopy = NSButton(title: Strings.reportCopy, target: nil, action: nil)
    private var primary: ReportPill?
    private var segments: [NSSegmentedControl] = [], ticks: [NSButton] = []
    private var viewers: [NSWindow] = []
    private var sending = false, sentID: String?, closed = false
    private let width: CGFloat = 480

    // MARK: opening

    /// Collects (off the main thread: it reads `firefoxpwa --version`) and opens the form; one form at a time.
    /// `view`: also opens that file's View window (evidence pictures).
    static func show(trigger: ReportTrigger, view: String? = nil) {
        if let c = current, let w = c.window {
            if c.feedback == (trigger == .feedback) { w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
            w.close()   // the other kind of form: it is replaced
        }
        let literals = ScrubLiterals.current()
        // everything that reads window or app state is read here, on the main thread; the background part only gets values
        let ui = ProblemReport.UIState(stage: ProblemReport.stageWord(), setupLine: ProblemReport.setupLine(), crashFound: CrashMarker.foundAtStart)
        DispatchQueue.global(qos: .userInitiated).async {
            let content = ProblemReport.collect(trigger: trigger, literals: literals, ui: ui)
            DispatchQueue.main.async {
                if let c = current, let w = c.window {
                    if c.feedback == content.isFeedback { w.makeKeyAndOrderFront(nil); return }
                    w.close()
                }
                let c = ReportWindow(content: content)
                current = c; c.build(); c.window?.center(); (c.window as? AppWindow)?.presentInFront()
                if let v = view, let i = content.files.firstIndex(where: { $0.name == v }) { c.viewFile(i) }
            }
        }
    }

    init(content: ReportContent) { self.content = content }

    private var feedback: Bool { content.isFeedback }

    private func label(_ s: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, alpha: CGFloat = 0.92) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: s); l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = NSColor.white.withAlphaComponent(alpha); l.isSelectable = false; l.preferredMaxLayoutWidth = width
        l.translatesAutoresizingMaskIntoConstraints = false; l.widthAnchor.constraint(equalToConstant: width).isActive = true
        return l
    }
    private var headings: [NSView] = []
    private func heading(_ s: String) -> NSTextField { let l = label(s, size: 13, weight: .semibold, alpha: 1); headings.append(l); return l }
    private func plainButton(_ title: String, size: CGFloat = 12, action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action); b.isBordered = false
        b.attributedTitle = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.white,
                                                                          .underlineStyle: NSUnderlineStyle.single.rawValue])
        return b
    }

    // MARK: building

    private func build() {
        let title = NSTextField(labelWithString: feedback ? Strings.feedbackTitle : Strings.reportTitle)
        title.font = .systemFont(ofSize: 24, weight: .semibold); title.textColor = .white
        let notice = label(Strings.reportNotice, size: 13, weight: .medium, alpha: 0.95); notice.alignment = .center
        notice.setAccessibilityIdentifier("report-notice")
        var views: [NSView] = [title, notice]

        if !feedback {
            views.append(heading(Strings.reportNoticed))
            if content.issues.isEmpty { views.append(label(Strings.reportNothingUnusual, alpha: 0.85)) }
            for (n, issue) in content.issues.enumerated() {
                let t = label(issue.title); t.translatesAutoresizingMaskIntoConstraints = false
                t.preferredMaxLayoutWidth = width - 200; t.removeConstraints(t.constraints); t.widthAnchor.constraint(equalToConstant: width - 200).isActive = true
                let seg = NSSegmentedControl(labels: ["Yes", "No", "Not sure"], trackingMode: .selectOne, target: self, action: #selector(answerChanged(_:)))
                seg.selectedSegment = 0; seg.tag = n; seg.font = .systemFont(ofSize: 12)
                seg.setAccessibilityIdentifier("report-issue-\(n)"); seg.setAccessibilityLabel(issue.title)
                segments.append(seg)
                let row = NSStackView(views: [t, seg]); row.orientation = .horizontal; row.alignment = .centerY; row.spacing = 10
                row.translatesAutoresizingMaskIntoConstraints = false; row.widthAnchor.constraint(equalToConstant: width).isActive = true
                views.append(row)
            }
        }

        views.append(heading(feedback ? Strings.feedbackMessage : Strings.reportWhatHappened))
        noteView.isEditable = true; noteView.isRichText = false; noteView.drawsBackground = false; noteView.font = .systemFont(ofSize: 13); noteView.textColor = .white
        noteView.insertionPointColor = .white; noteView.textContainerInset = NSSize(width: 6, height: 6); noteView.delegate = self
        noteView.isVerticallyResizable = true; noteView.isHorizontallyResizable = false; noteView.autoresizingMask = [.width]; noteView.textContainer?.widthTracksTextView = true
        noteView.setAccessibilityLabel(feedback ? Strings.feedbackMessage : Strings.reportWhatHappened); noteView.setAccessibilityIdentifier("report-note")
        let noteScroll = NSScrollView(); noteScroll.documentView = noteView; noteScroll.hasVerticalScroller = true; noteScroll.borderType = .noBorder
        // The same translucent veil as the email field, light or dark: the scroll view and its clip view draw nothing (a drawn
        // background came out black in light mode); a layer behind them holds the veil and its hairline.
        noteScroll.drawsBackground = false; noteScroll.contentView.drawsBackground = false
        noteScroll.translatesAutoresizingMaskIntoConstraints = false
        let noteBox = NSView(); noteBox.wantsLayer = true
        noteBox.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.16).cgColor
        noteBox.layer?.cornerRadius = 6; noteBox.layer?.borderWidth = 1; noteBox.layer?.borderColor = NSColor.white.withAlphaComponent(0.28).cgColor
        noteBox.translatesAutoresizingMaskIntoConstraints = false
        noteBox.addSubview(noteScroll)
        NSLayoutConstraint.activate([noteScroll.leadingAnchor.constraint(equalTo: noteBox.leadingAnchor, constant: 1), noteScroll.trailingAnchor.constraint(equalTo: noteBox.trailingAnchor, constant: -1),
                                     noteScroll.topAnchor.constraint(equalTo: noteBox.topAnchor, constant: 1), noteScroll.bottomAnchor.constraint(equalTo: noteBox.bottomAnchor, constant: -1)])
        noteBox.heightAnchor.constraint(equalToConstant: 84).isActive = true; noteBox.widthAnchor.constraint(equalToConstant: width).isActive = true
        views.append(noteBox)

        views.append(heading(Strings.reportEmailLabel))
        emailField.bezelStyle = .roundedBezel; emailField.delegate = self; emailField.isEditable = true; emailField.font = .systemFont(ofSize: 13)
        emailField.translatesAutoresizingMaskIntoConstraints = false; emailField.widthAnchor.constraint(equalToConstant: width).isActive = true
        emailField.setAccessibilityIdentifier("report-email"); emailField.setAccessibilityLabel(Strings.reportEmailLabel)
        views.append(emailField)
        views.append(label(Strings.reportEmailNote, size: 11, alpha: 0.75))

        views.append(heading(Strings.reportFiles))
        for (n, f) in content.files.enumerated() {
            let box = NSButton(checkboxWithTitle: f.name, target: self, action: #selector(tickChanged(_:)))
            box.state = f.ticked ? .on : .off; box.tag = n
            box.attributedTitle = NSAttributedString(string: f.name, attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.white])
            box.setAccessibilityIdentifier("report-file-\(f.name)"); ticks.append(box)
            let size = NSTextField(labelWithString: ReportBuilder.sizeText(f.bytes)); size.font = .systemFont(ofSize: 12); size.textColor = NSColor.white.withAlphaComponent(0.8)
            let view = plainButton(Strings.reportView, action: #selector(viewClicked(_:))); view.tag = n
            view.setAccessibilityIdentifier("report-view-\(f.name)"); view.setAccessibilityLabel("View \(f.name)")
            let spacer = NSView(); spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            let top = NSStackView(views: [box, spacer, size, view]); top.orientation = .horizontal; top.alignment = .centerY; top.spacing = 10
            top.translatesAutoresizingMaskIntoConstraints = false; top.widthAnchor.constraint(equalToConstant: width).isActive = true
            let removed = label(f.removedLine, size: 11, alpha: 0.75); removed.setAccessibilityIdentifier("report-removed-\(f.name)")
            let col = NSStackView(views: [top, removed]); col.orientation = .vertical; col.alignment = .leading; col.spacing = 1
            col.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
            removed.translatesAutoresizingMaskIntoConstraints = false
            views.append(col)
        }

        status.font = .systemFont(ofSize: 13); status.textColor = .white; status.alignment = .left
        status.setAccessibilityIdentifier("report-status"); status.isSelectable = false; status.preferredMaxLayoutWidth = width - 70
        status.translatesAutoresizingMaskIntoConstraints = false; status.widthAnchor.constraint(equalToConstant: width - 70).isActive = true
        sentCopy.target = self; sentCopy.action = #selector(copyID); sentCopy.isBordered = false; sentCopy.isHidden = true
        sentCopy.attributedTitle = NSAttributedString(string: Strings.reportCopy, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.white, .underlineStyle: NSUnderlineStyle.single.rawValue])
        sentCopy.setAccessibilityIdentifier("report-copy-id")
        let statusRow = NSStackView(views: [status, sentCopy]); statusRow.orientation = .horizontal; statusRow.alignment = .centerY; statusRow.spacing = 8
        statusRow.translatesAutoresizingMaskIntoConstraints = false; statusRow.widthAnchor.constraint(equalToConstant: width).isActive = true
        views.append(statusRow)

        func pill(_ t: String, id: String, action: Selector, main: Bool = false) -> ReportPill {
            let b = ReportPill(title: t, target: self, action: action); b.isBordered = false; b.isMain = main; b.setAccessibilityIdentifier(id); return b
        }
        let copy = pill(Strings.reportCopy, id: "report-copy", action: #selector(copyReport))
        let github = pill(Strings.reportOpenIssue, id: "report-secondary", action: #selector(openIssue))
        let send = pill(feedback ? Strings.feedbackSend : Strings.reportSend, id: "report-primary", action: #selector(sendClicked), main: true)
        send.keyEquivalent = ""; primary = send
        let spacer = NSView(); spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [copy, github, spacer, send]); row.orientation = .horizontal; row.spacing = 10; row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false; row.widthAnchor.constraint(equalToConstant: width).isActive = true
        views.append(row)
        updateSendEnabled()

        let stack = NSStackView(views: views)
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 8
        stack.setCustomSpacing(6, after: title); stack.setCustomSpacing(16, after: notice)
        stack.edgeInsets = NSEdgeInsets(top: 44, left: 40, bottom: 22, right: 40); stack.translatesAutoresizingMaskIntoConstraints = false
        for h in headings { if let i = views.firstIndex(of: h) { stack.setCustomSpacing(4, after: h); if i > 2 { stack.setCustomSpacing(14, after: views[i - 1]) } } }
        stack.setCustomSpacing(14, after: statusRow)

        let w = AppWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 560), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = feedback ? Strings.feedbackTitle : Strings.reportTitle; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isMovableByWindowBackground = true
        w.appearance = NSAppearance(named: .darkAqua); w.isReleasedWhenClosed = false; w.delegate = self
        let contentView = WelcomeBackdropView(); contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor), stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor), stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            contentView.widthAnchor.constraint(equalToConstant: 560),
        ])
        w.contentView = contentView; w.setContentSize(NSSize(width: 560, height: stack.fittingSize.height))
        window = w
    }

    // MARK: state

    private var noteText: String { noteView.string }
    private var hasMessage: Bool { !ReportBuilder.cleanNote(noteText).isEmpty }
    private func updateSendEnabled() { primary?.isEnabled = !sending && sentID == nil && (!feedback || hasMessage) }

    func textDidChange(_ notification: Notification) { updateSendEnabled() }
    /// The email is at most 254 characters.
    func controlTextDidChange(_ obj: Notification) {
        if emailField.stringValue.count > 254 { emailField.stringValue = String(emailField.stringValue.prefix(254)) }
    }
    /// Esc closes the form also while typing in the note or the email field (the text controls would otherwise take it).
    func textView(_ textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)) { window?.performClose(nil); return true }
        return false
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool { self.textView(textView, doCommandBy: sel) }
    @objc private func answerChanged(_ s: NSSegmentedControl) { content.issues[s.tag].answer = [true, false, nil][max(0, s.selectedSegment)] }
    @objc private func tickChanged(_ b: NSButton) { content.files[b.tag].ticked = b.state == .on }
    @objc private func viewClicked(_ b: NSButton) { viewFile(b.tag) }
    func viewFile(_ n: Int) {
        guard n < content.files.count else { return }
        viewers.append(ReportFileViewer.show(content.files[n], near: window))
    }

    private func say(_ line: String) {
        status.stringValue = line
        NSAccessibility.post(element: status, notification: .announcementRequested, userInfo: [.announcement: line])
    }

    private func answers() -> ReportBuilder.Answers {
        var a = ReportBuilder.Answers(); a.issues = content.issues.map { $0.answer }; a.note = noteText; a.email = emailField.stringValue
        a.ticked = content.files.map { $0.ticked }; return a
    }

    // MARK: buttons

    @objc private func copyReport() { ReportClipboard.copy(ReportBuilder.reportText(content, note: noteText, files: content.files)); say(Strings.reportCopied) }
    @objc private func copyID() { if let id = sentID { ReportClipboard.copy(id); say(Strings.reportCopied + ". " + Strings.reportSent(id)) } }
    @objc private func openIssue() {
        ReportClipboard.copy(ReportBuilder.reportText(content, note: noteText, files: content.files))
        ReportClipboard.open(feedback ? ReportBuilder.feedbackURL(content.files) : ReportBuilder.issueURL(content.files))
        say(Strings.reportCopied)
    }

    /// Why a report cannot go yet (a line for the status), or nil.
    static func refusal(note: String, email: String) -> String? {
        let links = (try? NSRegularExpression(pattern: #"(?i)\b(?:(?:https?|ftp)://|www\.)[^\s]+"#))?.numberOfMatches(in: note, range: NSRange(note.startIndex..., in: note)) ?? 0
        if links > 3 { return Strings.reportTooManyLinks }
        let e = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !e.isEmpty, e.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) == nil { return Strings.reportBadEmail }
        return nil
    }

    @objc private func sendClicked() {
        if sending || sentID != nil { return }
        if let why = ReportWindow.refusal(note: noteText, email: emailField.stringValue) { say(why); return }
        sending = true; updateSendEnabled(); say(Strings.reportSending)
        // the answers are read here (main thread); if what the person typed still makes the body too big, the trimming shows in the
        // files (View, Copy) before anything goes out
        let ans = answers()
        content.files = ReportBuilder.fitBody(content, ans)
        ReportService.send(content, ans) { [weak self] o in
            DispatchQueue.main.async {
                guard let self, !self.closed else { return }   // closed meanwhile: the answer is dropped
                self.sending = false
                if o.sent { self.sentID = o.id; self.sentCopy.isHidden = false }
                else { self.primary?.title = Strings.reportTryAgain; self.primary?.needsDisplay = true }
                self.updateSendEnabled(); self.say(o.line)
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        closed = true; viewers.forEach { $0.close() }; viewers = []
        window?.delegate = nil; window = nil; ReportWindow.current = nil
    }
}

// MARK: - The ways in: menu, error, after a crash, feedback

enum ReportFlow {
    /// Report a Problem… (menu) or a setup error's link (error).
    static func problem(_ trigger: ReportTrigger = .menu) { ReportWindow.show(trigger: trigger) }

    /// Send Feedback…: the chooser.
    static func feedback() {
        let a = NSAlert()
        a.messageText = Strings.feedbackChooserTitle; a.informativeText = Strings.feedbackChooserText
        a.addButton(withTitle: Strings.feedbackGitHub); a.addButton(withTitle: Strings.feedbackMessageButton); a.addButton(withTitle: Strings.feedbackCancel)
        NSApp.activate(ignoringOtherApps: true)
        switch a.runModal() {
        case .alertFirstButtonReturn:
            var f = ReportFacts(); f.version = ProblemReport.version; f.build = ProblemReport.infoValue("CFBundleVersion") ?? "unknown"
            f.system = "macOS " + ProblemReport.osVersion()
            ReportClipboard.open(ReportBuilder.feedbackURL([ReportFile(name: "about.txt", kind: "diagnostic", text: ReportBuilder.aboutText(f), removed: Removed())]))
        case .alertSecondButtonReturn: feedbackForm()
        default: break
        }
    }
    static func feedbackForm() { ReportWindow.show(trigger: .feedback) }

    private static var crashPromptShown = false
    /// Seconds after start (the Welcome window may be showing).
    static let crashPromptDelay: Double = 1
    /// After a crash: asks once, about a second after start, also on top of Welcome (spec section 5).
    static func crashPrompt() {
        guard !crashPromptShown else { return }
        crashPromptShown = true
        let a = NSAlert()
        a.messageText = Strings.crashPromptTitle
        a.addButton(withTitle: Strings.crashReview); a.addButton(withTitle: Strings.crashNotNow)
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { ReportWindow.show(trigger: .afterCrash) }
    }

    /// Developer only (evidence pictures): `NEXTCAL_OPEN_REPORT=error|menu|feedback|feedback-chooser|after-crash-prompt|view:<file>`.
    static func openFromEnvironment() {
        guard let v = ProcessInfo.processInfo.environment["NEXTCAL_OPEN_REPORT"], !v.isEmpty else { return }
        DispatchQueue.main.async {
            switch v {
            case "error":
                // with NEXTCAL_FAKE_SETUP_FAIL=<id> the form shows that step's failure at once (the background run records it a moment later)
                if ProblemReport.lastSetupFailure == nil, let step = SetupStep.fake { SetupStepFailure.fake(step).record() }
                problem(.error)
            case "feedback": feedbackForm()
            case "feedback-chooser": feedback()
            case "after-crash-prompt": crashPrompt()
            case _ where v.hasPrefix("view:"): ReportWindow.show(trigger: .menu, view: String(v.dropFirst(5)))
            default: problem(.menu)   // "menu" (and the old "1")
            }
        }
    }
}

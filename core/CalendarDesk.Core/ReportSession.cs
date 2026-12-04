namespace CalendarDesk.Core;

/// <summary>The form's behaviour without any window: the send state, the status line and what the buttons do. Both apps drive it and only draw it.
/// The answer of a send comes back on the caller's synchronization context (the UI thread); the proof of work runs on a worker thread.</summary>
public sealed class ReportSession
{
    public ReportForm Form { get; }
    readonly string? _url; readonly HttpMessageHandler? _handler; readonly double _timeoutScale;
    bool _closed;

    public ReportSession(ReportForm form, string? reportUrl = null, HttpMessageHandler? handler = null, double timeoutScale = 1)
    { Form = form; _url = reportUrl; _handler = handler; _timeoutScale = timeoutScale; }

    public string Status { get; private set; } = "";
    public bool Sending { get; private set; }
    public bool Sent { get; private set; }
    public string? ReportId { get; private set; }
    public bool Failed { get; private set; }
    public event Action? Changed;

    public string Title => Form.IsFeedback ? "Send Feedback" : "Report a Problem";
    public string SendLabel => Failed ? "Try Again" : Form.IsFeedback ? "Send" : "Send Report";
    public string MessageLabel => Form.IsFeedback ? "Your message" : "What happened?";
    public const string Notice = "Nothing is sent until you press Send. Private details are removed from every file below.";
    public const string NoIssues = "Nothing unusual found.";
    public const string EmailNote = "Only used to answer this report.";

    /// <summary>The form's window fits its content, as on the Mac, up to this height; a longer form scrolls.</summary>
    public const double FormMaxHeight = 780;

    /// <summary>The tallest the form's window may grow on a screen whose work area is this high: 780, or 90 % of a smaller screen.</summary>
    public static double FormHeightLimit(double workAreaHeight) => workAreaHeight > 0 ? Math.Min(FormMaxHeight, Math.Floor(workAreaHeight * 0.9)) : FormMaxHeight;

    /// <summary>Send (Try Again) is on when nothing is going on, nothing was sent, and a feedback has text.</summary>
    public bool CanPressSend => !Sending && !Sent && Form.CanSend;

    void Set(string status) { Status = status; Changed?.Invoke(); }

    /// <summary>Esc closes the window also while sending: the send carries on and its answer is dropped.</summary>
    public void Close() => _closed = true;

    public void Copied() => Set("Copied");
    public void CopiedForIssue() => Set("Paste the details into the issue");

    public async Task SendAsync()
    {
        if (!CanPressSend) return;
        if (Form.Refusal() is { } refuse) { Set(refuse); return; }
        Form.FitBody();   // on the caller's (UI) thread: the rows and View show the trimming before anything goes out
        Sending = true; Failed = false; Set("Sending…");
        SendResult r;
        try { r = await ReportService.SendAsync(Form, _url, _handler, _timeoutScale); }
        catch (Exception e) when (e is not OutOfMemoryException) { r = new SendResult(SendKind.Failed, null, ReportService.FailedText); }
        Sending = false;
        if (_closed) return;
        Sent = r.Ok; ReportId = r.Id; Failed = !r.Ok;
        Set(r.Text);
    }
}

namespace CalendarDesk.Core;

/// <summary>The marker file <c>running</c> in the app's data folder (docs/spec-report-form.md section 5): written at every GUI start, removed on a clean quit. Found at start means the last run did not quit cleanly.</summary>
public sealed class CrashMarker
{
    public const string FileName = "running";
    /// <summary>The question after an unexpected quit shows this long after start, also on top of Welcome (spec section 5).</summary>
    public const int PromptDelayMs = 1000;
    readonly string _path;
    public CrashMarker(string folder) { _path = Path.Combine(folder, FileName); }

    public string FilePath => _path;

    /// <summary>Looks for the marker, then writes a new one (pid and time). True when the last run did not quit cleanly.</summary>
    public bool StartRun()
    {
        bool found = File.Exists(_path);
        try
        {
            Directory.CreateDirectory(System.IO.Path.GetDirectoryName(_path)!);
            File.WriteAllText(_path, $"pid {Environment.ProcessId}\n{DateTimeOffset.Now:u}\n");
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        return found;
    }

    public void CleanQuit()
    {
        try { File.Delete(_path); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
}

/// <summary>The detailed setup log, <c>setup.log</c> next to the app's log file (docs/spec-report-form.md section 3). A new file for each setup run; every line is scrubbed.</summary>
public sealed class SetupLog
{
    readonly string _path; readonly Func<string, string> _scrub; readonly object _lock = new();
    public SetupLog(string path, Func<string, string>? scrub = null) { _path = path; _scrub = scrub ?? (s => ProblemReport.Filter(s)); }
    public string Path => _path;

    static string Now() => DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss", System.Globalization.CultureInfo.InvariantCulture);

    void Line(string s)
    {
        lock (_lock)
            try { File.AppendAllText(_path, _scrub(Now() + " " + s) + "\n"); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }

    /// <summary>Starts a new log (the old one is replaced).</summary>
    public void Start(string version)
    {
        lock (_lock) try { Directory.CreateDirectory(System.IO.Path.GetDirectoryName(_path)!); File.WriteAllText(_path, ""); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        Line($"setup start (version {version})");
    }

    public void Run(string step, string command) => Line($"run step={step} command=\"{command}\"");

    public void Done(string step, int? exit, string output) => Line($"done step={step} exit={(exit == null ? "none" : exit.Value.ToString())} output: {Tail(output, 5)}");

    /// <summary>The step 1 line, also written to the setup log.</summary>
    public void Failed(string stepLine) => Line(stepLine);

    public void Finished() => Line("setup finished");

    public static string Tail(string output, int n)
    {
        var lines = output.Replace("\r", "").Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0).ToList();
        return string.Join(" | ", lines.Skip(Math.Max(0, lines.Count - n)));
    }

    public string? ReadText() { try { return File.Exists(_path) ? File.ReadAllText(_path) : null; } catch (IOException) { return null; } }
}

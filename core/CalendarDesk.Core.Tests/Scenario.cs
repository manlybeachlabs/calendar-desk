using System.Globalization;
using CalendarDesk.Core;

namespace CalendarDesk.Core.Tests;

/// <summary>Where the shared test contract (shared/tests: fixtures + expected golden files) is: CALENDAR_DESK_TEST_CONTRACT (the old name CALENDAR_DESK_MAC_TESTS also works),
/// else the nearest folder above this one that holds shared/tests/expected and shared/tests/fixtures.</summary>
public static class MacTests
{
    public static string Root { get; } = Find();

    static string Find()
    {
        foreach (var name in new[] { "CALENDAR_DESK_TEST_CONTRACT", "CALENDAR_DESK_MAC_TESTS" })
        {
            var env = Environment.GetEnvironmentVariable(name);
            if (!string.IsNullOrEmpty(env) && Directory.Exists(Path.Combine(env, "expected"))) return env;
        }
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir != null)
        {
            var c = Path.Combine(dir.FullName, "shared", "tests");
            if (Directory.Exists(Path.Combine(c, "expected")) && Directory.Exists(Path.Combine(c, "fixtures"))) return c;
            dir = dir.Parent;
        }
        throw new DirectoryNotFoundException("The shared test contract (shared/tests) was not found: set CALENDAR_DESK_TEST_CONTRACT to <calendar-desk>/shared/tests");
    }

    public static string Fixture(string name) => name.Contains('/') || name.Contains('\\') ? name : Path.Combine(Root, "fixtures", name);
    public static string Expected(string name) => Path.Combine(Root, "expected", name + ".txt");
}

/// <summary>One test run's world: a fixed clock, a zone, a locale, a scratch settings folder, and the calendar source (the NEXTCAL_* variables of the Mac tests).</summary>
public sealed class Scenario : IDisposable
{
    public CoreContext Ctx { get; }
    public CalendarRegistry Registry { get; private set; }
    public string Home { get; }
    public string? IcsFile { get; set; }
    public DateTimeOffset BaseNow { get; }
    readonly bool _ownsHome;

    public Scenario(string now = "2026-12-01T09:00:00+07:00", string zone = "Asia/Ho_Chi_Minh", bool h24 = true,
                    string? ics = "sample.ics", string? fakeFiles = null, string? home = null)
    {
        BaseNow = DateTimeOffset.Parse(now, CultureInfo.InvariantCulture);
        _ownsHome = home == null;
        Home = home ?? Path.Combine(Path.GetTempPath(), "cdesk-test-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(Home);
        Ctx = new CoreContext { Zone = CoreContext.FindZone(zone) ?? throw new InvalidOperationException("zone " + zone), Use24Hour = h24, ConfigDir = Home };
        Ctx.Clock = () => BaseNow;
        IcsFile = ics == null ? null : MacTests.Fixture(ics);
        Registry = new CalendarRegistry(Ctx);
        if (fakeFiles != null) { Registry.Fake = FakeAccounts.Parse(fakeFiles.Replace("$FX", MacTests.Root + "/fixtures")); IcsFile = null; }
    }

    public List<IEventProvider> Providers()
    {
        if (Registry.Fake != null) return new() { new FakeIcsFilesProvider(Registry) };
        var p = new List<IEventProvider>();
        if (IcsFile != null) p.Add(new IcsProvider(IcsFile));
        else
        {
            var f = Path.Combine(Home, "ics-url.txt");
            if (File.Exists(f) && File.ReadAllText(f).Trim() is { Length: > 0 } t) p.Add(new IcsProvider(t));
        }
        return p;
    }

    public (DateTimeOffset From, DateTimeOffset To) Window => Loader.Window(Ctx);

    public LoadResult Load(Action<string>? log = null)
    {
        var (f, t) = Window;
        return Loader.Load(Ctx, Registry, Providers(), f, t, true, log);
    }

    public void Dispose() { if (!_ownsHome) return; try { Directory.Delete(Home, true); } catch (IOException) { } catch (UnauthorizedAccessException) { } }
}

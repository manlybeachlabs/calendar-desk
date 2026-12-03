using System.Text.Json;
namespace CalendarDesk.Linux;

/// <summary>Settings of the Linux app that the core does not hold (reminder settings and calendar ticks live in the core's own files). Stored as JSON in ~/.config/calendar-desk/settings.json.</summary>
public sealed class AppSettings
{
    public bool LiveUpdates { get; set; } = true;
    public bool UtmTags { get; set; } = true;
    public bool SetupDone { get; set; }
    public bool HideTrayHelp { get; set; }

    static string FilePath => Path.Combine(Env.ConfigDir, "settings.json");
    public static AppSettings Load()
    {
        try { return JsonSerializer.Deserialize(File.ReadAllText(FilePath), SettingsJson.Default.AppSettings) ?? new(); } catch { return new(); }
    }
    public void Save()
    {
        Directory.CreateDirectory(Env.ConfigDir);
        File.WriteAllText(FilePath, JsonSerializer.Serialize(this, SettingsJson.Default.AppSettings));
    }
}

[System.Text.Json.Serialization.JsonSerializable(typeof(AppSettings))]
[System.Text.Json.Serialization.JsonSourceGenerationOptions(WriteIndented = true)]
internal partial class SettingsJson : System.Text.Json.Serialization.JsonSerializerContext { }

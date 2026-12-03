using System.Text.Json;
namespace CalendarDesk.Linux;

/// <summary>Settings of the Linux app (the same choices as the Mac's Settings &amp; More). Stored as JSON in ~/.config/calendar-desk/settings.json.</summary>
public sealed class AppSettings
{
    /// <summary>Minutes before the start; null = Off; 0 = when it starts. Default 2.</summary>
    public int? LeadMinutes { get; set; } = 2;
    public bool AnimateTray { get; set; } = true;
    public bool CoverScreen { get; set; } = true;
    public bool NotWhileMic { get; set; } = true;
    public bool LiveUpdates { get; set; } = true;
    public bool UtmTags { get; set; } = true;
    public Dictionary<string, bool> CalendarTicks { get; set; } = new();
    public bool SetupDone { get; set; }

    public static readonly (string Title, int? Minutes)[] LeadChoices =
        { ("Off", null), ("When it starts", 0), ("1 minute before", 1), ("2 minutes before", 2), ("5 minutes before", 5), ("10 minutes before", 10) };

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

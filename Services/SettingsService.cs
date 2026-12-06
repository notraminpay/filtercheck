using System.IO;
using System.Text.Json;

namespace FilterCheck.Services;

public sealed class CustomServerEntry
{
    public string Tag { get; set; } = string.Empty;
    public string Domain { get; set; } = string.Empty;
}

public sealed class AppSettings
{
    /// <summary>"System", "Light", or "Dark"</summary>
    public string Theme { get; set; } = "System";

    public List<CustomServerEntry> CustomRealNet { get; set; } = [];
    public List<CustomServerEntry> CustomIranAccess { get; set; } = [];
    public List<CustomServerEntry> CustomIranVods { get; set; } = [];
}

public static class SettingsService
{
    private static readonly string SettingsDir = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "FilterCheck");

    private static readonly string SettingsPath = Path.Combine(SettingsDir, "settings.json");

    public static AppSettings Load()
    {
        try
        {
            if (File.Exists(SettingsPath))
            {
                var json = File.ReadAllText(SettingsPath);
                return JsonSerializer.Deserialize<AppSettings>(json) ?? new AppSettings();
            }
        }
        catch
        {
            // Ignore malformed settings and fall back to defaults
        }
        return new AppSettings();
    }

    public static void Save(AppSettings settings)
    {
        try
        {
            Directory.CreateDirectory(SettingsDir);
            var json = JsonSerializer.Serialize(settings, new JsonSerializerOptions { WriteIndented = true });
            File.WriteAllText(SettingsPath, json);
        }
        catch
        {
            // Ignore disk write failures
        }
    }
}

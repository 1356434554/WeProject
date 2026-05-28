using System.Configuration;

namespace ProjectSync.Properties;

internal sealed class Settings : ApplicationSettingsBase
{
    private static readonly Settings defaultInstance = (Settings)Synchronized(new Settings());

    public static Settings Default => defaultInstance;

    [UserScopedSetting]
    [DefaultSettingValue("")]
    public string UserDisplayName
    {
        get => (string)this[nameof(UserDisplayName)];
        set { this[nameof(UserDisplayName)] = value; }
    }

    [UserScopedSetting]
    [DefaultSettingValue("")]
    public string LastProjectCode
    {
        get => (string)this[nameof(LastProjectCode)];
        set { this[nameof(LastProjectCode)] = value; }
    }
}

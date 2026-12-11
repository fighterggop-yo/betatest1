-- Brand.lua | Single source of truth for the client's identity.
-- Change the values below to rename the whole script: window title, log tag,
-- saved settings file, global keys, and the module download URL.

return {
    Name = "OPINTHECHAT",            -- window title
    Short = "OP",                    -- initials shown on the logo / minimised bubble
    Tag = "[OPINTHECHAT]",           -- prefix on console warnings
    GuiName = "OPINTHECHATUI",       -- ScreenGui instance name
    SettingsFile = "OPINTHECHAT_Settings.json",
    LegacySettingsFile = "MyBloxFruitScript_Settings.json", -- migrated on first run
    EnvPrefix = "OPINTHECHAT",       -- getgenv() key prefix (keeps reloads separate)
     Repo = "fighterggop-yo/opinthechat", -- raw.githubusercontent.com/<Repo>/<Branch>
    Branch = "main",
    Build = "20261211-1",
}

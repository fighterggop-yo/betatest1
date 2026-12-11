return function(Env, Brand)
    local HttpService = game:GetService("HttpService")
    Brand = Brand or {
        Name = "OPINTHECHAT",
        Tag = "[OPINTHECHAT]",
        EnvPrefix = "OPINTHECHAT",
        SettingsFile = "OPINTHECHAT_Settings.json",
    }
    local SETTINGS_FILE = Brand.SettingsFile
    local LEGACY_SETTINGS_FILE = Brand.LegacySettingsFile
    local SETTINGS_VERSION = 4
    local HasFileStorage = type(readfile) == "function" and type(writefile) == "function"

    local ValidFarmWeapons = {
        Melee = true,
        Sword = true,
        Gun = true,
        ["Blox Fruit"] = true,
    }

    local function ReadSettingsFile(FileName)
        if not HasFileStorage or type(FileName) ~= "string" or FileName == "" then
            return nil
        end

        local ReadSuccess, Raw = pcall(readfile, FileName)
        if not ReadSuccess or type(Raw) ~= "string" or Raw == "" then
            return nil
        end

        local DecodeSuccess, Data = pcall(function()
            return HttpService:JSONDecode(Raw)
        end)

        -- Versions 1 through 3 are migrated in memory; the next save writes version 4.
        if not DecodeSuccess or type(Data) ~= "table"
            or (Data.Version ~= 1 and Data.Version ~= 2 and Data.Version ~= 3 and Data.Version ~= SETTINGS_VERSION) then
            warn(Brand.Tag .. " Saved settings file " .. tostring(FileName) .. " is invalid or uses an unsupported version.")
            return nil
        end

        return Data
    end

    -- Prefer the branded file; fall back once to the previous name so saved
    -- preferences survive the rename.
    local SavedSettings = ReadSettingsFile(SETTINGS_FILE)
    local MigratedSettings = false
    if not SavedSettings and LEGACY_SETTINGS_FILE then
        SavedSettings = ReadSettingsFile(LEGACY_SETTINGS_FILE)
        MigratedSettings = SavedSettings ~= nil
    end

    local ConfigKey = Brand.EnvPrefix .. "Config"
    local Config = Env[ConfigKey]
    if type(Config) ~= "table" then
        Config = {}
        Env[ConfigKey] = Config
    end

    if SavedSettings then
        if SavedSettings.AttackSpeed ~= nil then
            Config.AttackSpeed = SavedSettings.AttackSpeed
        end
        if SavedSettings.AttackRange ~= nil then
            Config.AttackRange = SavedSettings.AttackRange
        end
        if type(SavedSettings.FreezeTargets) == "boolean" then
            Config.FreezeTargets = SavedSettings.FreezeTargets
        end
        if SavedSettings.AutoStatAmount ~= nil then
            Config.AutoStatAmount = SavedSettings.AutoStatAmount
        end
        if type(SavedSettings.AutoStatPriority) == "table" then
            Config.AutoStatPriority = SavedSettings.AutoStatPriority
        end
        if type(SavedSettings.FarmWeapon) == "string"
            and ValidFarmWeapons[SavedSettings.FarmWeapon] then
            Config.FarmWeapon = SavedSettings.FarmWeapon
        end
        if SavedSettings.FarmBringDistance ~= nil then
            local SavedDistance = tonumber(SavedSettings.FarmBringDistance)
            -- 300 was the old default. Move that default to 200, but preserve custom values.
            if SavedSettings.Version < SETTINGS_VERSION and SavedDistance == 300 then
                SavedDistance = 200
            end
            Config.FarmBringDistance = SavedDistance
        end
        if type(SavedSettings.AutoHakiEnabled) == "boolean" then
            Config.AutoHakiEnabled = SavedSettings.AutoHakiEnabled
        end
        if type(SavedSettings.WalkOnWaterEnabled) == "boolean" then
            Config.WalkOnWaterEnabled = SavedSettings.WalkOnWaterEnabled
        end
    end

    local StatOptions = {
        { Label = "Melee", Value = "Melee" },
        { Label = "Defense", Value = "Defense" },
        { Label = "Sword", Value = "Sword" },
        { Label = "Gun", Value = "Gun" },
        { Label = "Blox Fruit", Value = "Demon Fruit" },
        { Label = "None", Value = "None" },
    }

    local ValidStatValues = {}
    local StatLabels = {}
    for _, Option in ipairs(StatOptions) do
        ValidStatValues[Option.Value] = true
        StatLabels[Option.Value] = Option.Label
    end

    local DefaultPriority = { "Melee", "Defense", "Sword" }

    -- Auto Farm/attack/stat toggles are session-only; Bring and Haki preferences persist.
    Config.Enabled = false
    Config.FreezeTargets = Config.FreezeTargets == true
    Config.AutoStatEnabled = false
    Config.AutoFarmEnabled = false
    if SavedSettings and type(SavedSettings.AutoFarmBringEnabled) == "boolean" then
        Config.AutoFarmBringEnabled = SavedSettings.AutoFarmBringEnabled
    else
        Config.AutoFarmBringEnabled = true
    end
    Config.AutoHakiEnabled = Config.AutoHakiEnabled ~= false
    Config.WalkOnWaterEnabled = Config.WalkOnWaterEnabled == true
    Config.AttackSpeed = math.clamp(tonumber(Config.AttackSpeed) or 0.12, 0.12, 0.14)
    Config.AttackRange = math.clamp(tonumber(Config.AttackRange) or 60, 55, 60)
    Config.AutoStatAmount = math.clamp(math.floor(tonumber(Config.AutoStatAmount) or 1), 1, 1000)
    Config.FarmWeapon = ValidFarmWeapons[Config.FarmWeapon] and Config.FarmWeapon or "Melee"
    Config.FarmBringDistance = math.clamp(
        math.floor((tonumber(Config.FarmBringDistance) or 200) / 10 + 0.5) * 10,
        30,
        1000
    )

    if type(Config.AutoStatPriority) ~= "table" then
        Config.AutoStatPriority = {}
    end

    local UsedPriorities = {}
    for Index = 1, 3 do
        local Value = Config.AutoStatPriority[Index]
        if not ValidStatValues[Value] then
            Value = DefaultPriority[Index]
        end

        if Value ~= "None" and UsedPriorities[Value] then
            for _, DefaultValue in ipairs(DefaultPriority) do
                if not UsedPriorities[DefaultValue] then
                    Value = DefaultValue
                    break
                end
            end
        end

        Config.AutoStatPriority[Index] = Value
        if Value ~= "None" then
            UsedPriorities[Value] = true
        end
    end

    local StateKey = Brand.EnvPrefix .. "State"
    local State = Env[StateKey]
    if type(State) ~= "table" then
        State = {
            Generation = 0,
            TargetCount = 0,
        }
        Env[StateKey] = State
    end

    State.FrozenNPCs = type(State.FrozenNPCs) == "table" and State.FrozenNPCs or {}
    State.RegisterHit = nil
    State.HitId = nil
    State.HookInstalled = nil
    State.HookError = nil
    State.LastError = nil
    State.ManualFastAttackEnabled = false
    State.AutoFarmAttackEnabled = false
    State.AutoFarmTargetName = nil
    State.AutoFarmLockEnabled = false

    if type(State.UIConnections) == "table" then
        for _, Connection in ipairs(State.UIConnections) do
            pcall(function()
                Connection:Disconnect()
            end)
        end
    end
    State.UIConnections = {}

    State.Generation = (State.Generation or 0) + 1
    State.Config = Config
    State.TargetCount = 0

    local Generation = State.Generation

    local function KeepUIConnection(Connection)
        State.UIConnections[#State.UIConnections + 1] = Connection
        return Connection
    end

    local SaveQueued = false

    local function SaveSettings()
        if not HasFileStorage then
            return false
        end

        if SaveQueued then
            return true
        end

        SaveQueued = true
        task.delay(0.7, function()
            SaveQueued = false
            if State.Generation ~= Generation then
                return
            end

            local Data = {
                Version = SETTINGS_VERSION,
                AttackSpeed = Config.AttackSpeed,
                AttackRange = Config.AttackRange,
                FreezeTargets = Config.FreezeTargets == true,
                AutoStatAmount = Config.AutoStatAmount,
                AutoStatPriority = {
                    Config.AutoStatPriority[1],
                    Config.AutoStatPriority[2],
                    Config.AutoStatPriority[3],
                },
                FarmWeapon = Config.FarmWeapon,
                FarmBringDistance = Config.FarmBringDistance,
                AutoHakiEnabled = Config.AutoHakiEnabled == true,
                WalkOnWaterEnabled = Config.WalkOnWaterEnabled == true,
                AutoFarmBringEnabled = Config.AutoFarmBringEnabled == true,
            }

            local EncodeSuccess, Encoded = pcall(function()
                return HttpService:JSONEncode(Data)
            end)
            if not EncodeSuccess then
                warn(Brand.Tag .. " Could not encode settings: " .. tostring(Encoded))
                return
            end

            local WriteSuccess, WriteError = pcall(writefile, SETTINGS_FILE, Encoded)
            if not WriteSuccess then
                warn(Brand.Tag .. " Could not save settings: " .. tostring(WriteError))
            end
        end)

        return true
    end

    if not HasFileStorage then
        warn(Brand.Tag .. " Persistent settings unavailable: executor must support readfile and writefile.")
    end

    -- Write the migrated values under the new file name right away.
    if MigratedSettings then
        SaveSettings()
    end

    return {
        Brand = Brand,
        Config = Config,
        State = State,
        Generation = Generation,
        StatOptions = StatOptions,
        StatLabels = StatLabels,
        KeepUIConnection = KeepUIConnection,
        SaveSettings = SaveSettings,
    }
end

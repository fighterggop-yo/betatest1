-- OPINTHECHAT | Modular Client Loader
-- Rebrand: edit src/Brand.lua. It sets the window name, log tag, settings file,
-- global keys, and the hosted repo used for every module download.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Enemies = workspace:WaitForChild("Enemies")
local Net = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Net")

local RegisterAttack = Net:WaitForChild("RE/RegisterAttack")
local RegisterHit = Net:WaitForChild("RE/RegisterHit")
local CommF = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CommF_")

local Env = (type(getgenv) == "function" and getgenv()) or _G

-- OPINTHECHAT loader
-- 1. Fetch Brand.lua to learn the real repo, branch and build.
-- 2. Load every module from either "src/" or the repo root, so both upload
--    layouts work and a stale Brand.lua cannot break the URLs.

local BOOTSTRAP_NAME = "OPINTHECHAT"
local REPO = "fighterggop-yo/opinthechat"
local BRANCH = "main"
local MODULE_BUILD = "20261211-1"

local Brand
local MODULE_BASE = ""

local function MakeBases(Roots, TargetBranch)
    local Bases = {}
    local Seen = {}

    for _, Root in ipairs(Roots) do
        if type(Root) == "string" and Root ~= "" and not Seen[Root] then
            Seen[Root] = true
            local Base = "https://raw.githubusercontent.com/" .. Root .. "/" .. TargetBranch .. "/"
            Bases[#Bases + 1] = Base .. "src/"
            Bases[#Bases + 1] = Base
        end
    end

    return Bases
end

local function FetchModule(Name, Bases, IsDataModule)
    local Errors = {}

    for _, Base in ipairs(Bases) do
        local Success, Result = pcall(function()
            local Source = game:HttpGet(Base .. Name .. ".lua?build=" .. MODULE_BUILD)
            local Chunk, CompileError = loadstring(Source)
            assert(Chunk, CompileError or "compile failed")

            local Module = Chunk()
            assert(type(Module) == "function" or IsDataModule == true, Name .. " must return an initializer")
            return Module
        end)

        if Success then
            MODULE_BASE = Base
            return Result
        end

        Errors[#Errors + 1] = Base .. Name .. ".lua -> " .. tostring(Result)
    end

    error("[" .. tostring(Brand and Brand.Name or BOOTSTRAP_NAME) .. "] Failed to load " .. Name
        .. ":\n" .. table.concat(Errors, "\n"), 0)
end

Brand = FetchModule("Brand", MakeBases({ REPO }, BRANCH), true)
assert(type(Brand) == "table", "Brand.lua must return a table")

if type(Brand.Branch) == "string" and Brand.Branch ~= "" then
    BRANCH = Brand.Branch
end
if type(Brand.Build) == "string" and Brand.Build ~= "" then
    MODULE_BUILD = Brand.Build
end

-- Brand.Repo is authoritative, but the compiled-in REPO stays as a fallback in
-- case the copy on GitHub still points at an older repo name.
local ALL_BASES = MakeBases({ Brand.Repo, REPO }, BRANCH)

-- Start with the base that already worked for Brand.lua, so each module costs
-- one request instead of re-probing every candidate.
local MODULE_BASES = {}
MODULE_BASES[1] = MODULE_BASE
for _, Base in ipairs(ALL_BASES) do
    if Base ~= MODULE_BASE then
        MODULE_BASES[#MODULE_BASES + 1] = Base
    end
end

-- Normalise Brand so downstream modules (SeaUnlock's queued loader after a
-- teleport) build URLs from the repo that actually answered.
Brand.Repo = REPO
Brand.Branch = BRANCH

local function LoadModule(Name)
    return FetchModule(Name, MODULE_BASES, false)
end

local ConfigFactory = LoadModule("Config")
local CacheFactory = LoadModule("Cache")
local UIFactory = LoadModule("UI")
local FastAttackFactory = LoadModule("FastAttack")
local AutoStatFactory = LoadModule("AutoStat")
local EnemyUtilsFactory = LoadModule("EnemyUtils")
local QuestDataFactory = LoadModule("QuestData")
local MovementFactory = LoadModule("Movement")
local WeaponUtilsFactory = LoadModule("WeaponUtils")
local BringFactory = LoadModule("Bring")
local SettingsFactory = LoadModule("Settings")
local ShopFactory = LoadModule("Shop")
local FruitFactory = LoadModule("Fruit")
local SeaUnlockFactory = LoadModule("SeaUnlock")
local AutoFarmFactory = LoadModule("AutoFarm")
local AutoHakiFactory = LoadModule("AutoHaki")
local MiscFactory = LoadModule("Misc")
local IslandsFactory = LoadModule("Islands")
local TeleportFactory = LoadModule("Teleport")
local SeaFactory = LoadModule("Sea")
local FruitFinderFactory = LoadModule("FruitFinder")
local BossesFactory = LoadModule("Bosses")
local LootFactory = LoadModule("Loot")
local MasteryFactory = LoadModule("Mastery")
local QuestsFactory = LoadModule("Quests")
local RaidsFactory = LoadModule("Raids")
local RaceFactory = LoadModule("Race")
local ESPFactory = LoadModule("ESP")
local PlayersFactory = LoadModule("Players")
local ServerFactory = LoadModule("Server")
local CombatFactory = LoadModule("Combat")
local ExtrasFactory = LoadModule("Extras")

local Shared = ConfigFactory(Env, Brand)
local ResumeKey = Brand.EnvPrefix .. "ResumeAutoFarmAfterSea2"
if Env[ResumeKey] == true then
    Shared.State.ResumeAutoFarmAfterSea2 = true
    Env[ResumeKey] = nil
end

local Context = {
    Brand = Brand,
    Config = Shared.Config,
    State = Shared.State,
    Env = Env,
    Generation = Shared.Generation,
    StatOptions = Shared.StatOptions,
    StatLabels = Shared.StatLabels,
    KeepUIConnection = Shared.KeepUIConnection,
    SaveSettings = Shared.SaveSettings,

    LocalPlayer = LocalPlayer,
    CoreGui = CoreGui,
    UserInputService = UserInputService,
    ReplicatedStorage = ReplicatedStorage,
    Workspace = workspace,
    Enemies = Enemies,
    RegisterAttack = RegisterAttack,
    RegisterHit = RegisterHit,
    CommF = CommF,
    Players = Players,
}

Context.EnemyUtils = EnemyUtilsFactory(Context)
Context.Cache = CacheFactory(Context)
Context.UI = UIFactory(Context)
Context.WeaponUtils = WeaponUtilsFactory(Context)
Context.Movement = MovementFactory(Context)
Context.QuestData = QuestDataFactory(Context)
Context.Bring = BringFactory(Context)
Context.SeaUnlock = SeaUnlockFactory(Context)
Context.Islands = IslandsFactory()

FastAttackFactory(Context)
AutoStatFactory(Context)
MiscFactory(Context)
SettingsFactory(Context)
ShopFactory(Context)
FruitFactory(Context)
FruitFinderFactory(Context)
BossesFactory(Context)
LootFactory(Context)
MasteryFactory(Context)
QuestsFactory(Context)
RaidsFactory(Context)
RaceFactory(Context)
ESPFactory(Context)
PlayersFactory(Context)
ServerFactory(Context)
CombatFactory(Context)
ExtrasFactory(Context)
TeleportFactory(Context)
SeaFactory(Context)
AutoFarmFactory(Context)
AutoHakiFactory(Context)

warn(Brand.Tag .. " Loaded build " .. MODULE_BUILD .. ". Farm, Bosses, Loot, Mastery, Attack, Combat, Fruit, Quests, Raids, Shop, Teleport, Sea, Race, ESP, Players, Server, Extras, Misc, and Settings are ready.")

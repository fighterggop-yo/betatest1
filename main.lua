-- OPINTHECHAT | Modular Client Loader
-- Rebrand: edit src/Brand.lua. It sets the window name, log tag, settings file,
-- global keys, and the hosted repo used for every module download.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CoreGui
pcall(function()
    CoreGui = game:GetService("CoreGui")
end)
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer

-- A loader that dies on line 12 shows nothing at all, which is the hardest
-- thing to debug on a phone. This draws the reason on screen instead, using
-- only Instance.new so it works even when every module failed.
local FatalShown = false

local function ShowFatal(Message)
    if FatalShown then
        return
    end
    local Text = tostring(Message)
    pcall(function()
        warn("[OPINTHECHAT] " .. Text)
    end)

    local Ok, Screen = pcall(function()
        local PlayerGui = Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerGui")
        local Parent = PlayerGui or CoreGui
        local Existing = Parent and Parent:FindFirstChild("OPINTHECHATError")
        if Existing then
            Existing:Destroy()
        end

        local Gui = Instance.new("ScreenGui")
        Gui.Name = "OPINTHECHATError"
        Gui.ResetOnSpawn = false
        Gui.IgnoreGuiInset = true

        local Frame = Instance.new("Frame")
        Frame.Size = UDim2.new(0, 330, 0, 170)
        Frame.Position = UDim2.new(0.5, -165, 0, 60)
        Frame.BackgroundColor3 = Color3.fromRGB(22, 24, 30)
        Frame.BorderSizePixel = 0
        Frame.Parent = Gui

        local Corner = Instance.new("UICorner")
        Corner.CornerRadius = UDim.new(0, 8)
        Corner.Parent = Frame

        local Title = Instance.new("TextLabel")
        Title.Position = UDim2.new(0, 12, 0, 10)
        Title.Size = UDim2.new(1, -24, 0, 18)
        Title.BackgroundTransparency = 1
        Title.Font = Enum.Font.GothamBold
        Title.TextSize = 13
        Title.TextXAlignment = Enum.TextXAlignment.Left
        Title.TextColor3 = Color3.fromRGB(230, 120, 120)
        Title.Text = "OPINTHECHAT could not start"
        Title.Parent = Frame

        local Body = Instance.new("TextLabel")
        Body.Position = UDim2.new(0, 12, 0, 32)
        Body.Size = UDim2.new(1, -24, 1, -44)
        Body.BackgroundTransparency = 1
        Body.Font = Enum.Font.Gotham
        Body.TextSize = 10
        Body.TextWrapped = true
        Body.TextXAlignment = Enum.TextXAlignment.Left
        Body.TextYAlignment = Enum.TextYAlignment.Top
        Body.TextColor3 = Color3.fromRGB(210, 214, 224)
        Body.Text = Text
        Body.Parent = Frame

        Gui.Parent = Parent
    end)

    FatalShown = Ok

    if not Ok then
        -- Last resort: at least leave it in the executor console.
        print("[OPINTHECHAT] " .. Text)
    end
end

-- WaitForChild without a timeout blocks forever. In a game that is not Blox
-- Fruits that looks exactly like a broken script, so time out and explain.
local function Require(Parent, Name, Path, Seconds)
    local Found = Parent and Parent:FindFirstChild(Name)
    if Found then
        return Found
    end

    local Ok, Result = pcall(function()
        return Parent:WaitForChild(Name, Seconds or 8)
    end)

    if Ok and Result then
        return Result
    end

    error("Missing " .. (Path or Name) .. " in this game. OPINTHECHAT only supports Blox Fruits.", 0)
end

if LocalPlayer == nil then
    ShowFatal("No LocalPlayer yet. Load the script after the game has finished joining.")
    return
end

if type(loadstring) ~= "function" then
    ShowFatal("This executor has no loadstring, so OPINTHECHAT cannot load its modules. Use an executor that supports loadstring, or the single-file build.")
    return
end

-- These lookups used to sit outside every guard, so a game that was still
-- loading aborted here with no window and no message. Now the failure is shown.
local Lookup = {}
do
    local Ok, Err = pcall(function()
        Lookup.Enemies = Require(workspace, "Enemies", "workspace.Enemies")
        Lookup.Modules = Require(ReplicatedStorage, "Modules", "ReplicatedStorage.Modules")
        Lookup.Net = Require(Lookup.Modules, "Net", "ReplicatedStorage.Modules.Net")
        Lookup.RegisterAttack = Require(Lookup.Net, "RE/RegisterAttack", "Net.RE/RegisterAttack")
        Lookup.RegisterHit = Require(Lookup.Net, "RE/RegisterHit", "Net.RE/RegisterHit")
        Lookup.Remotes = Require(ReplicatedStorage, "Remotes", "ReplicatedStorage.Remotes")
        Lookup.CommF = Require(Lookup.Remotes, "CommF_", "Remotes.CommF_")
    end)

    if not Ok then
        ShowFatal(tostring(Err))
        return
    end
end

local Enemies = Lookup.Enemies
local Modules = Lookup.Modules
local Net = Lookup.Net
local RegisterAttack = Lookup.RegisterAttack
local RegisterHit = Lookup.RegisterHit
local Remotes = Lookup.Remotes
local CommF = Lookup.CommF

local Env = (type(getgenv) == "function" and getgenv()) or _G

-- OPINTHECHAT loader
-- 1. Fetch Brand.lua to learn the real repo, branch and build.
-- 2. Load every module from either "src/" or the repo root, so both upload
--    layouts work and a stale Brand.lua cannot break the URLs.

local BOOTSTRAP_NAME = "OPINTHECHAT"

-- Repos are tried in order. The first one that answers is used for every
-- module. New test repo first, then the original as a fallback so an existing
-- install keeps working during a rename.
local REPO = "fighterggop-yo/betatest1"
local REPO_FALLBACKS = { "fighterggop-yo/opinthechat" }
local BRANCH = "main"
local MODULE_BUILD = "20261211-2"

local function RepoList()
    local List = { REPO }
    for Index = 1, #REPO_FALLBACKS do
        local Other = REPO_FALLBACKS[Index]
        if Other ~= REPO then
            List[#List + 1] = Other
        end
    end
    return List
end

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
    if #Bases == 0 then
        error("No module hosts configured for " .. Name, 0)
    end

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

-- Everything below runs inside pcall so a missing module or a runtime error
-- in any feature still ends with a readable message instead of a blank screen.
-- The body keeps its original indentation to stay diff-friendly.
local function Boot()
Brand = FetchModule("Brand", MakeBases(RepoList(), BRANCH), true)
assert(type(Brand) == "table", "Brand.lua must return a table")

if type(Brand.Branch) == "string" and Brand.Branch ~= "" then
    BRANCH = Brand.Branch
end
if type(Brand.Build) == "string" and Brand.Build ~= "" then
    MODULE_BUILD = Brand.Build
end

-- REPO here is authoritative, never Brand.Repo. If Brand.lua on the host were
-- stale it would otherwise answer first and the client would quietly mix
-- modules from two repos. Fallbacks only run when the main repo is unreachable.
local ALL_BASES = MakeBases({ REPO, table.unpack(REPO_FALLBACKS) }, BRANCH)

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
-- teleport) build URLs from the repo that actually answered, even if the
-- hosted Brand.lua is out of date.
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

end

local Ok, Err = pcall(Boot)
if not Ok then
    ShowFatal(tostring(Err))
end

-- Blox Fruits | Automatic First-to-Second-Sea Unlock
-- Runs only while Auto Farm Level is enabled and the player is Level 700+ in Sea 1.
-- Server progress flags are authoritative; local door/NPC state is used only as a fallback.

return function(Context)
    local Brand = Context.Brand
    local Config = Context.Config
    local State = Context.State
    local LocalPlayer = Context.LocalPlayer
    local ReplicatedStorage = Context.ReplicatedStorage
    local Workspace = Context.Workspace or workspace
    local CommF = Context.CommF
    local Movement = Context.Movement
    local WeaponUtils = Context.WeaponUtils
    local Enemies = Context.Enemies or Workspace:FindFirstChild("Enemies")
    local Env = Context.Env or _G

    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local OnTalkToNPC = Remotes and Remotes:FindFirstChild("OnTalkToNPC")

    local PRISON_APPROACH = Vector3.new(4849.30, 5.65, 719.61)
    local ICE_DOOR_APPROACH = Vector3.new(1290, 24, -1357)
    local ICE_BOSS_SPAWN = Vector3.new(1266.09, 26.18, -1399.58)
    local MIDDLE_TOWN_CAPTAIN = Vector3.new(-1130.2, 9.2, 1714.9)

    local BOSS_NAMES = {
        ["Ice Admiral [Lv. 700] [Boss]"] = true,
        ["Ice Admiral"] = true,
    }

    local PROGRESS_POLL_INTERVAL = 1.5
    local TALK_RETRY_INTERVAL = 2.5
    local USE_KEY_RETRY_INTERVAL = 2.5
    local TRAVEL_RETRY_INTERVAL = 5
    local MOVE_RETRY_INTERVAL = 2.5
    local MOVE_ARRIVAL_DISTANCE = 14

    local CachedProgress = nil
    local LastProgressAt = 0
    local NextProgressQueryAt = 0
    local NextTalkAt = 0
    local NextUseKeyAt = 0
    local NextTravelAt = 0
    local NextMoveAt = 0
    local LastMoveTarget = nil
    local TalkedToDetectiveAfterBoss = false
    local TalkedToCaptain = false
    local QueuedTeleportLoader = false

    local function GetCurrentSea()
        if Movement and type(Movement.GetSeaId) == "function" then
            local Success, Sea = pcall(Movement.GetSeaId)
            if Success then
                return Sea
            end
        end
        return nil
    end

    local function GetCharacter()
        return LocalPlayer and LocalPlayer.Character or nil
    end

    local function GetRoot()
        return Movement and Movement.GetRoot and Movement.GetRoot() or nil
    end

    local function GetHumanoid()
        local Character = GetCharacter()
        return Character and Character:FindFirstChildOfClass("Humanoid") or nil
    end

    local function QueryProgress()
        local Now = os.clock()
        if Now < NextProgressQueryAt then
            if CachedProgress and Now - LastProgressAt <= 8 then
                return CachedProgress
            end
            return nil
        end

        NextProgressQueryAt = Now + PROGRESS_POLL_INTERVAL
        local Success, Result = pcall(function()
            return CommF:InvokeServer("DressrosaQuestProgress")
        end)

        if Success
            and type(Result) == "table"
            and type(Result.UsedKey) == "boolean"
            and type(Result.KilledIceBoss) == "boolean" then
            CachedProgress = {
                UsedKey = Result.UsedKey,
                KilledIceBoss = Result.KilledIceBoss,
            }
            LastProgressAt = Now
            return CachedProgress
        end

        if CachedProgress and Now - LastProgressAt <= 8 then
            return CachedProgress
        end

        return nil
    end

    local function FindNPC(Name)
        local NPCs = Workspace:FindFirstChild("NPCs")
        if not NPCs then
            return nil
        end
        return NPCs:FindFirstChild(Name)
    end

    local function GetNPCApproach(NPC, Fallback)
        if NPC then
            local Root = NPC:FindFirstChild("HumanoidRootPart")
                or NPC.PrimaryPart
                or NPC:FindFirstChildWhichIsA("BasePart", true)
            if Root and Root:IsA("BasePart") then
                return Root.Position + Vector3.new(0, 2, 4)
            end

            if NPC:IsA("Model") then
                local Success, Pivot = pcall(function()
                    return NPC:GetPivot()
                end)
                if Success then
                    return Pivot.Position + Vector3.new(0, 2, 4)
                end
            end
        end
        return Fallback
    end

    local function MoveNear(Target, ArrivalDistance)
        local Root = GetRoot()
        if not Root or typeof(Target) ~= "Vector3" then
            return false
        end

        local Distance = (Root.Position - Target).Magnitude
        local Radius = ArrivalDistance or MOVE_ARRIVAL_DISTANCE
        if Distance <= Radius then
            if Movement and Movement.HoldPosition then
                Movement.HoldPosition(Target)
            end
            LastMoveTarget = Target
            NextMoveAt = 0
            return true
        end

        local Now = os.clock()
        local SameTarget = LastMoveTarget
            and (LastMoveTarget - Target).Magnitude <= 8
        if SameTarget and Now < NextMoveAt then
            return false
        end

        LastMoveTarget = Target
        NextMoveAt = Now + MOVE_RETRY_INTERVAL
        local Success = Movement.MoveTo(Target, 160, true)
        local UpdatedRoot = GetRoot()
        if Success and UpdatedRoot and (UpdatedRoot.Position - Target).Magnitude <= Radius + 4 then
            NextMoveAt = 0
            return true
        end

        return false
    end

    local function FindKey()
        local Character = GetCharacter()
        local Backpack = LocalPlayer
            and (LocalPlayer:FindFirstChildOfClass("Backpack") or LocalPlayer:FindFirstChild("Backpack"))

        local Equipped = Character and Character:FindFirstChild("Key")
        if Equipped and Equipped:IsA("Tool") then
            return Equipped
        end

        local Stored = Backpack and Backpack:FindFirstChild("Key")
        if Stored and Stored:IsA("Tool") then
            return Stored
        end

        return nil
    end

    local function EquipKey()
        local Key = FindKey()
        local Character = GetCharacter()
        local Humanoid = GetHumanoid()
        if not Key or not Character or not Humanoid then
            return false
        end

        if Key.Parent ~= Character then
            local Success = pcall(function()
                Humanoid:EquipTool(Key)
            end)
            if not Success then
                return false
            end
        end

        return Key.Parent == Character
    end

    local function IsIceDoorOpen()
        local Map = Workspace:FindFirstChild("Map")
        local Ice = Map and Map:FindFirstChild("Ice")
        local Door = Ice and Ice:FindFirstChild("Door")
        if not Door then
            return false
        end

        local Part = Door:IsA("BasePart") and Door
            or Door:FindFirstChildWhichIsA("BasePart", true)
        return Part ~= nil and Part.CanCollide == false and Part.Transparency >= 0.95
    end

    local function TalkToNPC(NPC)
        if not NPC or os.clock() < NextTalkAt then
            return false
        end

        NextTalkAt = os.clock() + TALK_RETRY_INTERVAL
        if OnTalkToNPC and OnTalkToNPC:IsA("RemoteEvent") then
            pcall(function()
                OnTalkToNPC:FireServer(NPC)
            end)
            task.wait(0.15)
        end
        return true
    end

    local function RequestDetectiveKey(NPC)
        if not TalkToNPC(NPC) then
            return false
        end

        pcall(function()
            CommF:InvokeServer("DressrosaQuestProgress", "Detective")
        end)
        return true
    end

    local function FindIceBoss()
        if not Enemies then
            return nil
        end

        for _, Model in ipairs(Enemies:GetChildren()) do
            if BOSS_NAMES[Model.Name] then
                local Humanoid = Model:FindFirstChildOfClass("Humanoid")
                local Root = Model:FindFirstChild("HumanoidRootPart") or Model.PrimaryPart
                if Humanoid and Humanoid.Health > 0 and Root and Root:IsA("BasePart") then
                    return Model, Humanoid, Root
                end
            end
        end

        return nil
    end

    local function GetBossWaitPosition()
        local Template = ReplicatedStorage:FindFirstChild("Ice Admiral [Lv. 700] [Boss]", true)
            or ReplicatedStorage:FindFirstChild("Ice Admiral", true)
        if Template and Template:IsA("Model") then
            local Root = Template:FindFirstChild("HumanoidRootPart") or Template.PrimaryPart
            if Root and Root:IsA("BasePart") then
                return Root.Position + Vector3.new(0, 22, 0)
            end
        end
        return ICE_BOSS_SPAWN + Vector3.new(0, 22, 0)
    end

    local function QueueLoaderAfterTeleport()
        if QueuedTeleportLoader then
            return
        end
        QueuedTeleportLoader = true

        local Queue = Env.queue_on_teleport or Env.queueonteleport
        if type(Queue) == "function" then
            local Loader = table.concat({
                'local E=(type(getgenv)=="function" and getgenv()) or _G; E.',
                Brand.EnvPrefix,
                'ResumeAutoFarmAfterSea2=true; loadstring(game:HttpGet("https://raw.githubusercontent.com/',
                Brand.Repo,
                '/',
                Brand.Branch,
                '/main.lua"))()',
            })
            pcall(Queue, Loader)
        end
    end

    local function StepForKey(Progress)
        local Key = FindKey()
        if not Key then
            local Detective = FindNPC("Military Detective")
            local Target = GetNPCApproach(Detective, PRISON_APPROACH)
            if not MoveNear(Target, 15) then
                return true, "SEA 2: FLYING TO MILITARY DETECTIVE", nil
            end

            if Detective then
                RequestDetectiveKey(Detective)
                return true, "SEA 2: REQUESTING KEY FROM DETECTIVE", nil
            end

            return true, "SEA 2: WAITING FOR MILITARY DETECTIVE", nil
        end

        if not EquipKey() then
            return true, "SEA 2: EQUIPPING KEY", nil
        end

        if not Progress.UsedKey and not IsIceDoorOpen() then
            if not MoveNear(ICE_DOOR_APPROACH, 12) then
                return true, "SEA 2: CARRYING KEY TO ICE DOOR", nil
            end

            local Now = os.clock()
            if Now >= NextUseKeyAt then
                NextUseKeyAt = Now + USE_KEY_RETRY_INTERVAL
                pcall(function()
                    CommF:InvokeServer("DressrosaQuestProgress", "UseKey")
                end)
            end

            return true, "SEA 2: USING KEY AT ICE DOOR", nil
        end

        return true, "SEA 2: ICE DOOR OPENED", nil
    end

    local function StepForIceAdmiral()
        local Boss, Humanoid, BossRoot = FindIceBoss()
        if not Boss then
            local WaitPosition = GetBossWaitPosition()
            MoveNear(WaitPosition, MOVE_ARRIVAL_DISTANCE)
            return true, "SEA 2: WAITING FOR ICE ADMIRAL", nil
        end

        local HoverPosition = BossRoot.Position + Vector3.new(0, 22, 0)
        if not MoveNear(HoverPosition, 16) then
            return true, "SEA 2: MOVING ABOVE ICE ADMIRAL", nil
        end

        local Weapon = WeaponUtils and WeaponUtils.Equip(Config.FarmWeapon or "Melee")
        if not Weapon then
            return true, "SEA 2: WAITING FOR FARM WEAPON", nil
        end

        if Humanoid.Health > 0 then
            return true, "SEA 2: FIGHTING ICE ADMIRAL", Boss.Name
        end

        return true, "SEA 2: WAITING FOR BOSS CONFIRMATION", nil
    end

    local function StepBackToDetective()
        local Detective = FindNPC("Military Detective")
        local Target = GetNPCApproach(Detective, PRISON_APPROACH)
        if not MoveNear(Target, 15) then
            return true, "SEA 2: RETURNING TO MILITARY DETECTIVE", nil
        end

        if not Detective then
            return true, "SEA 2: WAITING FOR MILITARY DETECTIVE", nil
        end

        if not TalkedToDetectiveAfterBoss and TalkToNPC(Detective) then
            pcall(function()
                CommF:InvokeServer("DressrosaQuestProgress", "Detective")
            end)
            TalkedToDetectiveAfterBoss = true
            return true, "SEA 2: REPORTING ICE ADMIRAL DEFEAT", nil
        end

        TalkedToDetectiveAfterBoss = true
        return true, "SEA 2: FINDING EXPERIENCED CAPTAIN", nil
    end

    local function StepToCaptain()
        local Captain = FindNPC("Experienced Captain")
        local Target = GetNPCApproach(Captain, MIDDLE_TOWN_CAPTAIN)
        if not MoveNear(Target, 15) then
            return true, "SEA 2: FLYING TO EXPERIENCED CAPTAIN", nil
        end

        if not Captain then
            return true, "SEA 2: WAITING FOR EXPERIENCED CAPTAIN", nil
        end

        if not TalkedToCaptain then
            if TalkToNPC(Captain) then
                TalkedToCaptain = true
                return true, "SEA 2: SPEAKING WITH EXPERIENCED CAPTAIN", nil
            end
            return true, "SEA 2: WAITING TO SPEAK WITH EXPERIENCED CAPTAIN", nil
        end

        if os.clock() >= NextTravelAt then
            NextTravelAt = os.clock() + TRAVEL_RETRY_INTERVAL
            State.ResumeAutoFarmAfterSea2 = true
            QueueLoaderAfterTeleport()

            local Success, Result = pcall(function()
                return CommF:InvokeServer("TravelDressrosa")
            end)
            if not Success then
                State.ResumeAutoFarmAfterSea2 = true
                return true, "SEA 2: RETRYING CAPTAIN TRAVEL", nil
            end
            return true, "SEA 2: TRAVELING TO SECOND SEA", nil
        end

        return true, "SEA 2: WAITING FOR SEA TRANSFER", nil
    end

    local function Step(Level)
        if (tonumber(Level) or 0) < 700 or GetCurrentSea() ~= 1 then
            return false, nil, nil
        end

        local Progress = QueryProgress()
        if not Progress then
            return true, "SEA 2: WAITING FOR QUEST STATUS (CHECK REMOTE INSPECTOR SEND)", nil
        end

        if Progress.KilledIceBoss then
            if not TalkedToDetectiveAfterBoss then
                return StepBackToDetective()
            end
            return StepToCaptain()
        end

        if Progress.UsedKey or IsIceDoorOpen() then
            State.ResumeAutoFarmAfterSea2 = nil
            return StepForIceAdmiral()
        end

        return StepForKey(Progress)
    end

    return {
        Step = Step,
    }
end

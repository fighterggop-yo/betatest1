-- Blox Fruits | Runtime Quest Data
-- Resolve quest tiers and quest givers from the live game modules.

return function(Context)
    local ReplicatedStorage = Context.ReplicatedStorage
    local Workspace = Context.Workspace or workspace

    local Quests = nil
    local GuideModule = nil
    local DialoguesList = nil
    local Entries = {}
    local QuestGivers = {}

    local ExcludedQuests = {
        BartiloQuest = true,
        CitizenQuest = true,
    }

    local function SafeRequire(Module)
        if not Module or not Module:IsA("ModuleScript") then
            return nil
        end

        local Success, Result = pcall(require, Module)
        return Success and type(Result) == "table" and Result or nil
    end

    local function SafeIndex(Table, Key)
        if type(Table) ~= "table" then
            return nil
        end

        local Success, Result = pcall(function()
            return Table[Key]
        end)
        return Success and Result or nil
    end

    local function RefreshSources()
        if not Quests then
            Quests = SafeRequire(ReplicatedStorage:FindFirstChild("Quests"))
        end
        if not GuideModule then
            GuideModule = SafeRequire(ReplicatedStorage:FindFirstChild("GuideModule"))
        end
        if not DialoguesList then
            DialoguesList = SafeRequire(ReplicatedStorage:FindFirstChild("DialoguesList"))
        end
    end

    local function GetGuideNPCList()
        RefreshSources()
        local Data = GuideModule and GuideModule.Data
        local List = Data and Data.NPCList
        return type(List) == "table" and List or nil
    end

    local function GetInstancePart(Value)
        if typeof(Value) ~= "Instance" then
            return nil
        end

        if Value:IsA("BasePart") then
            return Value
        end

        if Value:IsA("Attachment") then
            return Value.Parent and Value.Parent:IsA("BasePart") and Value.Parent or nil
        end

        if Value:IsA("Model") then
            local Part = Value.PrimaryPart
                or Value:FindFirstChild("HumanoidRootPart")
                or Value:FindFirstChildWhichIsA("BasePart", true)
            return Part and Part:IsA("BasePart") and Part or nil
        end

        return Value:FindFirstChildWhichIsA("BasePart", true)
    end

    local function GetPosition(Value)
        if typeof(Value) == "CFrame" then
            return Value.Position
        elseif typeof(Value) == "Vector3" then
            return Value
        elseif type(Value) == "table" then
            local X = tonumber(Value.X or Value.x or Value[1])
            local Y = tonumber(Value.Y or Value.y or Value[2])
            local Z = tonumber(Value.Z or Value.z or Value[3])
            if X and Y and Z then
                return Vector3.new(X, Y, Z)
            end
        end

        return nil
    end

    local function GetGiverCFrame(Giver)
        if type(Giver) ~= "table" then
            return nil
        end

        local InstanceValue = Giver.Instance
        if typeof(InstanceValue) == "Instance" then
            if InstanceValue:IsA("Attachment") then
                return InstanceValue.WorldCFrame
            end

            local Part = GetInstancePart(InstanceValue)
            if Part then
                return Part.CFrame
            end

            if InstanceValue:IsA("Model") then
                local Success, Pivot = pcall(function()
                    return InstanceValue:GetPivot()
                end)
                if Success then
                    return Pivot
                end
            end
        end

        local Position = GetPosition(Giver.Position)
        if Position then
            return CFrame.new(Position)
        end

        local NPCsFolder = Workspace:FindFirstChild("NPCs")
        local NPC = NPCsFolder and Giver.Name and NPCsFolder:FindFirstChild(Giver.Name)
        if NPC and NPC:IsA("Model") then
            local Success, Pivot = pcall(function()
                return NPC:GetPivot()
            end)
            return Success and Pivot or nil
        end

        return nil
    end

    local function ParseTask(Task)
        if type(Task) ~= "table" then
            return nil, nil
        end

        local MobName
        local Count
        local Found = 0

        for Name, Amount in pairs(Task) do
            if type(Name) == "string" then
                Found = Found + 1
                MobName = Name
                if type(Amount) == "table" then
                    Count = tonumber(Amount.Amount or Amount.Count)
                else
                    Count = tonumber(Amount)
                end
            end
        end

        if Found ~= 1 or type(MobName) ~= "string" then
            return nil, nil
        end

        return MobName, math.max(1, math.floor(Count or 1))
    end

    local function SafeDialogue(Key)
        local Dialogue = SafeIndex(DialoguesList, Key)
        if type(Dialogue) == "table" then
            return Dialogue
        end

        local ShortName = tostring(Key):gsub("Quest%d*$", ""):gsub("Quest", "")
        Dialogue = SafeIndex(DialoguesList, ShortName)
        return type(Dialogue) == "table" and Dialogue or nil
    end

    local function AddQuestGiver(QuestName, Giver)
        if type(QuestName) ~= "string"
            or type(Giver) ~= "table"
            or type(Quests) ~= "table"
            or not Quests[QuestName] then
            return
        end

        QuestGivers[QuestName] = QuestGivers[QuestName] or {}
        local List = QuestGivers[QuestName]

        for _, Existing in ipairs(List) do
            -- Instance identity is the reliable key when GuideModule supplies one.
            -- Different quest givers can share the same NPCName (for example, both are "Mole").
            local SameInstance = Existing.Instance ~= nil
                and Giver.Instance ~= nil
                and Existing.Instance == Giver.Instance

            -- Name-based de-duplication is only safe for fallback records that have no Instance.
            local SameFallbackName = Existing.Instance == nil
                and Giver.Instance == nil
                and Existing.Name ~= nil
                and Existing.Name == Giver.Name

            if SameInstance or SameFallbackName then
                return
            end
        end

        List[#List + 1] = Giver
    end

    local function BuildNPCMappings()
        table.clear(QuestGivers)

        local NPCList = GetGuideNPCList()
        if NPCList and Quests then
            for InstanceKey, NPCData in pairs(NPCList) do
                if type(NPCData) == "table" then
                    local InternalName = NPCData.InternalQuestName
                    if type(InternalName) == "string" and Quests[InternalName] then
                        AddQuestGiver(InternalName, {
                            Instance = InstanceKey,
                            Name = type(NPCData.NPCName) == "string" and NPCData.NPCName or nil,
                            Position = NPCData.Position,
                        })
                    end
                end
            end
        end

        -- Compatibility fallback for game versions where GuideModule has not populated NPCList.
        if DialoguesList and Quests then
            for QuestName in pairs(Quests) do
                if not QuestGivers[QuestName] then
                    local Dialogue = SafeDialogue(QuestName)
                    local NPCName = Dialogue and (Dialogue.Title or Dialogue._title)
                    if type(NPCName) == "string" and NPCName ~= "" and NPCName ~= "Quest" then
                        AddQuestGiver(QuestName, { Name = NPCName })
                    end
                end
            end

            for _, Dialogue in pairs(DialoguesList) do
                if type(Dialogue) == "table" then
                    local NPCName = Dialogue.Title or Dialogue._title
                    local InternalName = Dialogue.InternalQuestName
                    if type(NPCName) == "string"
                        and type(InternalName) == "string"
                        and Quests[InternalName]
                        and not QuestGivers[InternalName] then
                        AddQuestGiver(InternalName, { Name = NPCName })
                    end
                end
            end
        end
    end

    local function IsBossTier(Tier, Count)
        if Tier.IsBoss == true or Tier.Boss == true then
            return true
        end

        -- In the inspected public quest data, single-objective count-one level tiers
        -- correspond to boss quests. Keep this as a conservative fallback.
        return Count == 1
    end

    local function BuildEntries()
        table.clear(Entries)
        RefreshSources()

        if not Quests then
            return
        end

        BuildNPCMappings()

        for QuestName, Tiers in pairs(Quests) do
            if not ExcludedQuests[QuestName]
                and type(Tiers) == "table"
                and QuestGivers[QuestName] then

                for Slot, Tier in ipairs(Tiers) do
                    if type(Tier) == "table" then
                        local Min = tonumber(Tier.LevelReq)
                        local MobName, Count = ParseTask(Tier.Task)

                        if Min and MobName then
                            Entries[#Entries + 1] = {
                                Min = math.floor(Min),
                                Quest = QuestName,
                                Slot = Slot,
                                Mob = MobName,
                                Count = Count,
                                IsBoss = IsBossTier(Tier, Count),
                                Title = tostring(Tier.Name or MobName),
                            }
                        end
                    end
                end
            end
        end

        table.sort(Entries, function(A, B)
            if A.Min == B.Min then
                if A.Quest == B.Quest then
                    return A.Slot < B.Slot
                end
                return A.Quest < B.Quest
            end
            return A.Min < B.Min
        end)
    end

    local function SelectGiver(QuestName, Origin)
        local Givers = QuestGivers[QuestName]
        if not Givers then
            return nil, math.huge
        end

        local BestGiver
        local BestDistance = math.huge

        for _, Giver in ipairs(Givers) do
            local Destination = GetGiverCFrame(Giver)
            if Destination then
                local Distance = Origin
                    and (Destination.Position - Origin).Magnitude
                    or 0

                if not BestGiver or Distance < BestDistance then
                    BestGiver = Giver
                    BestDistance = Distance
                end
            end
        end

        return BestGiver, BestDistance
    end

    local function GetQuestDestination(Target)
        if type(Target) ~= "table" then
            return nil
        end

        local Giver = Target.QuestGiver
        local Destination = GetGiverCFrame(Giver)
        if not Destination then
            return nil
        end

        local Part = Giver and GetInstancePart(Giver.Instance)
        if Part then
            return CFrame.new(
                Destination.Position + Destination.LookVector * 4 + Vector3.new(0, 2, 0)
            )
        end

        return CFrame.new(Destination.Position + Vector3.new(0, 2, 0))
    end

    BuildEntries()

    local function GetBestQuest(Level, Origin)
        Level = tonumber(Level) or 1

        local BestEntry
        local BestMin = -math.huge
        local BestDistance = math.huge

        -- Prefer the highest eligible quest level. When different quests share
        -- that level (for example, Pirate and Marine starter quests), choose the
        -- giver nearest to the player's actual spawn/current position.
        for Index = #Entries, 1, -1 do
            local Entry = Entries[Index]
            if Level >= Entry.Min and not Entry.IsBoss then
                local Giver, Distance = SelectGiver(Entry.Quest, Origin)
                if Giver then
                    local Result = table.clone(Entry)
                    Result.QuestGiver = Giver

                    if GetQuestDestination(Result)
                        and (
                            Entry.Min > BestMin
                            or (Entry.Min == BestMin and Distance < BestDistance)
                        ) then
                        BestEntry = Result
                        BestMin = Entry.Min
                        BestDistance = Distance
                    end
                end
            end
        end

        return BestEntry
    end

    local function FindEntry(QuestName, MobName)
        for _, Entry in ipairs(Entries) do
            if (not QuestName or Entry.Quest == QuestName)
                and (not MobName or Entry.Mob == MobName) then
                return Entry
            end
        end
        return nil
    end

    return {
        Refresh = BuildEntries,
        IsReady = function()
            return Quests ~= nil and #Entries > 0
        end,
        GetError = function()
            if not Quests then
                return "QUEST DATA UNAVAILABLE"
            end
            if #Entries == 0 then
                return "QUEST NPC DATA UNAVAILABLE"
            end
            return "NO REGULAR LEVEL QUEST AVAILABLE"
        end,
        ParseTask = ParseTask,
        GetEntries = function()
            return Entries
        end,
        FindEntry = FindEntry,
        GetBestQuest = GetBestQuest,
        GetQuestDestination = GetQuestDestination,
    }
end

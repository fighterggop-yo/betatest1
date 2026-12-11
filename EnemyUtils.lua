-- Shared living enemy lookup and event-driven NPC/spawn indexes.

return function(Context)
    local Enemies = Context.Enemies
    local Workspace = Context.Workspace or workspace
    local State = Context.State or {}

    local function KeepConnection(Connection)
        if type(Context.KeepUIConnection) == "function" then
            Context.KeepUIConnection(Connection)
        end
        return Connection
    end

    local function GetHumanoid(Model)
        return Model and Model:FindFirstChildOfClass("Humanoid") or nil
    end

    local function GetRoot(Model)
        if not Model then
            return nil
        end

        local Root = Model:FindFirstChild("HumanoidRootPart") or Model.PrimaryPart
        if Root and Root:IsA("BasePart") then
            return Root
        end

        return nil
    end

    -- Capture each NPC's first stable root position as its spawn/leash origin.
    -- Keep it for the model's lifetime; never replace it with a later roaming position.
    local SpawnOrigins = type(State.EnemySpawnOrigins) == "table"
        and State.EnemySpawnOrigins
        or setmetatable({}, { __mode = "k" })
    State.EnemySpawnOrigins = SpawnOrigins
    local ModelConnections = setmetatable({}, { __mode = "k" })

    local function CaptureSpawnOrigin(Model)
        if SpawnOrigins[Model] ~= nil then
            return SpawnOrigins[Model]
        end

        local Root = GetRoot(Model)
        if Root and Root.Parent then
            SpawnOrigins[Model] = Root.Position
        end

        return SpawnOrigins[Model]
    end

    local function GetSpawnOrigin(Model)
        if not Model then
            return nil
        end

        return SpawnOrigins[Model] or CaptureSpawnOrigin(Model)
    end

    local function IsAliveEnemy(Model, Name)
        if not Model or not Model:IsA("Model") or Model.Parent ~= Enemies then
            return false
        end

        if Name and Model.Name ~= Name then
            return false
        end

        local Humanoid = GetHumanoid(Model)
        return Humanoid ~= nil and Humanoid.Health > 0 and GetRoot(Model) ~= nil
    end

    -- NPC names are stable during a spawn's lifetime. Keep an index by name so
    -- farm-only queries do not enumerate every child in Workspace.Enemies.
    local IndexedModels = setmetatable({}, { __mode = "k" })
    local ModelsByName = {}

    local function AddToNameIndex(Model, Name)
        local Bucket = ModelsByName[Name]
        if not Bucket then
            Bucket = setmetatable({}, { __mode = "k" })
            ModelsByName[Name] = Bucket
        end
        Bucket[Model] = true
    end

    local function RemoveFromNameIndex(Model, Name)
        local Bucket = Name and ModelsByName[Name]
        if not Bucket then
            return
        end

        Bucket[Model] = nil
        if next(Bucket) == nil then
            ModelsByName[Name] = nil
        end
    end

    local function TrackModel(Model)
        if not Model or not Model:IsA("Model") or IndexedModels[Model] then
            return
        end

        IndexedModels[Model] = Model.Name
        AddToNameIndex(Model, Model.Name)
        CaptureSpawnOrigin(Model)

        -- Some streamed models are parented before HumanoidRootPart arrives.
        -- Capture on that first child event rather than sampling a later roaming position.
        if not SpawnOrigins[Model] and not ModelConnections[Model] then
            ModelConnections[Model] = KeepConnection(Model.ChildAdded:Connect(function(Child)
                if Child.Name == "HumanoidRootPart" or Child == Model.PrimaryPart then
                    CaptureSpawnOrigin(Model)
                    local Connection = ModelConnections[Model]
                    if Connection then
                        Connection:Disconnect()
                        ModelConnections[Model] = nil
                    end
                end
            end))
        end
    end

    local function UntrackModel(Model)
        local Name = IndexedModels[Model]
        if Name ~= nil then
            RemoveFromNameIndex(Model, Name)
            IndexedModels[Model] = nil
        end

        local Connection = ModelConnections[Model]
        if Connection then
            Connection:Disconnect()
            ModelConnections[Model] = nil
        end
    end

    for _, Model in ipairs(Enemies:GetChildren()) do
        TrackModel(Model)
    end

    KeepConnection(Enemies.ChildAdded:Connect(TrackModel))
    KeepConnection(Enemies.ChildRemoved:Connect(UntrackModel))

    local function GetCandidateSet(NameFilter)
        if type(NameFilter) == "string" then
            return ModelsByName[NameFilter]
        end
        return IndexedModels
    end

    local function GetAlive(Name)
        local Result = {}
        local Candidates = GetCandidateSet(Name)
        if not Candidates then
            return Result
        end

        for Model in pairs(Candidates) do
            if IsAliveEnemy(Model, Name) then
                Result[#Result + 1] = Model
            end
        end

        return Result
    end

    local function FindNearest(Name, Origin)
        if typeof(Origin) ~= "Vector3" then
            return nil
        end

        local Candidates = GetCandidateSet(Name)
        if not Candidates then
            return nil
        end

        local BestModel
        local BestHumanoid
        local BestRoot
        local BestDistance = math.huge

        for Model in pairs(Candidates) do
            if IsAliveEnemy(Model, Name) then
                local Root = GetRoot(Model)
                local Distance = (Root.Position - Origin).Magnitude

                if Distance < BestDistance then
                    BestModel = Model
                    BestHumanoid = GetHumanoid(Model)
                    BestRoot = Root
                    BestDistance = Distance
                end
            end
        end

        return BestModel, BestHumanoid, BestRoot, BestDistance
    end

    local function GetTargets(Origin, Range, Limit, NameFilter)
        local Targets = {}
        local RangeSquared = Range * Range
        local Candidates = GetCandidateSet(NameFilter)
        if not Candidates then
            return Targets
        end

        for Model in pairs(Candidates) do
            if IsAliveEnemy(Model, NameFilter) then
                local Humanoid = GetHumanoid(Model)
                local RootPart = GetRoot(Model)
                local HitPart = Model:FindFirstChild("Head") or RootPart
                local Offset = RootPart.Position - Origin
                local DistanceSquared = Offset:Dot(Offset)

                if HitPart
                    and HitPart:IsA("BasePart")
                    and DistanceSquared <= RangeSquared then
                    Targets[#Targets + 1] = {
                        Model = Model,
                        Humanoid = Humanoid,
                        RootPart = RootPart,
                        HitPart = HitPart,
                        DistanceSquared = DistanceSquared,
                    }
                end
            end
        end

        table.sort(Targets, function(A, B)
            return A.DistanceSquared < B.DistanceSquared
        end)

        if Limit then
            Limit = math.max(1, math.floor(Limit))
            for Index = #Targets, Limit + 1, -1 do
                Targets[Index] = nil
            end
        end

        return Targets
    end

    local function GetTargetParts(Origin, Range, NameFilter)
        local Targets = {}
        local RangeSquared = Range * Range
        local Candidates = GetCandidateSet(NameFilter)
        if not Candidates then
            return Targets
        end

        for Model in pairs(Candidates) do
            if IsAliveEnemy(Model, NameFilter) then
                local Root = GetRoot(Model)
                local Offset = Root.Position - Origin

                if Offset:Dot(Offset) <= RangeSquared then
                    Targets[#Targets + 1] = Root
                end
            end
        end

        return Targets
    end

    local function NormalizeSpawnName(Name)
        return string.lower(
            tostring(Name):gsub("%s*%b[]", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
        )
    end

    local function GetInstanceCFrame(InstanceValue)
        if not InstanceValue then
            return nil
        end

        if InstanceValue:IsA("BasePart") then
            return InstanceValue.CFrame
        elseif InstanceValue:IsA("Attachment") then
            return InstanceValue.WorldCFrame
        elseif InstanceValue:IsA("Model") then
            local Success, Result = pcall(function()
                return InstanceValue:GetPivot()
            end)
            if Success then
                return Result
            end
        end

        local Part = InstanceValue:FindFirstChildWhichIsA("BasePart", true)
        if Part then
            return Part.CFrame
        end

        local Attachment = InstanceValue:FindFirstChildWhichIsA("Attachment", true)
        return Attachment and Attachment.WorldCFrame or nil
    end

    -- Build the spawn index once, then maintain it as streamed/changed
    -- descendants arrive or leave. Position is still read live on lookup.
    local SpawnFolder = nil
    local SpawnIndex = {}
    local SpawnKeys = setmetatable({}, { __mode = "k" })
    local SpawnConnections = {}

    local function RemoveSpawnInstance(InstanceValue)
        local Key = SpawnKeys[InstanceValue]
        if not Key then
            return
        end

        local Bucket = SpawnIndex[Key]
        if Bucket then
            Bucket[InstanceValue] = nil
            if next(Bucket) == nil then
                SpawnIndex[Key] = nil
            end
        end

        SpawnKeys[InstanceValue] = nil
    end

    local function TrackSpawnInstance(InstanceValue)
        if not InstanceValue then
            return
        end

        local Key = NormalizeSpawnName(InstanceValue.Name)
        if Key == "" or SpawnKeys[InstanceValue] == Key then
            return
        end

        RemoveSpawnInstance(InstanceValue)

        local Bucket = SpawnIndex[Key]
        if not Bucket then
            Bucket = setmetatable({}, { __mode = "k" })
            SpawnIndex[Key] = Bucket
        end

        Bucket[InstanceValue] = true
        SpawnKeys[InstanceValue] = Key
    end

    local function BindSpawnFolder(Folder)
        if SpawnFolder == Folder then
            return
        end

        for _, Connection in ipairs(SpawnConnections) do
            pcall(function()
                Connection:Disconnect()
            end)
        end
        table.clear(SpawnConnections)
        table.clear(SpawnIndex)
        table.clear(SpawnKeys)
        SpawnFolder = Folder

        if not Folder then
            return
        end

        for _, InstanceValue in ipairs(Folder:GetDescendants()) do
            TrackSpawnInstance(InstanceValue)
        end

        SpawnConnections[#SpawnConnections + 1] =
            KeepConnection(Folder.DescendantAdded:Connect(TrackSpawnInstance))
        SpawnConnections[#SpawnConnections + 1] =
            KeepConnection(Folder.DescendantRemoving:Connect(RemoveSpawnInstance))
    end

    local function RefreshSpawnFolder()
        local WorldOrigin = Workspace:FindFirstChild("_WorldOrigin")
        local Folder = WorldOrigin and WorldOrigin:FindFirstChild("EnemySpawns")
        BindSpawnFolder(Folder)
    end

    local function GetSpawnCFrames(Name)
        RefreshSpawnFolder()

        local WantedName = NormalizeSpawnName(Name)
        local Bucket = SpawnIndex[WantedName]
        if not Bucket then
            return {}
        end

        local Results = {}
        local SeenPositions = {}

        for InstanceValue in pairs(Bucket) do
            if InstanceValue.Parent then
                local SpawnCFrame = GetInstanceCFrame(InstanceValue)
                if SpawnCFrame then
                    local Position = SpawnCFrame.Position
                    local Key = string.format(
                        "%.1f:%.1f:%.1f",
                        Position.X,
                        Position.Y,
                        Position.Z
                    )

                    if not SeenPositions[Key] then
                        SeenPositions[Key] = true
                        Results[#Results + 1] = SpawnCFrame
                    end
                end
            end
        end

        return Results
    end

    local function GetSpawnCFrame(Name, Origin)
        local Spawns = GetSpawnCFrames(Name)
        local Best
        local BestDistance = math.huge

        for _, SpawnCFrame in ipairs(Spawns) do
            local Distance = typeof(Origin) == "Vector3"
                and (SpawnCFrame.Position - Origin).Magnitude
                or 0

            if not Best or Distance < BestDistance then
                Best = SpawnCFrame
                BestDistance = Distance
            end
        end

        return Best
    end

    return {
        GetHumanoid = GetHumanoid,
        GetRoot = GetRoot,
        GetSpawnOrigin = GetSpawnOrigin,
        IsAliveEnemy = IsAliveEnemy,
        GetAlive = GetAlive,
        FindNearest = FindNearest,
        GetTargets = GetTargets,
        GetTargetParts = GetTargetParts,
        GetSpawnCFrames = GetSpawnCFrames,
        GetSpawnCFrame = GetSpawnCFrame,
    }
end

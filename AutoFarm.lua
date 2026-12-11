-- Blox Fruits | Auto Farm Level
-- Quest-driven farm controller. Boss tiers are intentionally skipped.

return function(Context)
    local Config = Context.Config
    local State = Context.State
    local Generation = Context.Generation
    local LocalPlayer = Context.LocalPlayer
    local ReplicatedStorage = Context.ReplicatedStorage
    local CommF = Context.CommF

    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local Colors = UI.Colors
    local Page = UI.AutoFarmPage

    local Movement = Context.Movement
    local WeaponUtils = Context.WeaponUtils
    local EnemyUtils = Context.EnemyUtils
    local Bring = Context.Bring
    local QuestData = Context.QuestData
    local SeaUnlock = Context.SeaUnlock
    local SaveSettings = Context.SaveSettings
    local FARM_MOVE_SPEED = 160
    local FARM_ANCHOR_CLUSTER_RADIUS = 200

    -- Reused by the anchor picker so repeated farm steps allocate nothing.
    local ScratchRecords = {}

    local function GetWorldPosition(Value)
        local ValueType = typeof(Value)

        if ValueType == "Vector3" then
            return Value
        elseif ValueType == "CFrame" then
            return Value.Position
        elseif ValueType == "Instance" then
            if Value:IsA("BasePart") then
                return Value.Position
            elseif Value:IsA("Attachment") then
                return Value.WorldPosition
            elseif Value:IsA("Model") then
                local Success, Pivot = pcall(function()
                    return Value:GetPivot()
                end)
                return Success and Pivot.Position or nil
            end
        end

        return nil
    end

    local ResumeAfterSea2 = State.ResumeAutoFarmAfterSea2 == true
        and Movement.GetSeaId
        and Movement.GetSeaId() == 2
    Config.AutoFarmEnabled = ResumeAfterSea2 == true
    if ResumeAfterSea2 then
        State.ResumeAutoFarmAfterSea2 = nil
    end
    State.AutoFarmAttackEnabled = false
    State.AutoFarmTargetName = nil
    State.AutoFarmLockEnabled = false

    local FarmCard = Create("Frame", {
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 58),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(FarmCard, 6)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 7),
        Size = UDim2.new(1, -100, 0, 22),
        BackgroundTransparency = 1,
        Text = "Auto Farm Level",
        TextColor3 = Colors.Text,
        TextSize = 13,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, FarmCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 30),
        Size = UDim2.new(1, -100, 0, 17),
        BackgroundTransparency = 1,
        Text = "Highest available regular quest",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, FarmCard)

    local FarmToggleButton = Create("TextButton", {
        Position = UDim2.new(1, -72, 0.5, -14),
        Size = UDim2.fromOffset(60, 28),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "OFF",
        TextColor3 = Colors.Muted,
        TextSize = 11,
        Font = Enum.Font.GothamSemibold,
        AutoButtonColor = true,
    }, FarmCard)
    AddCorner(FarmToggleButton, 5)

    local BringCard = Create("Frame", {
        Position = UDim2.fromOffset(12, 82),
        Size = UDim2.new(1, -24, 0, 58),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(BringCard, 6)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 7),
        Size = UDim2.new(1, -100, 0, 22),
        BackgroundTransparency = 1,
        Text = "Bring matching mobs",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, BringCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 30),
        Size = UDim2.new(1, -100, 0, 17),
        BackgroundTransparency = 1,
        Text = "Group matching mobs near the target",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, BringCard)

    local BringToggleButton = Create("TextButton", {
        Position = UDim2.new(1, -72, 0.5, -14),
        Size = UDim2.fromOffset(60, 28),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "OFF",
        TextColor3 = Colors.Muted,
        TextSize = 11,
        Font = Enum.Font.GothamSemibold,
        AutoButtonColor = true,
    }, BringCard)
    AddCorner(BringToggleButton, 5)

    local StatusCard = Create("Frame", {
        Position = UDim2.fromOffset(12, 152),
        Size = UDim2.new(1, -24, 0, 118),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(StatusCard, 6)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 8),
        Size = UDim2.new(1, -24, 0, 18),
        BackgroundTransparency = 1,
        Text = "FARM STATUS",
        TextColor3 = Colors.Muted,
        TextSize = 10,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, StatusCard)

    local StatusLabel = Create("TextLabel", {
        Position = UDim2.fromOffset(12, 30),
        Size = UDim2.new(1, -24, 0, 21),
        BackgroundTransparency = 1,
        Text = "OFF",
        TextColor3 = Colors.Text,
        TextSize = 11,
        Font = Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, StatusCard)

    local QuestLabel = Create("TextLabel", {
        Position = UDim2.fromOffset(12, 55),
        Size = UDim2.new(1, -24, 0, 52),
        BackgroundTransparency = 1,
        Text = "Quest: -",
        TextColor3 = Colors.Muted,
        TextSize = 10,
        Font = Enum.Font.Gotham,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
    }, StatusCard)

    local function SetStatus(Text, IsError)
        StatusLabel.Text = tostring(Text)
        StatusLabel.TextColor3 = IsError
            and Color3.fromRGB(225, 135, 135)
            or Colors.Text
    end

    local function SetQuestLabel(Target)
        if not Target then
            QuestLabel.Text = "Quest: -"
            return
        end

        QuestLabel.Text = string.format(
            "Lv. %d+  •  %s\n%s  /  %d",
            Target.Min or 0,
            Target.Title or "-",
            Target.Mob or "-",
            Target.Count or 0
        )
    end

    local function RefreshFarmToggle()
        FarmToggleButton.Text = Config.AutoFarmEnabled and "ON" or "OFF"
        FarmToggleButton.TextColor3 = Config.AutoFarmEnabled and Colors.Text or Colors.Muted
        FarmToggleButton.BackgroundColor3 = Config.AutoFarmEnabled
            and Color3.fromRGB(70, 73, 80)
            or Colors.PanelHover
    end

    local function RefreshBringToggle()
        BringToggleButton.Text = Config.AutoFarmBringEnabled and "ON" or "OFF"
        BringToggleButton.TextColor3 = Config.AutoFarmBringEnabled and Colors.Text or Colors.Muted
        BringToggleButton.BackgroundColor3 = Config.AutoFarmBringEnabled
            and Color3.fromRGB(70, 73, 80)
            or Colors.PanelHover
    end

    local ActiveAnchor = nil
    local ActiveHoverY = nil
    local ActiveFarmQuestKey = nil
    local PendingQuestKey = nil
    local PendingQuestAt = 0
    local NextQuestAttemptAt = 0
    local LastQuestRefreshAt = 0
    local ActiveQuestSnapshot = nil
    local SeaUnlockWasActive = false

    local function HoldCurrentHover()
        local Root = Movement.GetRoot()
        if not Root then
            return false
        end

        ActiveHoverY = ActiveHoverY or Root.Position.Y
        return Movement.HoldPosition(Vector3.new(
            Root.Position.X,
            ActiveHoverY,
            Root.Position.Z
        ))
    end

    local function SetFarmTargetName(MobName)
        if type(State.SetAutoFarmTargetName) == "function" then
            State.SetAutoFarmTargetName(MobName)
        else
            State.AutoFarmTargetName = type(MobName) == "string" and MobName ~= "" and MobName or nil
        end
    end

    local function SetFarmAttack(Enabled, MobName)
        if type(State.SetAutoFarmAttack) == "function" then
            State.SetAutoFarmAttack(Enabled == true, MobName)
        else
            State.AutoFarmAttackEnabled = Enabled == true
            if type(MobName) == "string" and MobName ~= "" then
                State.AutoFarmTargetName = MobName
            end
            State.AutoFarmLockEnabled = false
        end
    end

    local function StopFarmMotion()
        Movement.Stop()
        ActiveAnchor = nil
        ActiveHoverY = nil
        SetFarmAttack(false)
        SetFarmTargetName(nil)
    end

    FarmToggleButton.MouseButton1Click:Connect(function()
        Config.AutoFarmEnabled = not Config.AutoFarmEnabled
        RefreshFarmToggle()

        if not Config.AutoFarmEnabled then
            StopFarmMotion()
            PendingQuestKey = nil
            SetStatus("OFF")
            SetQuestLabel(nil)
        else
            SetFarmAttack(false)
            SetStatus("STARTING")
        end
    end)

    BringToggleButton.MouseButton1Click:Connect(function()
        Config.AutoFarmBringEnabled = not Config.AutoFarmBringEnabled
        RefreshBringToggle()

        if type(SaveSettings) == "function" then
            SaveSettings()
        end
    end)

    RefreshFarmToggle()
    RefreshBringToggle()

    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local QuestUpdate = Remotes and Remotes:FindFirstChild("QuestUpdate")
    if QuestUpdate and QuestUpdate:IsA("RemoteEvent") then
        local Connection = QuestUpdate.OnClientEvent:Connect(function(Data, Metadata)
            ActiveQuestSnapshot = type(Data) == "table" and Data or nil

            if type(Metadata) == "table" and Metadata.Context == "Complete" then
                ActiveQuestSnapshot = nil
                PendingQuestKey = nil
                SetFarmAttack(false)
                SetFarmTargetName(nil)
                if Config.AutoFarmEnabled then
                    HoldCurrentHover()
                end
            end
        end)

        if type(Context.KeepUIConnection) == "function" then
            Context.KeepUIConnection(Connection)
        end
    end

    -- Roblox raises when you read a property an Instance does not have, so a
    -- child found by name is never trusted to be a ValueBase. Blox Fruits has
    -- retyped these folders before; guard instead of crashing.
    local function ReadNumberValue(Container, ChildName)
        local Child = Container and Container:FindFirstChild(ChildName)
        if Child and Child:IsA("ValueBase") then
            return tonumber(Child.Value)
        end
        return nil
    end

    local function GetLevel()
        local Data = LocalPlayer:FindFirstChild("Data")
        return ReadNumberValue(Data, "Level")
    end

    local function GetQuestFrame()
        local PlayerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        local MainGui = PlayerGui and PlayerGui:FindFirstChild("Main")
        local Quest = MainGui and MainGui:FindFirstChild("Quest")
        -- Reading .Visible from a Folder raises, so check the class first.
        if Quest and Quest:IsA("GuiObject") then
            return Quest
        end
        return nil
    end

    local function ReadActiveQuest()
        local QuestFrame = GetQuestFrame()
        if QuestFrame and not QuestFrame.Visible then
            return nil, false
        end

        local Snapshot = ActiveQuestSnapshot
        if type(Snapshot) == "table" and type(Snapshot.Info) == "table" then
            local MobName, Count = QuestData.ParseTask(Snapshot.Info.Task)
            if MobName then
                local Progress = nil
                if type(Snapshot.Progress) == "table" then
                    local Value = Snapshot.Progress[MobName]
                    Progress = Value == true and Count or tonumber(Value)
                end

                if Progress == nil and QuestFrame then
                    for _, Descendant in ipairs(QuestFrame:GetDescendants()) do
                        if Descendant:IsA("TextLabel")
                            and string.find(string.lower(Descendant.Text), string.lower(MobName), 1, true) then
                            local Current = Descendant.Text:match("%((%d+)%s*/%s*%d+%)")
                            if Current then
                                Progress = tonumber(Current)
                                break
                            end
                        end
                    end
                end

                local Entry = QuestData.FindEntry(Snapshot.InternalQuestName, MobName)
                return {
                    Quest = Snapshot.InternalQuestName,
                    Mob = MobName,
                    Count = Count,
                    Progress = Progress,
                    Required = Count,
                    IsBoss = Count == 1 or (Entry and Entry.IsBoss == true) or false,
                }, true
            end
        end

        if QuestFrame and QuestFrame.Visible then
            for _, Descendant in ipairs(QuestFrame:GetDescendants()) do
                if Descendant:IsA("TextLabel") and Descendant.Text ~= "" then
                    local Text = string.lower(Descendant.Text)
                    for _, Entry in ipairs(QuestData.GetEntries()) do
                        if string.find(Text, string.lower(Entry.Mob), 1, true) then
                            local Current, Required = Descendant.Text:match("%((%d+)%s*/%s*(%d+)%)")
                            return {
                                Quest = Entry.Quest,
                                Mob = Entry.Mob,
                                Count = Entry.Count,
                                Progress = tonumber(Current),
                                Required = tonumber(Required) or Entry.Count,
                                IsBoss = Entry.IsBoss == true,
                            }, true
                        end
                    end
                end
            end

            return { Unknown = true }, true
        end

        return nil, false
    end

    local function AcceptQuest(Target)
        SetFarmAttack(false)

        local Destination = QuestData.GetQuestDestination(Target)
        local DestinationPosition = GetWorldPosition(Destination)
        if not DestinationPosition then
            SetStatus("WAITING FOR QUEST GIVER DATA")
            return false
        end

        local Root = Movement.GetRoot()
        if not Root then
            SetStatus("WAITING FOR CHARACTER")
            return false
        end

        if (Root.Position - DestinationPosition).Magnitude > 12 then
            SetStatus("MOVING TO QUEST GIVER")
            local Moved = Movement.MoveTo(DestinationPosition, FARM_MOVE_SPEED)
            if not Moved and Config.AutoFarmEnabled then
                SetStatus("QUEST GIVER MOVEMENT FAILED", true)
                return false
            end
        end

        if not Config.AutoFarmEnabled or State.Generation ~= Generation then
            return false
        end

        Root = Movement.GetRoot()
        if not Root or (Root.Position - DestinationPosition).Magnitude > 24 then
            SetStatus("QUEST GIVER OUT OF REACH", true)
            return false
        end

        if os.clock() < NextQuestAttemptAt then
            return false
        end
        NextQuestAttemptAt = os.clock() + 1.5

        local Success, Result = pcall(function()
            return CommF:InvokeServer("StartQuest", Target.Quest, Target.Slot)
        end)

        if not Success then
            SetStatus("QUEST REQUEST FAILED", true)
            warn(Context.Brand.Tag .. " StartQuest failed: " .. tostring(Result))
            return false
        end

        if Result == 0 or Result == true or Result == nil then
            PendingQuestKey = Target.Quest .. ":" .. tostring(Target.Slot)
            PendingQuestAt = os.clock()
            SetStatus(Result == nil and "WAITING FOR QUEST UPDATE" or "QUEST ACCEPTED")
            return true
        end

        SetStatus("QUEST REJECTED", true)
        NextQuestAttemptAt = os.clock() + 3
        return false
    end

    local function AbandonCurrentQuest()
        StopFarmMotion()
        PendingQuestKey = nil

        pcall(function()
            CommF:InvokeServer("AbandonQuest")
        end)

        task.wait(0.3)
    end

    local function FindBestAnchor(MobName, Origin)
        -- Bring retry cooldowns are private to Bring; they never remove an NPC
        -- from the hover/anchor candidate pool.
        local Candidates = EnemyUtils.GetAlive(MobName)
        if #Candidates == 0 then
            return nil
        end

        local Radius = FARM_ANCHOR_CLUSTER_RADIUS
        local RadiusSquared = Radius * Radius

        -- Resolve each NPC root/position once instead of repeating instance
        -- lookups in O(n²). Records are reused in place so a 0.2s farm step
        -- does not allocate a fresh table per candidate.
        local Records = ScratchRecords
        local RecordCount = 0
        for _, Model in ipairs(Candidates) do
            local Root = EnemyUtils.GetRoot(Model)
            if Root then
                RecordCount = RecordCount + 1
                local Record = Records[RecordCount]
                if not Record then
                    Record = {}
                    Records[RecordCount] = Record
                end
                Record.Model = Model
                Record.Position = Root.Position
            end
        end

        local BestModel
        local BestScore = -math.huge

        for CandidateIndex = 1, RecordCount do
            local Candidate = Records[CandidateIndex]
            local NearbyCount = 0

            for OtherIndex = 1, RecordCount do
                local Other = Records[OtherIndex]
                local Offset = Other.Position - Candidate.Position
                if Offset:Dot(Offset) <= RadiusSquared then
                    NearbyCount = NearbyCount + 1
                    if NearbyCount >= 10 then
                        break
                    end
                end
            end

            local Distance = Origin and (Candidate.Position - Origin).Magnitude or 0
            local Score = (NearbyCount * NearbyCount) / (Distance + 100)

            if not BestModel or Score > BestScore then
                BestModel = Candidate.Model
                BestScore = Score
            end
        end

        return BestModel
    end

    local function GetNearestSpawn(MobName, Origin)
        local SpawnCFrames = EnemyUtils.GetSpawnCFrames(MobName)
        local Best
        local BestDistance = math.huge

        for _, SpawnValue in ipairs(SpawnCFrames) do
            local SpawnPosition = GetWorldPosition(SpawnValue)
            if SpawnPosition then
                local Distance = Origin
                    and (SpawnPosition - Origin).Magnitude
                    or 0

                if not Best or Distance < BestDistance then
                    Best = SpawnPosition
                    BestDistance = Distance
                end
            end
        end

        return Best
    end

    local function EquipSelectedWeapon()
        return WeaponUtils
            and WeaponUtils.Equip(Config.FarmWeapon or "Melee") ~= nil
    end

    local function RunFarmStep()
        local Level = GetLevel()
        if not Level then
            StopFarmMotion()
            SetStatus("WAITING FOR LEVEL DATA")
            SetQuestLabel(nil)
            return
        end

        -- At Level 700 in Sea 1, hand control to the dedicated unlock state machine.
        -- It pauses normal quest farming, but reuses FastAttack for the Ice Admiral.
        local CurrentSea = Movement.GetSeaId and Movement.GetSeaId()
        if Level >= 700 and CurrentSea == 1 and SeaUnlock then
            if not SeaUnlockWasActive then
                Movement.Stop()
                ActiveAnchor = nil
                ActiveHoverY = nil
                SeaUnlockWasActive = true
            end

            local Handled, SeaStatus, SeaAttackTarget = SeaUnlock.Step(Level)
            if Handled then
                SetFarmTargetName(SeaAttackTarget)
                SetFarmAttack(SeaAttackTarget ~= nil, SeaAttackTarget)
                SetStatus(SeaStatus or "UNLOCKING SECOND SEA")
                SetQuestLabel(nil)
                return
            end
        elseif SeaUnlockWasActive then
            Movement.Stop()
            ActiveAnchor = nil
            ActiveHoverY = nil
            SeaUnlockWasActive = false
            SetFarmAttack(false)
            SetFarmTargetName(nil)
        end

        if os.clock() - LastQuestRefreshAt >= 5 then
            LastQuestRefreshAt = os.clock()
            QuestData.Refresh()
        end

        local PlayerRoot = Movement.GetRoot()
        local Target = QuestData.GetBestQuest(
            Level,
            PlayerRoot and PlayerRoot.Position
        )

        if not Target then
            StopFarmMotion()
            SetStatus(QuestData.GetError() or "NO REGULAR QUEST", true)
            SetQuestLabel(nil)
            return
        end

        SetFarmTargetName(Target.Mob)
        SetQuestLabel(Target)

        local TargetQuestKey = Target.Quest .. ":" .. tostring(Target.Slot)
        if ActiveFarmQuestKey ~= TargetQuestKey then
            ActiveFarmQuestKey = TargetQuestKey
            ActiveAnchor = nil
            ActiveHoverY = nil
        end

        local ActiveQuest, HasActiveQuest = ReadActiveQuest()
        if HasActiveQuest then
            PendingQuestKey = nil

            local MatchesTarget = not ActiveQuest.Unknown
                and not ActiveQuest.IsBoss
                and ActiveQuest.Mob == Target.Mob
                and (not ActiveQuest.Quest or ActiveQuest.Quest == Target.Quest)

            if not MatchesTarget then
                SetStatus("SWITCHING TO REGULAR LEVEL QUEST")
                AbandonCurrentQuest()
                return
            end
        else
            local TargetKey = Target.Quest .. ":" .. tostring(Target.Slot)
            if PendingQuestKey == TargetKey and os.clock() - PendingQuestAt < 4 then
                SetFarmAttack(false)
                SetStatus("WAITING FOR QUEST UPDATE")
                return
            end

            PendingQuestKey = nil
            AcceptQuest(Target)
            return
        end

        if ActiveQuest.Progress and ActiveQuest.Required
            and ActiveQuest.Progress >= ActiveQuest.Required then
            SetFarmAttack(false)
            SetFarmTargetName(nil)

            HoldCurrentHover()

            ActiveAnchor = nil
            SetStatus("QUEST COMPLETED")
            return
        end

        local Root = Movement.GetRoot()
        if not Root then
            StopFarmMotion()
            SetStatus("WAITING FOR CHARACTER")
            return
        end

        local AnchorHumanoid = ActiveAnchor and EnemyUtils.GetHumanoid(ActiveAnchor)
        local AnchorRoot = ActiveAnchor and EnemyUtils.GetRoot(ActiveAnchor)

        if not ActiveAnchor
            or not ActiveAnchor.Parent
            or not AnchorHumanoid
            or AnchorHumanoid.Health <= 0
            or not AnchorRoot
            or ActiveAnchor.Name ~= Target.Mob then
            local PreviousAnchor = ActiveAnchor
            ActiveAnchor = FindBestAnchor(Target.Mob, Root.Position)

            if ActiveAnchor and ActiveAnchor ~= PreviousAnchor then
                local NewAnchorRoot = EnemyUtils.GetRoot(ActiveAnchor)
                if NewAnchorRoot then
                    -- Rebase the hover target to the new anchor's actual height.
                    ActiveHoverY = NewAnchorRoot.Position.Y + 22
                end
            end
        end

        local Mob = ActiveAnchor
        local MobRoot = Mob and EnemyUtils.GetRoot(Mob)

        if not Mob or not MobRoot then
            SetFarmAttack(false)
            ActiveAnchor = nil

            local SpawnPosition = GetNearestSpawn(Target.Mob, Root.Position)
            if SpawnPosition then
                ActiveHoverY = ActiveHoverY or (SpawnPosition.Y + 22)

                local SpawnTarget = Vector3.new(
                    SpawnPosition.X,
                    ActiveHoverY,
                    SpawnPosition.Z
                )
                local HorizontalOffset = Vector3.new(
                    Root.Position.X - SpawnTarget.X,
                    0,
                    Root.Position.Z - SpawnTarget.Z
                )

                if HorizontalOffset.Magnitude > 14 then
                    SetStatus("MOVING TO MOB SPAWN")
                    Movement.MoveTo(SpawnTarget, FARM_MOVE_SPEED, true)
                else
                    SetStatus("WAITING FOR MOB SPAWN")
                    Movement.HoldPosition(SpawnTarget)
                end
            else
                ActiveHoverY = ActiveHoverY or (Root.Position.Y + 22)
                Movement.HoldAltitude(ActiveHoverY)
                SetStatus("WAITING FOR MOB SPAWN")
            end
            return
        end

        local MinimumHoverY = MobRoot.Position.Y + 22
        if ActiveHoverY == nil or MinimumHoverY > ActiveHoverY then
            ActiveHoverY = MinimumHoverY
        end

        local HoverPosition = Vector3.new(
            MobRoot.Position.X,
            ActiveHoverY,
            MobRoot.Position.Z
        )
        local HorizontalOffset = Vector3.new(
            Root.Position.X - HoverPosition.X,
            0,
            Root.Position.Z - HoverPosition.Z
        )

        if HorizontalOffset.Magnitude > 14 then
            SetFarmAttack(false)
            SetStatus("MOVING ABOVE " .. string.upper(Target.Mob))
            Movement.MoveTo(HoverPosition, FARM_MOVE_SPEED, true)
            return
        end

        Movement.HoldPosition(HoverPosition)

        if not EquipSelectedWeapon() then
            SetFarmAttack(false)
            SetStatus("WAITING FOR " .. string.upper(Config.FarmWeapon or "MELEE") .. " WEAPON")
            return
        end

        SetFarmAttack(true, Target.Mob)

        if Config.AutoFarmBringEnabled then
            Bring.Bring(
                Target.Mob,
                Mob,
                Config.FarmBringDistance or 200,
                9,
                Config.AttackRange or 60
            )
        end

        SetStatus("FARMING " .. string.upper(Target.Mob))
    end

    task.spawn(function()
        while State.Generation == Generation and UI.ScreenGui.Parent do
            if not Config.AutoFarmEnabled then
                SetFarmAttack(false)
                task.wait(0.2)
                continue
            end

            local Success, ErrorMessage = xpcall(RunFarmStep, function(Error)
                if debug and type(debug.traceback) == "function" then
                    return debug.traceback(tostring(Error), 2)
                end
                return tostring(Error)
            end)

            if not Success then
                -- A recoverable farm-step error must not destroy the active hover.
                -- Disable attacks, then pin the player at the current farm altitude.
                SetFarmAttack(false)
                pcall(HoldCurrentHover)
                SetStatus("FARM ERROR", true)
                warn(Context.Brand.Tag .. " Auto Farm error:\n" .. tostring(ErrorMessage))
                task.wait(0.75)
            else
                task.wait(0.2)
            end
        end

        StopFarmMotion()
    end)
end

return function(Context)
    local Config = Context.Config
    local State = Context.State
    local Generation = Context.Generation
    local LocalPlayer = Context.LocalPlayer
    local EnemyUtils = Context.EnemyUtils
    local RegisterAttack = Context.RegisterAttack
    local RegisterHit = Context.RegisterHit

    -- Calls a remote whether it is a RemoteEvent or a plain function, and never
    -- raises. Returns false only when the remote is missing or the call failed.
    local function FireRemote(Remote, ...)
        if Remote == nil then
            return false
        end

        if type(Remote) == "function" then
            local Ok = pcall(Remote, ...)
            return Ok
        end

        local Ok = pcall(function(...)
            return Remote:FireServer(...)
        end, ...)
        return Ok
    end
    local UserInputService = Context.UserInputService
    local SaveSettings = Context.SaveSettings

    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local Colors = UI.Colors
    local Page = UI.FastAttackPage

    local MAX_TARGETS_PER_HIT = 10

    -- Reused buffers for the hit submission (see SubmitHits).
    local HitPairs = {}
    local HitBuffer = {}
    local FREEZE_FORCE_NAME = "BF_FastAttackFreeze"

    State.FrozenNPCs = type(State.FrozenNPCs) == "table" and State.FrozenNPCs or {}
    State.AutoFarmAttackEnabled = false
    State.AutoFarmTargetName = nil
    State.AutoFarmLockEnabled = false

    State.SetAutoFarmTargetName = function(MobName)
        State.AutoFarmTargetName = type(MobName) == "string" and MobName ~= "" and MobName or nil
    end
    State.ManualFastAttackEnabled = false
    Config.FreezeTargets = Config.FreezeTargets == true
    Config.Enabled = false

    local function RestoreFrozenTarget(Model)
        local Saved = State.FrozenNPCs[Model]
        if not Saved then
            return
        end

        local Humanoid = Saved.Humanoid
        if Humanoid and Humanoid.Parent then
            pcall(function()
                Humanoid.WalkSpeed = Saved.WalkSpeed
                Humanoid.JumpPower = Saved.JumpPower
                Humanoid.JumpHeight = Saved.JumpHeight
                Humanoid.AutoRotate = Saved.AutoRotate
            end)
        end

        local RootPart = Saved.RootPart
        if RootPart and RootPart.Parent then
            local Force = RootPart:FindFirstChild(FREEZE_FORCE_NAME)
            if Force then
                pcall(function()
                    Force:Destroy()
                end)
            end
        end

        State.FrozenNPCs[Model] = nil
    end

    local function RestoreAllFrozen()
        for Model in pairs(State.FrozenNPCs) do
            RestoreFrozenTarget(Model)
        end
    end

    local function FreezeTarget(Target)
        local Model = Target.Model
        local Humanoid = Target.Humanoid
        local RootPart = Target.RootPart

        if not (Model and Humanoid and RootPart) then
            return
        end

        local Saved = State.FrozenNPCs[Model]
        if not Saved then
            Saved = {
                Humanoid = Humanoid,
                RootPart = RootPart,
                WalkSpeed = Humanoid.WalkSpeed,
                JumpPower = Humanoid.JumpPower,
                JumpHeight = Humanoid.JumpHeight,
                AutoRotate = Humanoid.AutoRotate,
            }
            State.FrozenNPCs[Model] = Saved
        end

        pcall(function()
            if Humanoid.WalkSpeed > 0 then
                Saved.WalkSpeed = Humanoid.WalkSpeed
            end
            if Humanoid.JumpPower > 0 then
                Saved.JumpPower = Humanoid.JumpPower
            end
            if Humanoid.JumpHeight > 0 then
                Saved.JumpHeight = Humanoid.JumpHeight
            end

            Humanoid.WalkSpeed = 0
            Humanoid.JumpPower = 0
            Humanoid.JumpHeight = 0
            Humanoid.AutoRotate = false

            -- LOCK is a soft Humanoid setting only. Do not zero assembly
            -- velocity or attach a BodyVelocity: a client-side force can hold
            -- a stale local pose while the server owns/simulates the NPC.
            local LegacyForce = RootPart:FindFirstChild(FREEZE_FORCE_NAME)
            if LegacyForce then
                LegacyForce:Destroy()
            end
        end)
    end

    local function ApplyFreeze(Targets)
        local ActiveTargets = {}

        for _, Target in ipairs(Targets) do
            if Target.Model and Target.Humanoid and Target.RootPart then
                ActiveTargets[Target.Model] = true
                FreezeTarget(Target)
            end
        end

        for Model in pairs(State.FrozenNPCs) do
            if not ActiveTargets[Model] then
                RestoreFrozenTarget(Model)
            end
        end
    end

    RestoreAllFrozen()

    local ToggleCard = Create("Frame", {
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 58),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(ToggleCard, 6)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 18),
        Size = UDim2.new(1, -154, 0, 22),
        BackgroundTransparency = 1,
        Text = "Fast Attack",
        TextColor3 = Colors.Text,
        TextSize = 13,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, ToggleCard)

    local ToggleButton = Create("TextButton", {
        Position = UDim2.new(1, -72, 0.5, -14),
        Size = UDim2.fromOffset(60, 28),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "OFF",
        TextColor3 = Colors.Muted,
        TextSize = 11,
        Font = Enum.Font.GothamSemibold,
        AutoButtonColor = true,
    }, ToggleCard)
    AddCorner(ToggleButton, 5)

    local FreezeButton = Create("TextButton", {
        Position = UDim2.new(1, -140, 0.5, -14),
        Size = UDim2.fromOffset(60, 28),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "LOCK OFF",
        TextColor3 = Colors.Muted,
        TextSize = 8,
        Font = Enum.Font.GothamSemibold,
        AutoButtonColor = true,
    }, ToggleCard)
    AddCorner(FreezeButton, 5)

    local function RefreshToggle()
        if State.AutoFarmAttackEnabled and not State.ManualFastAttackEnabled then
            ToggleButton.Text = "AUTO"
            ToggleButton.TextColor3 = Colors.Text
            ToggleButton.BackgroundColor3 = Color3.fromRGB(70, 73, 80)
        elseif Config.Enabled then
            ToggleButton.Text = "ON"
            ToggleButton.TextColor3 = Colors.Text
            ToggleButton.BackgroundColor3 = Color3.fromRGB(70, 73, 80)
        else
            ToggleButton.Text = "OFF"
            ToggleButton.TextColor3 = Colors.Muted
            ToggleButton.BackgroundColor3 = Colors.PanelHover
        end
    end

    local function RefreshFreezeToggle()
        local IsManualLock = Config.FreezeTargets == true
        local IsFarmLock = State.AutoFarmLockEnabled == true

        if IsManualLock then
            FreezeButton.Text = "LOCK ON"
            FreezeButton.TextColor3 = Colors.Text
            FreezeButton.BackgroundColor3 = Color3.fromRGB(70, 73, 80)
        elseif IsFarmLock then
            FreezeButton.Text = "AUTO LOCK"
            FreezeButton.TextColor3 = Colors.Text
            FreezeButton.BackgroundColor3 = Color3.fromRGB(70, 73, 80)
        else
            FreezeButton.Text = "LOCK OFF"
            FreezeButton.TextColor3 = Colors.Muted
            FreezeButton.BackgroundColor3 = Colors.PanelHover
        end
    end

    local function ApplyFastAttackState()
        Config.Enabled = State.ManualFastAttackEnabled == true
            or State.AutoFarmAttackEnabled == true

        RefreshToggle()
        RefreshFreezeToggle()
    end

    State.SetFastAttackEnabled = function(Enabled)
        State.ManualFastAttackEnabled = Enabled == true
        ApplyFastAttackState()
    end

    State.SetAutoFarmAttack = function(Enabled, MobName)
        State.AutoFarmAttackEnabled = Enabled == true
        if type(MobName) == "string" and MobName ~= "" then
            State.SetAutoFarmTargetName(MobName)
        end
        -- Auto Farm must never force local NPC freezing while validating hits.
        State.AutoFarmLockEnabled = false
        ApplyFastAttackState()
    end

    ToggleButton.MouseButton1Click:Connect(function()
        State.SetFastAttackEnabled(not State.ManualFastAttackEnabled)
    end)

    FreezeButton.MouseButton1Click:Connect(function()
        Config.FreezeTargets = not Config.FreezeTargets

        if not Config.FreezeTargets and not State.AutoFarmLockEnabled then
            RestoreAllFrozen()
        end

        if type(SaveSettings) == "function" then
            SaveSettings()
        end

        RefreshFreezeToggle()
    end)

    local function MakeSlider(Y, Title, ConfigKey, Minimum, Maximum, Step, Formatter)
        local Card = Create("Frame", {
            Position = UDim2.fromOffset(12, Y),
            Size = UDim2.new(1, -24, 0, 68),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
        }, Page)
        AddCorner(Card, 6)

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, 7),
            Size = UDim2.new(1, -100, 0, 20),
            BackgroundTransparency = 1,
            Text = Title,
            TextColor3 = Colors.Text,
            TextSize = 11,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Card)

        local ValueLabel = Create("TextLabel", {
            Position = UDim2.new(1, -102, 0, 7),
            Size = UDim2.fromOffset(90, 20),
            BackgroundTransparency = 1,
            TextColor3 = Colors.Muted,
            TextSize = 11,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, Card)

        local InputArea = Create("TextButton", {
            Position = UDim2.fromOffset(12, 34),
            Size = UDim2.new(1, -24, 0, 22),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
        }, Card)

        local Track = Create("Frame", {
            Position = UDim2.new(0, 0, 0.5, -2),
            Size = UDim2.new(1, 0, 0, 4),
            BackgroundColor3 = Colors.Track,
            BorderSizePixel = 0,
        }, InputArea)
        AddCorner(Track, 2)

        local Fill = Create("Frame", {
            Size = UDim2.new(0, 0, 1, 0),
            BackgroundColor3 = Colors.Fill,
            BorderSizePixel = 0,
        }, Track)
        AddCorner(Fill, 2)

        local Knob = Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(12, 12),
            BackgroundColor3 = Colors.Text,
            BorderSizePixel = 0,
        }, Track)
        AddCorner(Knob, 6)

        local Slider = {}

        local function Refresh()
            local Current = Config[ConfigKey]
            local Percent = math.clamp((Current - Minimum) / (Maximum - Minimum), 0, 1)
            Fill.Size = UDim2.new(Percent, 0, 1, 0)
            Knob.Position = UDim2.new(Percent, 0, 0.5, 0)
            ValueLabel.Text = Formatter(Current)
        end

        function Slider.SetFromX(ScreenX)
            local Width = InputArea.AbsoluteSize.X
            if Width <= 0 then
                return
            end

            local Percent = math.clamp(
                (ScreenX - InputArea.AbsolutePosition.X) / Width,
                0,
                1
            )
            local RawValue = Minimum + Percent * (Maximum - Minimum)
            local Rounded = Minimum + math.floor((RawValue - Minimum) / Step + 0.5) * Step

            if Step < 1 then
                Rounded = tonumber(string.format("%.2f", Rounded))
            end

            local PreviousValue = Config[ConfigKey]
            Config[ConfigKey] = math.clamp(Rounded, Minimum, Maximum)
            Refresh()

            if Config[ConfigKey] ~= PreviousValue and type(SaveSettings) == "function" then
                SaveSettings()
            end
        end

        InputArea.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1
                or Input.UserInputType == Enum.UserInputType.Touch then
                UI.SetActiveSlider(Slider)
                Slider.SetFromX(Input.Position.X)
            end
        end)

        Refresh()
    end

    MakeSlider(82, "Attack interval", "AttackSpeed", 0.12, 0.14, 0.01, function(Value)
        return string.format("%.2f s", Value)
    end)

    MakeSlider(158, "Attack range", "AttackRange", 55, 60, 1, function(Value)
        return string.format("%d studs", Value)
    end)

    RefreshToggle()
    RefreshFreezeToggle()

    local function GetTargets()
        local Character = LocalPlayer.Character
        local Root = Character and Character:FindFirstChild("HumanoidRootPart")
        if not Root then
            return {}
        end

        -- Keep the Auto Farm quest mob filter active while Auto Farm is enabled,
        -- even during travel / quest waits when the attack toggle is temporarily off.
        local NameFilter = State.AutoFarmTargetName

        -- Bring state never filters hit submission. Ghost/local-predicted, moving,
        -- pending, and server-rejected NPCs are all attempted normally; the server
        -- decides which registered hits it accepts.
        local Targets = EnemyUtils.GetTargets(
            Root.Position,
            Config.AttackRange,
            nil,
            NameFilter
        )

        for Index = #Targets, MAX_TARGETS_PER_HIT + 1, -1 do
            table.remove(Targets, Index)
        end

        return Targets
    end

    local function IsFreezeEnabled()
        return Config.FreezeTargets == true
    end

    local function GetLockTargets(Targets)
        local LockTargets = {}
        local PendingTargets = State.BringPendingTargets
        local RejectedTargets = State.BringRejectedTargets
        local Now = os.clock()

        for _, Target in ipairs(Targets) do
            local Model = Target.Model
            local IsPending = PendingTargets and PendingTargets[Model] ~= nil
            local RejectedUntil = RejectedTargets and RejectedTargets[Model]
            local IsRecentlyRejected = type(RejectedUntil) == "number" and RejectedUntil > Now

            if RejectedUntil ~= nil and not IsRecentlyRejected and RejectedTargets then
                RejectedTargets[Model] = nil
            end

            if IsPending or IsRecentlyRejected then
                -- Do not lock a target while Bring is reconciling it or just after
                -- the server has corrected its position. It remains hittable.
                RestoreFrozenTarget(Model)
            else
                LockTargets[#LockTargets + 1] = Target
            end
        end

        return LockTargets
    end

    local function RunAttackCycle()
        local Targets = GetTargets()

        if IsFreezeEnabled() then
            ApplyFreeze(GetLockTargets(Targets))
        else
            RestoreAllFrozen()
        end

        if not Config.Enabled then
            State.TargetCount = 0
            return
        end

        -- Reused buffer: at 8 hits a second, a fresh pair table per target per
        -- cycle was the biggest garbage source in this loop. FireServer
        -- serialises synchronously, so handing it a reused table is safe.
        local Count = 0
        for _, Target in ipairs(Targets) do
            if Target.Model.Parent
                and Target.Humanoid.Parent
                and Target.Humanoid.Health > 0
                and Target.HitPart.Parent then
                Count = Count + 1
                local Pair = HitPairs[Count]
                if not Pair then
                    Pair = {}
                    HitPairs[Count] = Pair
                end
                Pair[1] = Target.Model
                Pair[2] = Target.HitPart
                HitBuffer[Count] = Pair
            end
        end

        -- Trim leftovers from a previous, larger cycle.
        for Index = #HitBuffer, Count + 1, -1 do
            HitBuffer[Index] = nil
        end

        State.TargetCount = Count
        if Count == 0 then
            return
        end

        -- These are RemoteEvents on live Blox Fruits, but some executors and
        -- older builds expose a plain function instead. An unguarded
        -- :FireServer() on nil or a function raised every cycle and the outer
        -- pcall swallowed it, so Fast Attack silently never fired.
        if not FireRemote(RegisterAttack, 0.1) then
            State.LastError = "RegisterAttack unavailable"
            return
        end
        FireRemote(RegisterHit, HitBuffer[1][2], HitBuffer)
    end

    task.spawn(function()
        while State.Generation == Generation do
            local AttackEnabled = Config.Enabled == true
            local FreezeEnabled = IsFreezeEnabled()

            if not AttackEnabled and not FreezeEnabled then
                State.TargetCount = 0
                RestoreAllFrozen()
                task.wait(0.15)
                continue
            end

            local CycleDelay = AttackEnabled and Config.AttackSpeed or 0.10
            -- 0.12 floor instead of 0.08: the extra 40 ms is invisible to the
            -- player and removes a third of the cycles on a weak phone.
            task.wait(math.max(CycleDelay, 0.12))

            if State.Generation ~= Generation then
                break
            end

            if not Config.Enabled and not IsFreezeEnabled() then
                State.TargetCount = 0
                RestoreAllFrozen()
                continue
            end

            local Success, ErrorMessage = pcall(RunAttackCycle)
            if Success then
                State.LastError = nil
            else
                State.LastError = tostring(ErrorMessage)
            end
        end

        RestoreAllFrozen()
    end)
end

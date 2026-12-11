-- Combat.lua | Kill aura, aim assist and triggerbot.
-- Kill aura reuses the same attack remote the mastery page fires; aim assist
-- only moves the local camera, which is client-side and cannot be rejected;
-- triggerbot needs executor mouse support and says so when it is missing.
-- Everything is off by default and every loop stops with the page cache.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.CombatPage
    local Cache = UI.NewCache("Combat")
    local Movement = Context.Movement
    local State = Context.State
    local Generation = Context.Generation
    local Workspace = Context.Workspace or workspace
    local LocalPlayer = Context.LocalPlayer

    local Camera = Workspace.CurrentCamera or game:GetService("Workspace").CurrentCamera

    local RADIUS_STEPS = { 30, 45, 60, 90, 120 }
    local RadiusIndex = 3

    local KillAura = false
    local AimAssist = false
    local Triggerbot = false

    local Kills = 0
    local Swings = 0

    -- ---------------------------------------------------------------- helpers

    local function GetRoot()
        if Movement and Movement.GetRoot then
            local Ok, Root = pcall(Movement.GetRoot)
            if Ok and Root then
                return Root
            end
        end
        local Character = LocalPlayer and LocalPlayer.Character
        return Character and Character:FindFirstChild("HumanoidRootPart") or nil
    end

    -- ------------------------------------------------------------ shared scan

    -- Aim assist, triggerbot and kill aura all need the same sorted enemy
    -- list, so one scan fills a preallocated pool and the three loops read it.
    -- Records are reused and shifted by reference, never re-created, so the
    -- scan allocates nothing per enemy and the pool can never grow.
    local MAX_TARGETS = 64
    local TARGETS = {}
    for Index = 1, MAX_TARGETS do
        TARGETS[Index] = { Model = nil, Root = nil, Head = nil, Distance = 0 }
    end
    Cache:TrackTable(TARGETS)

    local TargetCount = 0
    local LastScan = 0

    local function ClearTargets()
        for Index = 1, MAX_TARGETS do
            local Record = TARGETS[Index]
            Record.Model = nil
            Record.Root = nil
            Record.Head = nil
            Record.Distance = 0
        end
        TargetCount = 0
    end

    -- Triggerbot is fixed at 60 studs while the other two follow the radius
    -- button, so one scan covers the wider of the two and the loops filter.
    local function ScanRadius()
        local Selected = RADIUS_STEPS[RadiusIndex]
        if Selected > 60 then
            return Selected
        end
        return 60
    end

    -- Sorted insert into the fixed pool, nearest first.
    local function InsertTarget(Model, Root, Distance, Head)
        if TargetCount >= MAX_TARGETS then
            return
        end
        TargetCount = TargetCount + 1
        local Record = TARGETS[TargetCount]
        Record.Model = Model
        Record.Root = Root
        Record.Head = Head
        Record.Distance = Distance

        local Position = TargetCount
        while Position > 1 and TARGETS[Position - 1].Distance > Distance do
            TARGETS[Position] = TARGETS[Position - 1]
            Position = Position - 1
        end
        TARGETS[Position] = Record
    end

    local function FirstTarget(MaxDistance)
        if LastScan == 0 then
            return nil
        end
        for Index = 1, TargetCount do
            local Record = TARGETS[Index]
            if Record.Distance <= MaxDistance then
                return Record
            end
        end
        return nil
    end

    local function CountTargets(MaxDistance)
        local Total = 0
        for Index = 1, TargetCount do
            if TARGETS[Index].Distance > MaxDistance then
                break
            end
            Total = Total + 1
        end
        return Total
    end

    local function ScanTargets()
        ClearTargets()
        if not AimAssist and not Triggerbot and not KillAura then
            return
        end
        if not State or State.Generation ~= Generation or Page.Parent == nil then
            return
        end

        local Root = GetRoot()
        if not Root then
            return
        end

        local Container = Workspace:FindFirstChild("Enemies")
        if not Container then
            return
        end

        local Radius = ScanRadius()
        local Origin = Root.Position

        -- Any throw in here stops the single shared scan loop that feeds kill
        -- aura, aim assist and triggerbot, so one malformed rig is isolated
        -- instead of disabling all three.
        local function ScanOne(Enemy)
            if not (Enemy:IsA("Model") and Enemy.Parent) then
                return
            end

            local Humanoid = Enemy:FindFirstChildOfClass("Humanoid")
            if not Humanoid or Humanoid.Health <= 0 then
                return
            end

            -- A name match does not prove the class: reading .Position from a
            -- Folder raises "Position is not a valid member of Folder".
            local EnemyRoot = Enemy:FindFirstChild("HumanoidRootPart")
            if not (EnemyRoot and EnemyRoot:IsA("BasePart")) then
                return
            end

            local Distance = (EnemyRoot.Position - Origin).Magnitude
            if Distance > Radius then
                return
            end

            local Head = Enemy:FindFirstChild("Head")
            if not (Head and Head:IsA("BasePart")) then
                Head = nil
            end

            InsertTarget(Enemy, EnemyRoot, Distance, Head)
        end

        local Children = Container:GetChildren()
        for Index = 1, #Children do
            pcall(ScanOne, Children[Index])
        end

        LastScan = tick()
    end

    -- The attack remote is an Instance in this build; accept a plain function too.
    local function CallFireServer(Remote, Target)
        return Remote:FireServer(Target)
    end

    local function FireAttack(Target)
        local Remote = Context.RegisterAttack
        if Remote == nil then
            return false
        end
        if type(Remote) == "function" then
            local Ok = pcall(Remote, Target)
            return Ok
        end
        local Ok = pcall(CallFireServer, Remote, Target)
        return Ok
    end

    -- Registered before the feature loops so the shared list is fresh when
    -- they run. It is idling whenever all three toggles are off.
    Cache:Every(0.15, ScanTargets)

    -- ---------------------------------------------------------------- ui

    local function MakeCard(Index, Title, Subtitle, Height)
        local Card = Create("Frame", {
            Name = "Combat_" .. Index,
            Position = UDim2.fromOffset(12, 12 + (Index - 1) * (Height + 10)),
            Size = UDim2.new(1, -24, 0, Height),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
        }, Page)
        AddCorner(Card, 8)
        AddStroke(Card, Colors.Border, 0.35)
        Cache:Track(Card)

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, 9),
            Size = UDim2.new(1, -100, 0, 15),
            BackgroundTransparency = 1,
            Text = Title,
            TextColor3 = Colors.Text,
            TextSize = 11.5,
            Font = Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Card)

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, 25),
            Size = UDim2.new(1, -100, 0, 13),
            BackgroundTransparency = 1,
            Text = Subtitle,
            TextColor3 = Colors.Muted,
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextWrapped = true,
        }, Card)

        return Card
    end

    local function MakeToggle(Card, Y, OnClick)
        local Button = Create("TextButton", {
            Name = "Toggle",
            Position = UDim2.new(1, -60, 0, Y),
            Size = UDim2.fromOffset(48, 22),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
            Text = "OFF",
            TextColor3 = Colors.Muted,
            TextSize = 9.5,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = false,
        }, Card)
        AddCorner(Button, 6)
        Cache:Track(Button)

        local function Paint(On)
            Button.Text = On and "ON" or "OFF"
            Button.TextColor3 = On and Colors.Text or Colors.Muted
        end

        -- The handler receives the paint function, so it can update the label
        -- without referencing a local that is declared after this closure.
        Cache:Bind(Button.MouseButton1Click, function()
            OnClick(Paint)
        end)

        Paint(false)
        return Button, Paint
    end

    -- ---------------------------------------------------------------- kill aura

    local AuraCard = MakeCard(1, "Kill aura", "Attacks every enemy inside the radius", 84)

    local RadiusButton = Create("TextButton", {
        Name = "Radius",
        Position = UDim2.fromOffset(12, 46),
        Size = UDim2.fromOffset(104, 24),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "Radius: " .. RADIUS_STEPS[RadiusIndex],
        TextColor3 = Colors.Text,
        TextSize = 9.5,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
    }, AuraCard)
    AddCorner(RadiusButton, 6)

    local AuraStatus = Create("TextLabel", {
        Name = "AuraStatus",
        Position = UDim2.fromOffset(124, 51),
        Size = UDim2.new(1, -190, 0, 14),
        BackgroundTransparency = 1,
        Text = "idle",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, AuraCard)

    MakeToggle(AuraCard, 47, function(Paint)
        KillAura = not KillAura
        Paint(KillAura)
        AuraStatus.Text = KillAura and "running" or "idle"
        AuraStatus.TextColor3 = KillAura and Color3.fromRGB(120, 190, 140) or Colors.Muted
    end)

    Cache:Bind(RadiusButton.MouseButton1Click, function()
        RadiusIndex = RadiusIndex % #RADIUS_STEPS + 1
        RadiusButton.Text = "Radius: " .. RADIUS_STEPS[RadiusIndex]
    end)

    -- ---------------------------------------------------------------- aim assist

    local AimCard = MakeCard(2, "Aim assist", "Moves the camera onto the nearest enemy", 64)

    local AimStatus = Create("TextLabel", {
        Name = "AimStatus",
        Position = UDim2.fromOffset(12, 44),
        Size = UDim2.new(1, -100, 0, 13),
        BackgroundTransparency = 1,
        Text = "no target",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, AimCard)

    local _, PaintAim = MakeToggle(AimCard, 20, function(Paint)
        AimAssist = not AimAssist
        Paint(AimAssist)
    end)

    local function AimCamera(AimAt)
        local Cam = Workspace.CurrentCamera or Camera
        if not Cam then
            return false
        end
        -- While CameraType is Custom the default camera script rewrites CFrame
        -- every frame, so the aim would fight the player and never hold.
        if Cam.CameraType ~= Enum.CameraType.Scriptable then
            pcall(function()
                Cam.CameraType = Enum.CameraType.Scriptable
            end)
        end
        Cam.CFrame = CFrame.lookAt(Cam.CFrame.Position, AimAt)
        return true
    end

    Cache:Every(0.15, function()
        if not AimAssist or State.Generation ~= Generation or Page.Parent == nil then
            return
        end

        local Target = FirstTarget(RADIUS_STEPS[RadiusIndex])
        if not Target then
            AimStatus.Text = "no target"
            return
        end

        local AimAt = Target.Head and Target.Head.Position or Target.Root.Position
        -- pcall only reports whether the call raised, not what it returned, so
        -- bind the result: previously the label said "locked" even when the
        -- camera was unavailable and nothing moved.
        local Ok, Moved = pcall(AimCamera, AimAt)
        local Locked = Ok and Moved == true

        AimStatus.Text = Locked and ("locked: " .. Target.Model.Name) or "camera unavailable"
        AimStatus.TextColor3 = Locked and Color3.fromRGB(120, 190, 140) or Colors.Muted
        PaintAim(AimAssist)
    end)

    -- ---------------------------------------------------------------- triggerbot

    local TriggerCard = MakeCard(3, "Triggerbot", "Clicks when an enemy is under the crosshair", 64)

    local function HasMouse()
        if type(mouse1click) == "function" then
            return "mouse1click"
        end
        if type(mouse1press) == "function" and type(mouse1release) == "function" then
            return "mouse1press"
        end
        return nil
    end

    local TriggerStatus = Create("TextLabel", {
        Name = "TriggerStatus",
        Position = UDim2.fromOffset(12, 44),
        Size = UDim2.new(1, -100, 0, 13),
        BackgroundTransparency = 1,
        Text = HasMouse() and "ready" or "executor has no mouse API",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, TriggerCard)

    local _, PaintTrigger = MakeToggle(TriggerCard, 20, function(Paint)
        if not HasMouse() then
            TriggerStatus.Text = "executor has no mouse API"
            return
        end
        Triggerbot = not Triggerbot
        Paint(Triggerbot)
    end)

    local CanClick = Cache:Guard(0.12)

    Cache:Every(0.15, function()
        if not Triggerbot or State.Generation ~= Generation or Page.Parent == nil then
            return
        end

        -- Mouse support is checked before the shared list is even read.
        local Mode = HasMouse()
        if not Mode then
            return
        end

        local Target = FirstTarget(60)
        if not Target then
            TriggerStatus.Text = "no target"
            return
        end

        if not CanClick() then
            return
        end

        if Mode == "mouse1click" then
            pcall(mouse1click)
        else
            pcall(mouse1press)
            task.wait(0.03)
            pcall(mouse1release)
        end

        Swings = Swings + 1
        TriggerStatus.Text = "clicked " .. Swings
    end)

    -- ---------------------------------------------------------------- aura loop

    local CanSwing = Cache:Guard(0.08)

    Cache:Every(0.2, function()
        if not KillAura or State.Generation ~= Generation or Page.Parent == nil then
            return
        end
        if not CanSwing() then
            return
        end

        local InRange = CountTargets(RADIUS_STEPS[RadiusIndex])
        if InRange == 0 then
            AuraStatus.Text = "idle"
            return
        end

        local Limit = InRange
        if Limit > 8 then
            Limit = 8
        end

        local Sent = 0
        for Index = 1, Limit do
            if FireAttack(TARGETS[Index].Model) then
                Sent = Sent + 1
            end
        end

        Kills = Kills + Sent
        AuraStatus.Text = string.format("%d targets · %d swings", InRange, Kills)
        AuraStatus.TextColor3 = Color3.fromRGB(120, 190, 140)
    end)

    -- ---------------------------------------------------------------- info

    local InfoCard = MakeCard(4, "Read me", "", 78)
    local InfoLabel = Create("TextLabel", {
        Position = UDim2.fromOffset(12, 24),
        Size = UDim2.new(1, -24, 1, -32),
        BackgroundTransparency = 1,
        Text = "Kill aura fires the same attack remote the mastery page uses. Aim assist only turns the camera locally. Triggerbot needs an executor that exposes mouse1click; without it the toggle stays off.",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
    }, InfoCard)

    Cache:OnDestroy(function()
        KillAura = false
        AimAssist = false
        Triggerbot = false
        Kills, Swings = 0, 0

        -- Hand the camera back, otherwise the player is left locked in
        -- Scriptable mode with no camera control after the window closes.
        pcall(function()
            local Cam = Workspace.CurrentCamera or Camera
            if Cam and Cam.CameraType == Enum.CameraType.Scriptable then
                Cam.CameraType = Enum.CameraType.Custom
            end
        end)
    end)
end

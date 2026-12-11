-- Mastery.lua | Weapon swing helper, equipped tool readout, and hold position.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.MasteryPage
    local Cache = UI.NewCache("Mastery")
    local Movement = Context.Movement
    local State = Context.State
    local Generation = Context.Generation
    local Workspace = Context.Workspace or workspace
    local LocalPlayer = Context.LocalPlayer
    local CommF = Context.CommF

    local SWING_RANGE = 60
    local SWING_INTERVAL = 0.3

    local Enabled = false
    local HoldEnabled = false
    local Swings = 0

    local function Label(Parent, Text, Y, Height, Size, Color, Bold)
        local Object = Create("TextLabel", {
            Position = UDim2.fromOffset(12, Y),
            Size = UDim2.new(1, -24, 0, Height or 14),
            BackgroundTransparency = 1,
            Text = Text or "",
            TextColor3 = Color or Colors.Muted,
            TextSize = Size or 10,
            Font = Bold and Enum.Font.GothamBold or Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            TextWrapped = true,
        }, Parent)
        return Object
    end

    local function Card(Name, Y, Height)
        local Frame = Create("Frame", {
            Name = Name,
            Position = UDim2.fromOffset(12, Y),
            Size = UDim2.new(1, -24, 0, Height),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
        }, Page)
        AddCorner(Frame, 8)
        AddStroke(Frame, Colors.Border, 0.35)
        Cache:Track(Frame)
        return Frame
    end

    local function Button(Parent, Text, X, Y, Width, Height)
        local Object = Create("TextButton", {
            Position = UDim2.fromOffset(X, Y),
            Size = UDim2.fromOffset(Width, Height),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
            AutoButtonColor = true,
            Text = Text,
            TextColor3 = Colors.Text,
            TextSize = 10,
            Font = Enum.Font.Gotham,
            TextWrapped = true,
        }, Parent)
        AddCorner(Object, 6)
        AddStroke(Object, Colors.Border, 0.3)
        Cache:Track(Object)
        return Object
    end

    local function Clip(Text, Limit)
        Text = tostring(Text or "")
        if #Text > Limit then
            return string.sub(Text, 1, Limit - 3) .. "..."
        end
        return Text
    end

    local function GetRoot()
        if Movement and Movement.GetRoot then
            local Ok, Root = pcall(Movement.GetRoot)
            if Ok and Root then
                return Root
            end
        end
        local Character = LocalPlayer and LocalPlayer.Character
        local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
        local Root = Humanoid and Humanoid.RootPart
        return Root
    end

    -- ------------------------------------------------------------------ card 1

    local SwingCard = Card("MasterySwings", 12, 128)
    Label(SwingCard, "Weapon mastery", 10, 16, 12, Colors.Text, true)
    Label(SwingCard, "Sends one registered swing every 0.3s at the nearest enemy in 60 studs.", 28, 26, 9)
    local SwingStatus = Label(SwingCard, "0 swings", 96, 14, 10)
    local SwingButton = Button(SwingCard, "Mastery: OFF", 12, 62, 140, 26)

    -- ------------------------------------------------------------------ card 2

    local ToolCard = Card("MasteryTool", 150, 66)
    Label(ToolCard, "Equipped tool", 10, 16, 12, Colors.Text, true)
    local ToolLabel = Label(ToolCard, "No tool equipped", 30, 14, 10, Colors.Muted)

    -- ------------------------------------------------------------------ card 3

    local HoldCard = Card("MasteryHold", 226, 112)
    Label(HoldCard, "Hold position", 10, 16, 12, Colors.Text, true)
    Label(HoldCard, "Locks the character to its current spot while enabled.", 28, 24, 9)
    local HoldButton = Button(HoldCard, "Hold position: OFF", 12, 60, 160, 26)
    local HoldStatus = Label(HoldCard, "Not holding", 94, 14, 10)

    -- ------------------------------------------------------------------ helpers

    -- The candidate list is allocated once and refilled every pass. Clearing it
    -- first means it never grows and no per-tick array is handed to the GC.
    local EnemyScratch = Cache:TrackTable({})

    -- One distance helper for the whole module. pcall(MeasureDistance, Part,
    -- Origin) passes the arguments instead of wrapping them in a closure, so
    -- the per-enemy loop allocates nothing.
    local function MeasureDistance(Part, Origin)
        return (Part.Position - Origin).Magnitude
    end

    local function FindNearestEnemy()
        Cache.Clear(EnemyScratch)

        local Enemies = Workspace:FindFirstChild("Enemies")
        local Root = GetRoot()
        if not Enemies or not Root then
            return nil
        end

        local Origin = Root.Position
        local BestModel = nil
        local BestPart = nil
        local BestDistance = SWING_RANGE

        local Children = Enemies:GetChildren()
        for Index = 1, #Children do
            local Model = Children[Index]
            if Model:IsA("Model") and Model.Parent then
                EnemyScratch[#EnemyScratch + 1] = Model
            end
        end

        for Index = 1, #EnemyScratch do
            local Model = EnemyScratch[Index]
            if Model.Parent then
                local Humanoid = Model:FindFirstChildOfClass("Humanoid")
                local Part = Model.PrimaryPart or Model:FindFirstChild("HumanoidRootPart")
                if not Part then
                    local Parts = Model:GetChildren()
                    for PartIndex = 1, #Parts do
                        local Child = Parts[PartIndex]
                        if Child:IsA("BasePart") then
                            Part = Child
                            break
                        end
                    end
                end
                if Part and (not Humanoid or Humanoid.Health > 0) then
                    local Ok, Distance = pcall(MeasureDistance, Part, Origin)
                    if Ok and Distance and Distance <= BestDistance then
                        BestDistance = Distance
                        BestModel = Model
                        BestPart = Part
                    end
                end
            end
        end

        Cache.Clear(EnemyScratch)
        return BestModel, BestPart
    end

    -- Context.RegisterAttack is an Instance in this build, but callers may pass
    -- a plain function; support both and never throw into the loop.
    --
    -- Do not probe Remote.FireServer with type(): Roblox raises for a member a
    -- class does not have ("FireServer is not a valid member of Folder")
    -- instead of returning nil. Just attempt the call and let pcall decide.
    local function FireRemote(Remote, ...)
        if not Remote then
            return false
        end
        if type(Remote) == "function" then
            return (pcall(Remote, ...))
        end
        return (pcall(function(...)
            return Remote:FireServer(...)
        end, ...))
    end

    local function SwingAt(Model, Part)
        if State and State.Generation and Generation and State.Generation ~= Generation then
            return false
        end
        local Sent = FireRemote(Context.RegisterAttack, 0.1)
        if Sent and Part and Part.Parent then
            FireRemote(Context.RegisterHit, Part, { { Model, Part } })
        end
        return Sent
    end

    local function UpdateSwingLabel()
        SwingStatus.Text = tostring(Swings) .. (Swings == 1 and " swing" or " swings")
    end

    local function SetSwings(On)
        Enabled = On
        SwingButton.Text = On and "Mastery: ON" or "Mastery: OFF"
        SwingButton.BackgroundColor3 = On and Colors.AccentSoft or Colors.PanelHover
        UpdateSwingLabel()
    end

    Cache:Bind(SwingButton.MouseButton1Click, function()
        SetSwings(not Enabled)
    end)

    local function ReadTool()
        local Character = LocalPlayer and LocalPlayer.Character
        local Tool = Character and Character:FindFirstChildOfClass("Tool")
        if Tool then
            ToolLabel.Text = Clip(Tool.Name, 48)
            ToolLabel.TextColor3 = Colors.Text
        else
            ToolLabel.Text = "No tool equipped"
            ToolLabel.TextColor3 = Colors.Muted
        end
    end

    local function SetHold(On)
        if not Movement or not Movement.HoldPosition then
            HoldButton.Text = "Hold position: OFF"
            HoldStatus.Text = "Movement.HoldPosition is unavailable"
            return
        end

        if On then
            local Root = GetRoot()
            local Position = nil
            if Root then
                Position = Root.Position
            elseif Movement.GetRoot then
                local Ok, Fallback = pcall(Movement.GetRoot)
                if Ok and Fallback then
                    Position = Fallback.Position
                end
            end
            if not Position then
                HoldButton.Text = "Hold position: OFF"
                HoldStatus.Text = "No character to hold"
                return
            end
            local Ok, Held = pcall(Movement.HoldPosition, Position)
            if Ok and Held then
                HoldStatus.Text = "Holding at " .. tostring(math.floor(Position.X)) .. ", " .. tostring(math.floor(Position.Z))
            else
                HoldStatus.Text = "HoldPosition returned false"
                HoldButton.Text = "Hold position: OFF"
                return
            end
        else
            if Movement.ReleaseHover then
                pcall(Movement.ReleaseHover)
            elseif Movement.Stop then
                pcall(Movement.Stop)
            end
            HoldStatus.Text = "Not holding"
        end

        HoldEnabled = On
        HoldButton.Text = On and "Hold position: ON" or "Hold position: OFF"
        HoldButton.BackgroundColor3 = On and Colors.AccentSoft or Colors.PanelHover
    end

    Cache:Bind(HoldButton.MouseButton1Click, function()
        SetHold(not HoldEnabled)
    end)

    -- ------------------------------------------------------------------- loops

    -- Swinging is a toggled feature, so it keeps running on other tabs by
    -- design; it must idle as soon as the toggle is off.
    Cache:Every(SWING_INTERVAL, function()
        if not Enabled then
            return
        end
        local Model, Part = FindNearestEnemy()
        if not Model then
            return
        end
        if SwingAt(Model, Part) then
            Swings = Swings + 1
            UpdateSwingLabel()
        end
    end)

    -- The tool readout is cosmetic: no point polling while the page is hidden.
    Cache:Every(0.5, function()
        if State and State.Generation and Generation and State.Generation ~= Generation then
            return
        end
        if not Page.Visible then
            return
        end
        ReadTool()
    end)

    Cache:Bind(LocalPlayer.CharacterAdded, function()
        Swings = 0
        SetSwings(Enabled)
        ReadTool()
    end)

    UpdateSwingLabel()
    ReadTool()

    Cache:OnDestroy(function()
        Enabled = false
        HoldEnabled = false
        if Movement and Movement.ReleaseHover then
            pcall(Movement.ReleaseHover)
        end
    end)
end

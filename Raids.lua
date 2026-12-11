-- Raids.lua | Manual raid controls, requirements info, and a passive raid watch.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.RaidsPage
    local Cache = UI.NewCache("Raids")
    local Movement = Context.Movement
    local State = Context.State
    local Generation = Context.Generation
    local Workspace = Context.Workspace or workspace
    local LocalPlayer = Context.LocalPlayer
    local CommF = Context.CommF

    local AutoEnabled = false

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
        Text = tostring(Text or ""):gsub("%s+", " ")
        if #Text > Limit then
            return string.sub(Text, 1, Limit - 3) .. "..."
        end
        return Text
    end

    local function Describe(Value)
        local Kind = type(Value)
        if Kind == "string" then
            return Clip(Value, 90)
        end
        if Kind == "number" or Kind == "boolean" or Kind == "nil" then
            return tostring(Value)
        end
        if Kind == "table" then
            local Parts = {}
            for Key, Item in pairs(Value) do
                if #Parts >= 3 then
                    break
                end
                if type(Item) ~= "table" then
                    Parts[#Parts + 1] = tostring(Key) .. "=" .. tostring(Item)
                end
            end
            if #Parts == 0 then
                return "table"
            end
            return Clip(table.concat(Parts, ", "), 90)
        end
        return Kind
    end

    -- ------------------------------------------------------------------ card 1

    local ControlCard = Card("RaidsControl", 12, 172)
    Label(ControlCard, "Raid control", 10, 16, 12, Colors.Text, true)
    local StateLabel = Label(ControlCard, "Raid state: unknown (press Check)", 28, 30, 10)

    local CheckButton = Button(ControlCard, "Check", 12, 66, 56, 24)
    local BuyButton = Button(ControlCard, "Buy chip", 74, 66, 78, 24)
    local StartButton = Button(ControlCard, "Start raid", 158, 66, 78, 24)
    local TeleportButton = Button(ControlCard, "Teleport to raid", 12, 96, 132, 24)
    local StatusLabel = Label(ControlCard, "Idle. Remote calls run only when you press a button.", 128, 34, 9)

    -- ------------------------------------------------------------------ card 2

    local InfoCard = Card("RaidsInfo", 194, 128)
    Label(InfoCard, "In-game requirements", 10, 16, 12, Colors.Text, true)
    Label(InfoCard, "- Level 1100 or higher", 30, 14, 9, Colors.Muted)
    Label(InfoCard, "- One raid chip, bought in game or with Buy chip", 46, 14, 9, Colors.Muted)
    Label(InfoCard, "- A full crew of players ready to join the raid", 62, 14, 9, Colors.Muted)
    Label(InfoCard, "- The server must accept the request; some servers rate-limit or reject it. Nothing here is simulated, and a rejected request is reported in the status line above.", 84, 36, 9, Colors.Muted)

    -- ------------------------------------------------------------------ card 3

    local AutoCard = Card("RaidsAuto", 332, 132)
    Label(AutoCard, "Auto start next raid", 10, 16, 12, Colors.Text, true)
    Label(AutoCard, "Watches for RaidIsland only. It does not bypass requirements and never calls a remote on its own.", 28, 30, 9)
    local AutoButton = Button(AutoCard, "Auto start next raid: OFF", 12, 62, 190, 26)
    local AutoStatus = Label(AutoCard, "Off", 98, 26, 9)

    -- ------------------------------------------------------------------ helpers

    local function SetStatus(Text, IsError)
        StatusLabel.Text = Clip(Text, 120)
        StatusLabel.TextColor3 = IsError and Colors.AccentAlt or Colors.Muted
    end

    local function RemoteReady()
        if CommF == nil then
            return false
        end
        -- Never probe an Instance member with type(): Roblox raises for a
        -- member the class does not have rather than returning nil. Ask the
        -- class instead, inside pcall so a non-Instance cannot throw either.
        local Ok, IsFunction = pcall(function()
            return CommF:IsA("RemoteFunction")
        end)
        return Ok and IsFunction == true
    end

    local function Invoke(Action, ...)
        if not RemoteReady() then
            return false, "CommF is unavailable"
        end
        local Args = { ... }
        local Ok, Result = pcall(function()
            return CommF:InvokeServer(Action, unpack(Args))
        end)
        if not Ok then
            return false, Result
        end
        return true, Result
    end

    local function ReadIsland()
        local Island = Workspace:FindFirstChild("RaidIsland")
        if not Island then
            return nil
        end
        local Position = nil
        if Island:IsA("Model") then
            local Ok, Pivot = pcall(function()
                return Island:GetPivot()
            end)
            if Ok and Pivot then
                Position = Pivot.Position
            end
        elseif Island:IsA("BasePart") then
            Position = Island.Position
        end
        return Island, Position
    end

    local function SetAuto(On)
        AutoEnabled = On
        AutoButton.Text = On and "Auto start next raid: ON" or "Auto start next raid: OFF"
        AutoButton.BackgroundColor3 = On and Colors.AccentSoft or Colors.PanelHover
        if On then
            AutoStatus.Text = "Watching for RaidIsland (checks every 10s)"
        else
            AutoStatus.Text = "Off"
        end
    end

    -- ------------------------------------------------------------------ buttons

    -- One request per press, with a 5 second floor so a held click cannot spam.
    Cache:Bind(CheckButton.MouseButton1Click, function()
        if not Cache:Debounce("raidcheck", 5) then
            SetStatus("Check is limited to once every 5 seconds")
            return
        end
        SetStatus("Checking raid state...")
        local Ok, Result = Invoke("Raids")
        if Ok then
            StateLabel.Text = "Raid state: " .. Describe(Result)
            StateLabel.TextColor3 = Colors.Text
            SetStatus("Check completed")
        else
            StateLabel.Text = "Raid state: request failed"
            SetStatus("Check failed: " .. Describe(Result), true)
        end
    end)

    Cache:Bind(BuyButton.MouseButton1Click, function()
        SetStatus("Requesting a raid chip...")
        local Ok, Result = Invoke("Raids", "Buy")
        if Ok then
            SetStatus("Buy chip replied: " .. Describe(Result))
        else
            SetStatus("Buy chip failed: " .. Describe(Result), true)
        end
    end)

    Cache:Bind(StartButton.MouseButton1Click, function()
        SetStatus("Requesting raid start...")
        local Ok, Result = Invoke("Raids", "Start")
        if Ok then
            SetStatus("Start raid replied: " .. Describe(Result))
        else
            SetStatus("Start raid failed: " .. Describe(Result), true)
        end
    end)

    Cache:Bind(TeleportButton.MouseButton1Click, function()
        local Island, Position = ReadIsland()
        if not Island then
            SetStatus("RaidIsland not found in the workspace", true)
            return
        end
        if not Position then
            SetStatus("RaidIsland exists but has no readable position", true)
            return
        end
        if not Movement or not Movement.MoveTo then
            SetStatus("Movement.MoveTo is unavailable", true)
            return
        end
        SetStatus("Moving to RaidIsland...")
        local Target = Position + Vector3.new(0, 4, 0)
        local Ok, Moved, Err = pcall(Movement.MoveTo, Target, 200, true)
        if Ok and Moved then
            SetStatus("Arrived at RaidIsland")
        else
            SetStatus("Teleport failed: " .. Describe(Err), true)
        end
    end)

    Cache:Bind(AutoButton.MouseButton1Click, function()
        SetAuto(not AutoEnabled)
    end)

    -- ------------------------------------------------------------------- watch

    Cache:Every(10, function()
        if not AutoEnabled then
            return
        end
        if State and State.Generation and Generation and State.Generation ~= Generation then
            return
        end
        -- Hidden tab: this loop only refreshes labels, so skip the work.
        if not Page.Visible then
            return
        end
        local Island = ReadIsland()
        if Island then
            AutoStatus.Text = "RaidIsland is up. Start the raid manually."
        else
            AutoStatus.Text = "Waiting for RaidIsland..."
        end
    end)

    AutoStatus.Text = "Off"
    StateLabel.TextColor3 = Colors.Muted

    Cache:OnDestroy(function()
        AutoEnabled = false
    end)
end

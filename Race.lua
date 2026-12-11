-- Race.lua | Race readout and trial travel.
-- Reads the race the server replicates (a StringValue under the player's Data
-- folder) and lists the trial locations. Coordinates are community-sourced and
-- only approximate, so each row says so instead of pretending to be exact.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.RacePage
    local Cache = UI.NewCache("Race")
    local Movement = Context.Movement
    local State = Context.State
    local Generation = Context.Generation
    local LocalPlayer = Context.LocalPlayer

    local REFRESH = 2

    local TRIALS = {
        { Name = "Ancient Trial", X = 5600, Y = 850, Z = 1200 },
        { Name = "Cyborg Trial", X = 5600, Y = 850, Z = 1200 },
        { Name = "Ghoul Trial", X = -5400, Y = 200, Z = -2700 },
        { Name = "Fishman Trial", X = 5200, Y = 600, Z = 500 },
        { Name = "Mink Trial", X = 2276, Y = 25, Z = -6490 },
        { Name = "Human Trial", X = -16641, Y = 213, Z = 435 },
        { Name = "Race V4 Altar", X = -5436, Y = 815, Z = -2701 },
    }

    -- ---------------------------------------------------------------- ui

    local Header = Create("Frame", {
        Name = "RaceHeader",
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 78),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(Header, 8)
    AddStroke(Header, Colors.Border, 0.35)
    Cache:Track(Header)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 8),
        Size = UDim2.new(1, -24, 0, 16),
        BackgroundTransparency = 1,
        Text = "Your race",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Header)

    local RaceLabel = Create("TextLabel", {
        Name = "RaceName",
        Position = UDim2.fromOffset(12, 30),
        Size = UDim2.new(1, -24, 0, 22),
        BackgroundTransparency = 1,
        Text = "Reading...",
        TextColor3 = Colors.Text,
        TextSize = 17,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Header)

    local MetaLabel = Create("TextLabel", {
        Name = "RaceMeta",
        Position = UDim2.fromOffset(12, 54),
        Size = UDim2.new(1, -24, 0, 14),
        BackgroundTransparency = 1,
        Text = "Level unknown",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Header)

    local Info = Create("Frame", {
        Name = "RaceInfo",
        Position = UDim2.fromOffset(12, 100),
        Size = UDim2.new(1, -24, 0, 52),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(Info, 8)
    AddStroke(Info, Colors.Border, 0.35)
    Cache:Track(Info)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 7),
        Size = UDim2.new(1, -24, 0, 38),
        BackgroundTransparency = 1,
        Text = "Changing race needs a Race Reroll from the in-game shop, and trials need the level the trial asks for. This page only travels; it cannot grant or reroll a race.",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Info)

    local List = Create("ScrollingFrame", {
        Name = "RaceList",
        Position = UDim2.fromOffset(12, 162),
        Size = UDim2.new(1, -24, 1, -174),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Colors.Muted,
        Active = true,
    }, Page)
    Cache:Track(List)

    Create("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 4),
    }, List)

    for Index, Trial in ipairs(TRIALS) do
        local Row = Create("TextButton", {
            Name = "Trial_" .. Index,
            LayoutOrder = Index,
            Size = UDim2.new(1, 0, 0, 40),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
        }, List)
        AddCorner(Row, 8)

        Create("TextLabel", {
            Position = UDim2.fromOffset(10, 5),
            Size = UDim2.new(1, -100, 0, 14),
            BackgroundTransparency = 1,
            Text = Trial.Name,
            TextColor3 = Colors.Text,
            TextSize = 11,
            Font = Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        Create("TextLabel", {
            Position = UDim2.fromOffset(10, 21),
            Size = UDim2.new(1, -100, 0, 12),
            BackgroundTransparency = 1,
            Text = "unverified coordinates",
            TextColor3 = Color3.fromRGB(190, 165, 120),
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        local Go = Create("TextButton", {
            Name = "Go",
            Position = UDim2.new(1, -70, 0.5, -11),
            Size = UDim2.fromOffset(62, 22),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
            Text = "Go",
            TextColor3 = Colors.Text,
            TextSize = 9.5,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = false,
        }, Row)
        AddCorner(Go, 5)

        Go.MouseButton1Click:Connect(function()
            if Movement and Movement.MoveTo then
                Movement.MoveTo(Vector3.new(Trial.X, Trial.Y + 6, Trial.Z), 200, true)
            end
        end)
    end

    -- ---------------------------------------------------------------- readout

    local function ReadRace()
        if not LocalPlayer then
            return nil, nil
        end

        local Data = LocalPlayer:FindFirstChild("Data")
        if not Data then
            return nil, nil
        end

        local Level = Data:FindFirstChild("Level")
        -- Same rule as elsewhere: never read .Value off an unverified child.
        local LevelValue = (Level and Level:IsA("ValueBase")) and tonumber(Level.Value) or nil

        local RaceValue = nil
        local Children = Data:GetChildren()
        for Index = 1, #Children do
            local Child = Children[Index]
            if string.find(string.lower(Child.Name), "race", 1, true) then
                RaceValue = Child
                break
            end
        end

        if not RaceValue then
            return nil, LevelValue
        end

        if not (RaceValue:IsA("ValueBase") or RaceValue:IsA("StringValue")) then
            return nil, LevelValue
        end

        return tostring(RaceValue.Value), LevelValue
    end

    Cache:Every(REFRESH, function()
        if State.Generation ~= Generation or Page.Parent == nil or not Page.Visible then
            return
        end

        local Ok, Race, Level = pcall(ReadRace)
        if not Ok then
            RaceLabel.Text = "Unreadable"
            MetaLabel.Text = "The data folder could not be read"
            return
        end

        if Race and Race ~= "" then
            RaceLabel.Text = Race
        else
            RaceLabel.Text = "Unknown"
        end

        if Level then
            MetaLabel.Text = string.format("Level %d  ·  race read from Player.Data", Level)
        else
            MetaLabel.Text = "Race not replicated yet"
        end
    end)
end

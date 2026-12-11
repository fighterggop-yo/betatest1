-- Players.lua | Player list with distance and travel.
-- Refreshes on a timer and on PlayerAdded/PlayerRemoving rather than per frame,
-- so a busy server costs two table walks a second and nothing in between.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.PlayersPage
    local Cache = UI.NewCache("Players")
    local Movement = Context.Movement
    local State = Context.State
    local Generation = Context.Generation
    local LocalPlayer = Context.LocalPlayer
    local Players = Context.Players or game:GetService("Players")

    local REFRESH = 1.5

    -- ---------------------------------------------------------------- ui

    local Header = Create("Frame", {
        Name = "PlayerHeader",
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 58),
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
        Text = "Players in this server",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Header)

    local Summary = Create("TextLabel", {
        Name = "PlayerSummary",
        Position = UDim2.fromOffset(12, 26),
        Size = UDim2.new(1, -24, 0, 14),
        BackgroundTransparency = 1,
        Text = "Loading...",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Header)

    local List = Create("ScrollingFrame", {
        Name = "PlayerList",
        Position = UDim2.fromOffset(12, 80),
        Size = UDim2.new(1, -24, 1, -92),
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

    local Rows = {}

    -- ---------------------------------------------------------------- helpers

    local function RootOf(Character)
        return Character and Character:FindFirstChild("HumanoidRootPart") or nil
    end

    local function LocalRoot()
        if Movement and Movement.GetRoot then
            local Root = Movement.GetRoot()
            if Root then
                return Root
            end
        end
        return RootOf(LocalPlayer.Character)
    end

    local function MakeRow(Index)
        local Row = Create("Frame", {
            Name = "Player_" .. Index,
            LayoutOrder = Index,
            Size = UDim2.new(1, 0, 0, 40),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
        }, List)
        AddCorner(Row, 8)

        local NameLabel = Create("TextLabel", {
            Position = UDim2.fromOffset(10, 5),
            Size = UDim2.new(1, -150, 0, 14),
            BackgroundTransparency = 1,
            Text = "",
            TextColor3 = Colors.Text,
            TextSize = 11,
            Font = Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, Row)

        local InfoLabel = Create("TextLabel", {
            Position = UDim2.fromOffset(10, 21),
            Size = UDim2.new(1, -150, 0, 12),
            BackgroundTransparency = 1,
            Text = "",
            TextColor3 = Colors.Muted,
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        local Follow = Create("TextButton", {
            Name = "Follow",
            Position = UDim2.new(1, -128, 0.5, -11),
            Size = UDim2.fromOffset(56, 22),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
            Text = "Follow",
            TextColor3 = Colors.Text,
            TextSize = 9,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = false,
        }, Row)
        AddCorner(Follow, 5)

        local Copy = Create("TextButton", {
            Name = "Copy",
            Position = UDim2.new(1, -66, 0.5, -11),
            Size = UDim2.fromOffset(56, 22),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
            Text = "Name",
            TextColor3 = Colors.Text,
            TextSize = 9,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = false,
        }, Row)
        AddCorner(Copy, 5)

        Rows[Index] = {
            Row = Row,
            NameLabel = NameLabel,
            InfoLabel = InfoLabel,
            Follow = Follow,
            Copy = Copy,
            Player = nil,
        }
        return Rows[Index]
    end

    local function SetClipboard(Text)
        if type(setclipboard) == "function" then
            pcall(setclipboard, Text)
            return true
        end
        if type(toclipboard) == "function" then
            pcall(toclipboard, Text)
            return true
        end
        return false
    end

    -- ---------------------------------------------------------------- render

    local function Render()
        local Origin = LocalRoot()
        local OriginPosition = Origin and Origin.Position or nil
        local Others = {}

        local All = Players:GetPlayers()
        for Index = 1, #All do
            local Player = All[Index]
            if Player ~= LocalPlayer then
                Others[#Others + 1] = Player
            end
        end

        local List2 = {}
        for Index = 1, #Others do
            local Player = Others[Index]
            local Character = Player.Character
            local Root = RootOf(Character)
            local Distance = nil
            if OriginPosition and Root then
                Distance = (Root.Position - OriginPosition).Magnitude
            end
            List2[#List2 + 1] = { Player = Player, Root = Root, Distance = Distance }
        end

        table.sort(List2, function(A, B)
            local AD, BD = A.Distance, B.Distance
            if AD and BD then
                return AD < BD
            end
            if AD then
                return true
            end
            if BD then
                return false
            end
            return A.Player.Name < B.Player.Name
        end)

        for Index = 1, #List2 do
            local Entry = List2[Index]
            local Row = Rows[Index] or MakeRow(Index)

            Row.Player = Entry.Player
            Row.NameLabel.Text = Entry.Player.DisplayName or Entry.Player.Name
            Row.InfoLabel.Text = Entry.Player.Name
                .. (Entry.Distance and string.format("  ·  %d studs", math.floor(Entry.Distance)) or "  ·  no character")

            Row.Row.Visible = true

            if not Row.Bound then
                Row.Bound = true

                Row.Follow.MouseButton1Click:Connect(function()
                    local Current = Rows[Index]
                    if not Current or not Current.Player then
                        return
                    end
                    local Character = Current.Player.Character
                    local TargetRoot = RootOf(Character)
                    if TargetRoot and Movement and Movement.MoveTo then
                        Movement.MoveTo(TargetRoot.Position + Vector3.new(0, 3, 3), 200, true)
                    end
                end)

                Row.Copy.MouseButton1Click:Connect(function()
                    local Current = Rows[Index]
                    if not Current or not Current.Player then
                        return
                    end
                    if SetClipboard(Current.Player.Name) then
                        Current.Copy.Text = "Copied"
                    else
                        Current.Copy.Text = "No access"
                    end
                end)
            end
        end

        for Index = #List2 + 1, #Rows do
            Rows[Index].Row.Visible = false
            Rows[Index].Player = nil
        end

        if #List2 == 0 then
            Summary.Text = "No other players here"
        else
            Summary.Text = string.format("%d other player%s", #List2, #List2 == 1 and "" or "s")
        end
    end

    local function SafeRender()
        if State.Generation ~= Generation or Page.Parent == nil or not Page.Visible then
            return
        end
        local Ok, Err = pcall(Render)
        if not Ok then
            Summary.Text = "Refresh failed: " .. tostring(Err)
        end
    end

    -- Rebuild on the events as well as the timer so leaving/joining feels
    -- instant. The guard collapses a burst of joins into one rebuild.
    local CanRebuild = Cache:Guard(0.4)

    Cache:Bind(Players.PlayerAdded, function()
        if CanRebuild() then
            SafeRender()
        end
    end)

    Cache:Bind(Players.PlayerRemoving, function()
        if CanRebuild() then
            SafeRender()
        end
    end)

    Cache:Every(REFRESH, SafeRender)
end

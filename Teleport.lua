-- Teleport.lua | Island teleport page.
-- Uses the same travel controller as Auto Farm (Movement.MoveTo), so landings
-- are noclip-protected and cancel cleanly when the character respawns.
-- Islands flagged "uncertain" are marked in the list: their coordinates are
-- single-source, so land slightly off or inside geometry.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.TeleportPage
    local Movement = Context.Movement
    local State = Context.State
    local Cache = (UI.NewCache and UI.NewCache("Teleport")) or Context.Cache
    local IslandData = Context.Islands or {}

    local HEADER_HEIGHT = 34
    local ROW_HEIGHT = 30
    local ROW_GAP = 4

    local SeaNames = { [1] = "Sea 1", [2] = "Sea 2", [3] = "Sea 3" }

    local function CurrentSea()
        if Movement and Movement.GetSeaId then
            local Sea = Movement.GetSeaId()
            if Sea then
                return Sea
            end
        end
        local ByPlace = {
            [2753915549] = 1, [85211729168715] = 1, [113741252407134] = 1, [114279672983750] = 1,
            [4442272183] = 2, [79091703265657] = 2,
            [7449423635] = 3, [100117331123089] = 3,
        }
        return ByPlace[game.PlaceId]
    end

    local Status = Create("TextLabel", {
        Name = "TeleportStatus",
        Position = UDim2.fromOffset(12, 10),
        Size = UDim2.new(1, -24, 0, 18),
        BackgroundTransparency = 1,
        Text = "Idle",
        TextColor3 = Colors.Muted,
        TextSize = 10,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Page)

    local function SetStatus(Text, IsError)
        Status.Text = Text
        Status.TextColor3 = IsError and Color3.fromRGB(220, 110, 110) or Colors.Muted
    end

    local function GetRootPosition()
        local Root = Movement and Movement.GetRoot and Movement.GetRoot()
        return Root and Root.Position or nil
    end

    local function TeleportTo(Island)
        if not Movement or not Movement.MoveTo then
            SetStatus("Movement controller unavailable", true)
            return
        end

        -- +6 studs so we land above the surface rather than inside it.
        local Target = Island.Position + Vector3.new(0, 6, 0)
        SetStatus("Travelling to " .. Island.Name .. "...")

        task.spawn(function()
            local Ok, Result = Movement.MoveTo(Target, 200, true)
            if Ok then
                SetStatus("Arrived at " .. Island.Name)
            else
                SetStatus("Teleport failed: " .. tostring(Result), true)
            end
        end)
    end

    local function BuildList()
        local Sea = CurrentSea()
        local Scroll = Create("ScrollingFrame", {
            Name = "IslandScroll",
            Position = UDim2.fromOffset(12, HEADER_HEIGHT + 4),
            Size = UDim2.new(1, -24, 1, -(HEADER_HEIGHT + 16)),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = Colors.Muted,
            Active = true,
        }, Page)

        Cache:Track(Scroll)

        Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, ROW_GAP),
        }, Scroll)

        local Card = Create("Frame", {
            Name = "SeaNotice",
            LayoutOrder = 1,
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
        }, Scroll)
        AddCorner(Card, 8)

        Create("TextLabel", {
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(1, -20, 1, 0),
            BackgroundTransparency = 1,
            Text = Sea and ("Showing " .. (SeaNames[Sea] or ("Sea " .. Sea)) .. " islands")
                or "Unknown sea: teleport list hidden",
            TextColor3 = Sea and Colors.Text or Colors.Muted,
            TextSize = 10,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Card)

        local List = IslandData[Sea] or {}
        if #List == 0 then
            return
        end

        for Index, Island in ipairs(List) do
            local Row = Create("TextButton", {
                Name = "Island_" .. Island.Name,
                LayoutOrder = Index + 1,
                Size = UDim2.new(1, 0, 0, ROW_HEIGHT + 12),
                BackgroundColor3 = Colors.Panel,
                BorderSizePixel = 0,
                Text = "",
                AutoButtonColor = false,
            }, Scroll)
            AddCorner(Row, 8)

            Create("TextLabel", {
                Position = UDim2.fromOffset(10, 4),
                Size = UDim2.new(1, -110, 0, 14),
                BackgroundTransparency = 1,
                Text = Island.Name,
                TextColor3 = Colors.Text,
                TextSize = 11,
                Font = Enum.Font.GothamSemibold,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, Row)

            Create("TextLabel", {
                Position = UDim2.fromOffset(10, 19),
                Size = UDim2.new(1, -110, 0, 12),
                BackgroundTransparency = 1,
                Text = (Island.Confidence == "uncertain" and (Island.Note or "unverified coordinates") or "verified"),
                TextColor3 = Island.Confidence == "uncertain" and Colors.Muted or Color3.fromRGB(120, 190, 140),
                TextSize = 9,
                Font = Enum.Font.Gotham,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, Row)

            local Go = Create("TextButton", {
                Name = "Go",
                Position = UDim2.new(1, -84, 0.5, -11),
                Size = UDim2.fromOffset(74, 22),
                BackgroundColor3 = Colors.PanelHover,
                BorderSizePixel = 0,
                Text = "Go",
                TextColor3 = Colors.Text,
                TextSize = 10,
                Font = Enum.Font.GothamBold,
                AutoButtonColor = false,
            }, Row)
            AddCorner(Go, 6)

            Go.MouseButton1Click:Connect(function()
                TeleportTo(Island)
            end)

            Row.MouseButton1Click:Connect(function()
                TeleportTo(Island)
            end)
        end
    end

    BuildList()

    -- Show where we are, so a bad coordinate is obvious immediately.
    task.spawn(function()
        while State.Generation == Context.Generation and Page.Parent do
            local Position = GetRootPosition()
            if Position then
                local Sea = CurrentSea()
                SetStatus(string.format("%s  |  %.0f, %.0f, %.0f",
                    SeaNames[Sea] or "Unknown sea", Position.X, Position.Y, Position.Z))
            end
            task.wait(1)
        end
    end)

    Cache:OnDestroy(function()
        if Movement and Movement.Stop then
            pcall(Movement.Stop)
        end
    end)
end

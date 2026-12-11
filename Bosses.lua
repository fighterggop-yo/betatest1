-- Bosses.lua | Boss tracker and travel.
-- Boss NPCs are ordinary enemy models in Workspace.Enemies, so detection is a
-- name match against a known boss list plus a health floor. Nothing is cached
-- across scans: the list is rebuilt each pass and the rows are pooled by index,
-- so a long session does not accumulate frames or references.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.BossesPage
    local Cache = UI.NewCache("Bosses")
    local Movement = Context.Movement
    local State = Context.State
    local Generation = Context.Generation
    local Workspace = Context.Workspace or workspace
    local LocalPlayer = Context.LocalPlayer

    local SCAN_INTERVAL = 2
    local HEALTH_FLOOR = 3000
    local MAX_ROWS = 40

    -- Name fragments that identify a boss rather than a regular mob. Matching
    -- is case-insensitive and substring-based, so "The Gorilla King" and
    -- "Gorilla King" both hit.
    local BOSS_NAMES = {
        "King Snow Ape", "Gorilla King", "Bobby", "Yeti", "Mob Leader",
        "Vice Admiral", "Saber Expert", "The Saw", "Greybeard", "Swan",
        "Karp", "Faust", "Wysper", "Thunder God", "Cursed Captain",
        "Darkbeard", "Order", "Diamond", "Jeremy", "Fajita", "Ani",
        "Warden", "Ice Admiral", "Cyborg", "Don Swan", "Dracule",
        "Mihawk", "Smoke Admiral", "Tide Keeper", "Stone", "Island Empress",
    }

    local LowerBosses = {}
    for Index = 1, #BOSS_NAMES do
        LowerBosses[Index] = string.lower(BOSS_NAMES[Index])
    end

    -- ---------------------------------------------------------------- ui

    local Header = Create("Frame", {
        Name = "BossHeader",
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
        Text = "Bosses in this server",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Header)

    local Summary = Create("TextLabel", {
        Name = "BossSummary",
        Position = UDim2.fromOffset(12, 26),
        Size = UDim2.new(1, -24, 0, 14),
        BackgroundTransparency = 1,
        Text = "Scanning...",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Header)

    local List = Create("ScrollingFrame", {
        Name = "BossList",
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

    local EmptyLabel = Create("TextLabel", {
        Name = "BossEmpty",
        LayoutOrder = 1,
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundTransparency = 1,
        Text = "No bosses visible. Boss models only appear here once they spawn in your server and replicate to you.",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, List)

    -- Rows are reused by index; only their text changes between scans.
    local Rows = {}

    local function MakeRow(Index)
        local Row = Create("TextButton", {
            Name = "Boss_" .. Index,
            LayoutOrder = Index + 1,
            Size = UDim2.new(1, 0, 0, 40),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
        }, List)
        AddCorner(Row, 8)

        local NameLabel = Create("TextLabel", {
            Position = UDim2.fromOffset(10, 5),
            Size = UDim2.new(1, -100, 0, 14),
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
            Size = UDim2.new(1, -100, 0, 12),
            BackgroundTransparency = 1,
            Text = "",
            TextColor3 = Colors.Muted,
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

        Rows[Index] = { Row = Row, Go = Go, NameLabel = NameLabel, InfoLabel = InfoLabel, Position = nil }
        return Rows[Index]
    end

    -- ---------------------------------------------------------------- scan

    local function GetRoot()
        if Movement and Movement.GetRoot then
            local Root = Movement.GetRoot()
            if Root then
                return Root
            end
        end
        local Character = LocalPlayer and LocalPlayer.Character
        return Character and Character:FindFirstChild("HumanoidRootPart") or nil
    end

    local function IsBoss(Enemy)
        local Humanoid = Enemy:FindFirstChildOfClass("Humanoid")
        if not Humanoid then
            return false
        end

        if Humanoid.MaxHealth and Humanoid.MaxHealth >= HEALTH_FLOOR then
            return true
        end

        local Name = string.lower(Enemy.Name)
        for Index = 1, #LowerBosses do
            if string.find(Name, LowerBosses[Index], 1, true) then
                return true
            end
        end

        return false
    end

    local function Scan()
        local Container = Workspace:FindFirstChild("Enemies")
        if not Container then
            return {}, 0
        end

        local Root = GetRoot()
        local Origin = Root and Root.Position or nil
        local Found = {}
        local Inspected = 0

        local Children = Container:GetChildren()
        for Index = 1, #Children do
            Inspected = Inspected + 1
            if Inspected > 20000 then
                break
            end

            local Enemy = Children[Index]
            if Enemy:IsA("Model") and IsBoss(Enemy) then
                -- Verify the class before reading .Position; a same-named
                -- Folder would otherwise throw and blank the whole boss list.
                local EnemyRoot = Enemy:FindFirstChild("HumanoidRootPart")
                if not (EnemyRoot and EnemyRoot:IsA("BasePart")) then
                    local Primary = Enemy.PrimaryPart
                    EnemyRoot = (Primary and Primary:IsA("BasePart")) and Primary or nil
                end
                if EnemyRoot then
                    local Humanoid = Enemy:FindFirstChildOfClass("Humanoid")
                    local RootPosition = EnemyRoot.Position
                    Found[#Found + 1] = {
                        Model = Enemy,
                        Name = Enemy.Name,
                        Health = Humanoid and Humanoid.Health or 0,
                        MaxHealth = Humanoid and Humanoid.MaxHealth or 0,
                        Position = RootPosition,
                        Distance = Origin and (RootPosition - Origin).Magnitude or 0,
                    }
                end
            end
        end

        table.sort(Found, function(A, B)
            return A.Distance < B.Distance
        end)

        return Found, Inspected
    end

    local function FormatNumber(Value)
        local Number = math.floor(tonumber(Value) or 0)
        local Text = tostring(Number)
        -- thousands separator without string.format's locale surprises
        local Result = Text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
        if Result:sub(1, 1) == "," then
            Result = Result:sub(2)
        end
        return Result
    end

    local function Render(Found, Inspected)
        local Count = #Found
        if Count > MAX_ROWS then
            Count = MAX_ROWS
        end

        EmptyLabel.Visible = Count == 0

        for Index = 1, Count do
            local Entry = Found[Index]
            local Row = Rows[Index] or MakeRow(Index)

            Row.NameLabel.Text = Entry.Name
            Row.InfoLabel.Text = string.format("%s / %s HP  ·  %d studs", FormatNumber(Entry.Health),
                FormatNumber(Entry.MaxHealth), math.floor(Entry.Distance))

            Row.Row.Visible = true
            Row.Position = Entry.Position

            if not Row.Bound then
                Row.Bound = true
                Row.Go.MouseButton1Click:Connect(function()
                    local Target = Rows[Index]
                    if not Target or not Target.Position then
                        return
                    end
                    if Movement and Movement.MoveTo then
                        Movement.MoveTo(Target.Position + Vector3.new(0, 4, 0), 200, true)
                    end
                end)
            end
        end

        for Index = Count + 1, #Rows do
            Rows[Index].Row.Visible = false
            Rows[Index].Position = nil
        end

        if Count == 0 then
            Summary.Text = string.format("No bosses found · %d enemies scanned", Inspected)
        else
            Summary.Text = string.format("%d boss%s · %d enemies scanned", Count, Count == 1 and "" or "es", Inspected)
        end
    end

    Cache:Every(SCAN_INTERVAL, function()
        if State.Generation ~= Generation or Page.Parent == nil or not Page.Visible then
            return
        end
        local Ok, Found, Inspected = pcall(Scan)
        if not Ok then
            Summary.Text = "Scan failed: " .. tostring(Found)
            return
        end
        Render(Found, Inspected)
    end)

    Cache:OnDestroy(function()
        for Index = 1, #Rows do
            Rows[Index].Position = nil
        end
        Cache.Clear(Rows)
    end)
end

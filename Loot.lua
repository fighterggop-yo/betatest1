-- Loot.lua | Chest and material finder.
-- Chests are named parts/models placed in the world; materials are usually
-- ProximityPrompt pickups. The scan walks Workspace once per pass and classifies
-- by name and prompt text, so it works across seas where the folder layout
-- differs. Results are pooled by index to keep the frame count flat.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.LootPage
    local Cache = UI.NewCache("Loot")
    local Movement = Context.Movement
    local State = Context.State
    local Generation = Context.Generation
    local Workspace = Context.Workspace or workspace
    local LocalPlayer = Context.LocalPlayer

    local SCAN_INTERVAL = 2.5
    -- Two-level walk means this is a runaway guard, not the normal case.
    local SCAN_BUDGET = 3000
    local MAX_ROWS = 40

    local CHEST_NAMES = { "chest", "treasure" }
    local MATERIAL_NAMES = {
        "leather", "scrap metal", "angel wings", "magma ore", "fish tail",
        "mystic droplet", "meteorite", "gunpowder", "mini tushita",
        "dark fragment", "ectoplasm", "dragon scale",
    }

    local function KeySet(List)
        local Set = {}
        for Index = 1, #List do
            Set[Index] = string.lower(List[Index])
        end
        return Set
    end

    local ChestKeys = KeySet(CHEST_NAMES)
    local MaterialKeys = KeySet(MATERIAL_NAMES)

    -- ---------------------------------------------------------------- ui

    local Header = Create("Frame", {
        Name = "LootHeader",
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
        Text = "Chests and materials",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Header)

    local Summary = Create("TextLabel", {
        Name = "LootSummary",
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
        Name = "LootList",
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
        Name = "LootEmpty",
        LayoutOrder = 1,
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundTransparency = 1,
        Text = "Nothing visible. Chests and pickups only show once they spawn near you and replicate.",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, List)

    local Rows = {}

    local function MakeRow(Index)
        local Row = Create("TextButton", {
            Name = "Loot_" .. Index,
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

        Rows[Index] = {
            Row = Row,
            Go = Go,
            NameLabel = NameLabel,
            InfoLabel = InfoLabel,
            Position = nil,
        }
        return Rows[Index]
    end

    -- ---------------------------------------------------------------- classify

    local function MatchesAny(Name, Keys)
        local Lower = string.lower(Name)
        for Index = 1, #Keys do
            if string.find(Lower, Keys[Index], 1, true) then
                return true
            end
        end
        return false
    end

    -- Shallow on purpose: FindFirstChildWhichIsA(..., TRUE) recursively walks
    -- the whole subtree, so a top-level Map folder cost a full-map walk per
    -- candidate on every scan. Real chests carry the prompt on themselves or
    -- one level down, so two levels finds them without touching the map.
    local function PromptText(Instance)
        local Prompt = Instance:FindFirstChildWhichIsA("ProximityPrompt")
        if not Prompt then
            local Class = Instance.ClassName
            if Class == "Model" or Class == "Folder" then
                local Children = Instance:GetChildren()
                for Index = 1, #Children do
                    local Found = Children[Index]:FindFirstChildWhichIsA("ProximityPrompt")
                    if Found then
                        Prompt = Found
                        break
                    end
                end
            end
        end
        if not Prompt then
            return nil
        end
        return string.lower((Prompt.ObjectText or "") .. " " .. (Prompt.ActionText or ""))
    end

    local function Classify(Instance)
        local Name = Instance.Name
        if MatchesAny(Name, ChestKeys) then
            return "Chest"
        end

        local Prompt = PromptText(Instance)
        if Prompt and (string.find(Prompt, "chest", 1, true) or string.find(Prompt, "berry", 1, true)) then
            return "Chest"
        end

        if MatchesAny(Name, MaterialKeys) then
            return "Material"
        end

        if Prompt and (string.find(Prompt, "pick", 1, true) or string.find(Prompt, "collect", 1, true)) then
            -- A prompt without a known name is still loot, but label it honestly.
            return "Pickup"
        end

        return nil
    end

    local function PositionOf(Instance)
        if Instance:IsA("BasePart") then
            return Instance.Position
        end
        local Primary = Instance:FindFirstChild("Handle") or Instance:FindFirstChild("HumanoidRootPart")
        if Primary and Primary:IsA("BasePart") then
            return Primary.Position
        end
        local Ok, Pivot = pcall(function()
            return Instance:GetPivot()
        end)
        if Ok and Pivot then
            return Pivot.Position
        end
        return nil
    end

    -- Records are reused by index so a scan produces no per-item tables.
    local Records = {}
    local RecordsUsed = 0

    local function TakeRecord()
        RecordsUsed = RecordsUsed + 1
        local Record = Records[RecordsUsed]
        if not Record then
            Record = {}
            Records[RecordsUsed] = Record
        end
        return Record
    end

    local function Scan()
        local Root = Movement and Movement.GetRoot and Movement.GetRoot()
        if not Root then
            local Character = LocalPlayer and LocalPlayer.Character
            Root = Character and Character:FindFirstChild("HumanoidRootPart") or nil
        end
        local Origin = Root and Root.Position or nil

        local Found = {}
        local Inspected = 0
        local Seen = {}
        RecordsUsed = 0

        local function Consider(Item)
            if Inspected >= SCAN_BUDGET then
                return
            end
            Inspected = Inspected + 1

            local Category = Classify(Item)
            if not Category then
                return
            end

            -- A model and its own part would both match; keep the outermost.
            local Parent = Item.Parent
            while Parent and Parent ~= Workspace do
                if Seen[Parent] then
                    return
                end
                Parent = Parent.Parent
            end

            local Position = PositionOf(Item)
            if not Position then
                return
            end

            Seen[Item] = true
            local Record = TakeRecord()
            Record.Name = Item.Name
            Record.Category = Category
            Record.Position = Position
            Record.Distance = Origin and (Position - Origin).Magnitude or 0
            Found[#Found + 1] = Record
        end

        -- Two levels only. Chests and pickups sit at the top of Workspace or
        -- inside one folder; walking every descendant copied the whole map.
        local Top = Workspace:GetChildren()
        for Index = 1, #Top do
            if Inspected >= SCAN_BUDGET then
                break
            end
            local Item = Top[Index]
            Consider(Item)
            local Class = Item.ClassName
            if Class == "Folder" or Class == "Model" then
                local Inner = Item:GetChildren()
                for Sub = 1, #Inner do
                    if Inspected >= SCAN_BUDGET then
                        break
                    end
                    Consider(Inner[Sub])
                end
            end
        end

        table.sort(Found, function(A, B)
            if A.Category ~= B.Category then
                return A.Category == "Chest"
            end
            return A.Distance < B.Distance
        end)

        return Found, Inspected
    end

    local function Render(Found, Inspected)
        local Count = #Found
        if Count > MAX_ROWS then
            Count = MAX_ROWS
        end

        EmptyLabel.Visible = Count == 0

        local Chests, Materials, Pickups = 0, 0, 0
        for Index = 1, #Found do
            local Category = Found[Index].Category
            if Category == "Chest" then
                Chests = Chests + 1
            elseif Category == "Material" then
                Materials = Materials + 1
            else
                Pickups = Pickups + 1
            end
        end

        for Index = 1, Count do
            local Entry = Found[Index]
            local Row = Rows[Index] or MakeRow(Index)

            Row.NameLabel.Text = Entry.Name
            Row.InfoLabel.Text = string.format("%s  ·  %d studs", Entry.Category, math.floor(Entry.Distance))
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

        local Parts = {}
        if Chests > 0 then
            Parts[#Parts + 1] = string.format("%d chest%s", Chests, Chests == 1 and "" or "s")
        end
        if Materials > 0 then
            Parts[#Parts + 1] = string.format("%d material%s", Materials, Materials == 1 and "" or "s")
        end
        if Pickups > 0 then
            Parts[#Parts + 1] = string.format("%d pickup%s", Pickups, Pickups == 1 and "" or "s")
        end

        if #Parts == 0 then
            Summary.Text = string.format("Nothing found · %d objects scanned", Inspected)
        else
            Summary.Text = table.concat(Parts, ", ") .. string.format(" · %d scanned", Inspected)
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
        Cache.Clear(Records)
    end)
end

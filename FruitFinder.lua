-- FruitFinder.lua | Ground fruit detection for the Fruit page.
-- Scans the client workspace for fruit models the server has replicated:
-- they appear as instances whose name is "<Kind>-<Fruit>" (e.g. "Rocket-Rocket")
-- and carry a Handle part plus a pick-up prompt.
-- Client-side only, so anything streamed out or not replicated is invisible;
-- the server decides whether a fruit can actually be picked up.

return function(Context)
    local Workspace = Context.Workspace or workspace
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.FruitPage
    local Movement = Context.Movement
    local State = Context.State
    local Cache = (UI.NewCache and UI.NewCache("FruitFinder")) or Context.Cache
    local Generation = Context.Generation

    local SCAN_INTERVAL = 1.5
    -- Candidates are one level deep now, so this is only a runaway guard.
    local SCAN_BUDGET = 600

    local STATUS_HINT = "%d fruit%s on the ground"

    local Card = Create("Frame", {
        Name = "FruitFinderCard",
        Position = UDim2.fromOffset(12, 188),
        Size = UDim2.new(1, -24, 0, 210),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(Card, 8)
    AddStroke(Card, Colors.Border, 0.35)
    Cache:Track(Card)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 9),
        Size = UDim2.new(1, -24, 0, 16),
        BackgroundTransparency = 1,
        Text = "Fruit on the ground",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Card)

    local Summary = Create("TextLabel", {
        Position = UDim2.fromOffset(12, 27),
        Size = UDim2.new(1, -24, 0, 14),
        BackgroundTransparency = 1,
        Text = "Scanning...",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Card)

    local List = Create("ScrollingFrame", {
        Position = UDim2.fromOffset(10, 46),
        Size = UDim2.new(1, -20, 1, -56),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Colors.Muted,
        Active = true,
    }, Card)
    Cache:Track(List)

    Create("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 3),
    }, List)

    local function GetRootPosition()
        local Root = Movement and Movement.GetRoot and Movement.GetRoot()
        return Root and Root.Position or nil
    end

    -- "<Kind>-<Fruit>" is the replicated spawn naming; ignore world models.
    local function FruitName(Instance)
        local Name = Instance.Name
        local Kind, Fruit = string.match(Name, "^(.-)%-(.+)$")
        if not Fruit or Fruit == "" then
            return nil
        end
        if Kind == "" then
            return nil
        end
        return Fruit, Kind
    end

    local function LooksPickable(Instance)
        if Instance:IsA("Tool") then
            return true
        end
        local Handle = Instance:FindFirstChild("Handle")
        if Handle and Handle:IsA("BasePart") then
            return true
        end
        return Instance:FindFirstChildWhichIsA("ProximityPrompt", true) ~= nil
    end

    -- Ground fruits are direct children of the Fruits folder when it exists,
    -- otherwise of Workspace. Walking Workspace:GetDescendants() copied the
    -- whole map on every pass, which is what made this page heavy on phones.
    local function CollectCandidates()
        local Fruits = Workspace:FindFirstChild("Fruits")
        if Fruits then
            return Fruits:GetChildren()
        end
        return Workspace:GetChildren()
    end

    local function Scan()
        local Found = {}
        local Seen = 0

        local Candidates = CollectCandidates()
        for Index = 1, #Candidates do
            local Object = Candidates[Index]
            Seen = Seen + 1
            if Seen > SCAN_BUDGET then
                break
            end

            local Fruit, Kind = FruitName(Object)
            if Fruit and LooksPickable(Object) then
                local OkPivot, Pivot = pcall(function()
                    return Object:GetPivot()
                end)
                if OkPivot and Pivot then
                    Found[#Found + 1] = {
                        Fruit = Fruit,
                        Kind = Kind,
                        Model = Object,
                        Position = Pivot.Position,
                    }
                end
            end
        end

        return Found, Seen
    end

    -- A signature of the current result set. Rebuilding every row on a timer
    -- created and destroyed GUI instances ten times a minute for no reason.
    local LastSignature = nil

    local function SignatureOf(Found)
        local Parts = {}
        for Index = 1, #Found do
            local Entry = Found[Index]
            Parts[Index] = Entry.Fruit .. "@" .. tostring(math.floor(Entry.Position.X))
                .. ":" .. tostring(math.floor(Entry.Position.Z))
        end
        table.sort(Parts)
        return table.concat(Parts, "|")
    end

    local function Render(Found)
        local Signature = SignatureOf(Found)
        if Signature == LastSignature then
            Summary.Text = string.format(STATUS_HINT, #Found, #Found == 1 and "" or "s")
            return
        end
        LastSignature = Signature

        for _, Child in ipairs(List:GetChildren()) do
            if Child:IsA("GuiObject") then
                Child:Destroy()
            end
        end

        local RootPosition = GetRootPosition()
        table.sort(Found, function(A, B)
            if not RootPosition then
                return A.Fruit < B.Fruit
            end
            return (A.Position - RootPosition).Magnitude < (B.Position - RootPosition).Magnitude
        end)

        Summary.Text = string.format(STATUS_HINT, #Found, #Found == 1 and "" or "s")

        if #Found == 0 then
            LastSignature = Signature
            Create("TextLabel", {
                LayoutOrder = 1,
                Size = UDim2.new(1, 0, 0, 28),
                BackgroundTransparency = 1,
                Text = "None visible. Fruits only appear here once replicated to you.",
                TextColor3 = Colors.Muted,
                TextSize = 9.5,
                Font = Enum.Font.Gotham,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, List)
            return
        end

        for Index, Entry in ipairs(Found) do
            local Row = Create("Frame", {
                LayoutOrder = Index,
                Size = UDim2.new(1, 0, 0, 30),
                BackgroundColor3 = Colors.PanelHover,
                BorderSizePixel = 0,
            }, List)
            AddCorner(Row, 7)

            local Distance = RootPosition and math.floor((Entry.Position - RootPosition).Magnitude) or 0

            Create("TextLabel", {
                Position = UDim2.fromOffset(9, 3),
                Size = UDim2.new(1, -100, 0, 14),
                BackgroundTransparency = 1,
                Text = Entry.Kind .. "  ·  " .. Entry.Fruit,
                TextColor3 = Colors.Text,
                TextSize = 10.5,
                Font = Enum.Font.GothamSemibold,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, Row)

            Create("TextLabel", {
                Position = UDim2.fromOffset(9, 16),
                Size = UDim2.new(1, -100, 0, 11),
                BackgroundTransparency = 1,
                Text = Distance .. " studs away",
                TextColor3 = Colors.Muted,
                TextSize = 9,
                Font = Enum.Font.Gotham,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, Row)

            local Go = Create("TextButton", {
                Position = UDim2.new(1, -66, 0.5, -10),
                Size = UDim2.fromOffset(58, 20),
                BackgroundColor3 = Colors.Panel,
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
                    Movement.MoveTo(Entry.Position + Vector3.new(0, 4, 0), 200, true)
                end
            end)
        end
    end

    Cache:Every(SCAN_INTERVAL, function()
        if State.Generation ~= Generation or Page.Parent == nil then
            return
        end
        -- This panel only feeds the Fruit page; no point scanning while hidden.
        if not Page.Visible then
            return
        end
        local Ok, Found = pcall(Scan)
        if Ok then
            Render(Found)
        else
            Summary.Text = "Scan failed: " .. tostring(Found)
        end
    end)

    Cache:OnDestroy(function()
        for _, Child in ipairs(List:GetChildren()) do
            if Child:IsA("GuiObject") then
                Child:Destroy()
            end
        end
    end)
end

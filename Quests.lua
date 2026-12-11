-- Quests.lua | Quest objective readout, quest-giver list, and nearest quest request.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.QuestsPage
    local Cache = UI.NewCache("Quests")
    local Movement = Context.Movement
    local State = Context.State
    local Generation = Context.Generation
    local Workspace = Context.Workspace or workspace
    local LocalPlayer = Context.LocalPlayer
    local CommF = Context.CommF

    local PlayerGui = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
    local ROWS = 8

    local Latest = {}
    local RowInfo = {}
    local LastSignature = ""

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
            return Clip(Value, 70)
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
            return Clip(table.concat(Parts, ", "), 70)
        end
        return Kind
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
        return Humanoid and Humanoid.RootPart or nil
    end

    -- ------------------------------------------------------------------ card 1

    local QuestCard = Card("QuestsObjective", 12, 126)
    Label(QuestCard, "Current quest", 10, 16, 12, Colors.Text, true)
    local QuestLabel = Label(QuestCard, "Scanning the quest frame...", 30, 84, 10)

    -- ------------------------------------------------------------------ card 2

    local GiverCard = Card("QuestsGivers", 148, 274)
    Label(GiverCard, "Closest quest givers", 10, 16, 12, Colors.Text, true)
    local GiverSummary = Label(GiverCard, "Scanning world...", 28, 14, 9)

    local List = Create("ScrollingFrame", {
        Name = "GiverList",
        Position = UDim2.fromOffset(10, 46),
        Size = UDim2.new(1, -20, 0, 220),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Colors.Muted,
        Active = true,
    }, GiverCard)
    Cache:Track(List)

    -- ------------------------------------------------------------------ card 3

    local TakeCard = Card("QuestsTake", 432, 112)
    Label(TakeCard, "Take nearest quest", 10, 16, 12, Colors.Text, true)
    Label(TakeCard, "Uses the current nearest giver. The server has to accept the request.", 28, 26, 9)
    local TakeButton = Button(TakeCard, "Take nearest quest", 12, 58, 150, 26)
    local TakeStatus = Label(TakeCard, "Idle", 92, 14, 9)

    -- ------------------------------------------------------------------ quest readout

    local function FindQuestFrame()
        if not PlayerGui then
            return nil
        end
        local Children = PlayerGui:GetChildren()
        for _, Child in ipairs(Children) do
            if string.find(string.lower(Child.Name), "quest", 1, true) then
                return Child
            end
        end
        for _, Child in ipairs(Children) do
            for _, Inner in ipairs(Child:GetChildren()) do
                if string.find(string.lower(Inner.Name), "quest", 1, true) then
                    return Inner
                end
            end
        end
        return nil
    end

    local function ReadQuestText(Frame)
        local Lines = {}
        local Seen = {}
        local Ok, Objects = pcall(function()
            return Frame:GetDescendants()
        end)
        if not Ok or type(Objects) ~= "table" then
            return Lines
        end
        for _, Object in ipairs(Objects) do
            if #Lines >= 5 then
                break
            end
            if Object:IsA("TextLabel") then
                local Text = Object.Visible and Object.Text or ""
                Text = tostring(Text):gsub("%s+", " ")
                if #Text > 1 and not Seen[Text] then
                    Seen[Text] = true
                    Lines[#Lines + 1] = Clip(Text, 68)
                end
            end
        end
        return Lines
    end

    local function RefreshQuest()
        local Frame = FindQuestFrame()
        if not Frame then
            QuestLabel.Text = "No quest frame found"
            QuestLabel.TextColor3 = Colors.Muted
            return
        end
        local Lines = ReadQuestText(Frame)
        if #Lines == 0 then
            QuestLabel.Text = "Quest frame is open but has no readable text"
            QuestLabel.TextColor3 = Colors.Muted
            return
        end
        QuestLabel.Text = table.concat(Lines, "\n")
        QuestLabel.TextColor3 = Colors.Text
    end

    -- ------------------------------------------------------------------ givers

    local function IsGiverModel(Object)
        if not Object:IsA("Model") or Object == LocalPlayer.Character then
            return false
        end
        local Lower = string.lower(Object.Name)
        return string.find(Lower, "quest", 1, true) ~= nil
            or string.find(Lower, "giver", 1, true) ~= nil
    end

    local function GiverPosition(Model)
        -- A name match does not prove the class: reading .Position off a Folder
        -- raises "Position is not a valid member of Folder", and this runs
        -- outside a pcall from the 2s scan loop.
        local Part = Model.PrimaryPart
        if not (Part and Part:IsA("BasePart")) then
            Part = nil
        end
        if not Part then
            local Named = Model:FindFirstChild("HumanoidRootPart")
                or Model:FindFirstChild("Head")
            if Named and Named:IsA("BasePart") then
                Part = Named
            end
        end
        if not Part then
            for _, Child in ipairs(Model:GetChildren()) do
                if Child:IsA("BasePart") then
                    Part = Child
                    break
                end
            end
        end
        return Part and Part.Position or nil
    end

    local function ScanGivers()
        local Root = GetRoot()
        local Origin = Root and Root.Position or Vector3.new(0, 0, 0)
        local Found = {}
        for _, Object in ipairs(Workspace:GetChildren()) do
            if IsGiverModel(Object) then
                local Position = GiverPosition(Object)
                if Position then
                    Found[#Found + 1] = {
                        Model = Object,
                        Name = Object.Name,
                        Position = Position,
                        Distance = (Position - Origin).Magnitude,
                    }
                end
            end
        end
        table.sort(Found, function(A, B)
            return A.Distance < B.Distance
        end)
        Latest = Found
        return Found
    end

    local function ClearRows()
        for Index = #RowInfo, 1, -1 do
            local Info = RowInfo[Index]
            if Info and Info.Frame then
                pcall(function()
                    Info.Frame:Destroy()
                end)
            end
            RowInfo[Index] = nil
        end
    end

    local function MoveToGiver(Entry)
        if not Entry or not Entry.Model or not Entry.Model.Parent then
            TakeStatus.Text = "That giver is gone; rescanning"
            return
        end
        if not Movement or not Movement.MoveTo then
            TakeStatus.Text = "Movement.MoveTo is unavailable"
            return
        end
        local Position = GiverPosition(Entry.Model) or Entry.Position
        local Target = Position + Vector3.new(0, 4, 0)
        TakeStatus.Text = "Moving to " .. Clip(Entry.Name, 28)
        local Ok, Moved, Err = pcall(Movement.MoveTo, Target, 200, true)
        if Ok and Moved then
            TakeStatus.Text = "Arrived at " .. Clip(Entry.Name, 28)
        else
            TakeStatus.Text = "Move failed: " .. Describe(Err)
        end
    end

    -- Names only: distances change constantly, and rebuilding rows would add a
    -- new click connection every refresh. Rows are rebuilt only when the set of
    -- givers actually changes.
    local function SignatureFor(Found)
        local Parts = {}
        local Count = math.min(#Found, ROWS)
        for Index = 1, Count do
            Parts[Index] = Found[Index].Name
        end
        return table.concat(Parts, "|")
    end

    local function BuildRow(Entry, Index)
        local Row = Create("Frame", {
            Name = "Giver" .. tostring(Index),
            Position = UDim2.fromOffset(0, (Index - 1) * 32),
            Size = UDim2.new(1, -6, 0, 28),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
        }, List)
        AddCorner(Row, 5)
        Cache:Track(Row)

        Create("TextLabel", {
            Position = UDim2.fromOffset(8, 3),
            Size = UDim2.new(1, -100, 0, 12),
            BackgroundTransparency = 1,
            Text = Clip(Entry.Name, 34),
            TextColor3 = Colors.Text,
            TextSize = 10,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, Row)

        local DistanceLabel = Create("TextLabel", {
            Position = UDim2.fromOffset(8, 15),
            Size = UDim2.new(1, -100, 0, 11),
            BackgroundTransparency = 1,
            Text = tostring(math.floor(Entry.Distance)) .. " studs away",
            TextColor3 = Colors.Muted,
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        local Go = Button(Row, "Go", 0, 3, 44, 22)
        Go.Position = UDim2.new(1, -50, 0, 3)
        Go.TextSize = 9
        Cache:Bind(Go.MouseButton1Click, function()
            MoveToGiver(Entry)
        end)
        RowInfo[#RowInfo + 1] = {
            Frame = Row,
            Name = Entry.Name,
            Distance = DistanceLabel,
        }
    end

    local function RefreshGivers()
        local Found = ScanGivers()
        local Signature = SignatureFor(Found)
        if Signature ~= LastSignature then
            LastSignature = Signature
            ClearRows()
            local Count = math.min(#Found, ROWS)
            for Index = 1, Count do
                BuildRow(Found[Index], Index)
            end
            List.CanvasSize = UDim2.new(0, 0, 0, Count * 32)
        end

        for Index = 1, #RowInfo do
            local Info = RowInfo[Index]
            local Entry = Found[Index]
            if Info.Distance and Entry and Entry.Name == Info.Name then
                Info.Distance.Text = tostring(math.floor(Entry.Distance)) .. " studs away"
            end
        end

        if #Found == 0 then
            GiverSummary.Text = "No quest or giver models in the workspace"
        else
            GiverSummary.Text = tostring(#Found) .. " found; showing closest " .. tostring(math.min(#Found, ROWS))
        end
    end

    -- ------------------------------------------------------------------ take quest

    Cache:Bind(TakeButton.MouseButton1Click, function()
        local Entry = Latest[1]
        if not Entry then
            TakeStatus.Text = "No quest giver found"
            return
        end
        -- No type(CommF.InvokeServer) probe here: Roblox raises for a member
        -- the class does not have, which would kill this click handler. The
        -- call below is already wrapped in pcall and reports the real error.
        if not CommF then
            TakeStatus.Text = "CommF is unavailable"
            return
        end

        TakeStatus.Text = "Requesting " .. Clip(Entry.Name, 26) .. "..."
        local Ok, Result = pcall(function()
            return CommF:InvokeServer("StartQuest", Entry.Name, 1)
        end)
        if Ok then
            TakeStatus.Text = "Server replied: " .. Describe(Result)
        else
            TakeStatus.Text = "Request failed: " .. Describe(Result)
        end
    end)

    -- ------------------------------------------------------------------- loops

    Cache:Every(2, function()
        if State and State.Generation and Generation and State.Generation ~= Generation then
            return
        end
        -- Hidden tab: this loop only refreshes labels, so skip the work.
        if not Page.Visible then
            return
        end
        RefreshQuest()
        RefreshGivers()
    end)

    Cache:OnDestroy(function()
        ClearRows()
        Latest = {}
        LastSignature = ""
    end)

    RefreshQuest()
    RefreshGivers()
end

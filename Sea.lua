-- Sea.lua | Sea travel page.
-- Shows which sea you are in and requests the crossing remotes.
-- "TravelDressrosa" (Sea 2) is the same remote the Sea Unlock quest finishes
-- with. "TravelZou" (Sea 3) is a best-effort name: if the game renames it the
-- request simply comes back with no effect, which is why the row is labelled.
-- Both crossings still require the in-game prerequisites (level and quests);
-- this page only asks, it cannot skip them.

return function(Context)
    local LocalPlayer = Context.LocalPlayer
    local CommF = Context.CommF
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.SeaPage
    local Movement = Context.Movement
    local State = Context.State
    local Cache = (UI.NewCache and UI.NewCache("Sea")) or Context.Cache
    local Generation = Context.Generation

    local PLACE_SEA = {
        [2753915549] = 1, [85211729168715] = 1, [113741252407134] = 1, [114279672983750] = 1,
        [4442272183] = 2, [79091703265657] = 2,
        [7449423635] = 3, [100117331123089] = 3,
    }

    local SEA_LABEL = { [1] = "First Sea", [2] = "Second Sea", [3] = "Third Sea" }

    local DESTINATIONS = {
        {
            Sea = 2,
            Title = "Second Sea",
            Remote = "TravelDressrosa",
            Requirement = "Level 700 + Ice Admiral quest completed",
            Confidence = "verified",
        },
        {
            Sea = 3,
            Title = "Third Sea",
            Remote = "TravelZou",
            Requirement = "Level 1500 + rip_indra quest completed",
            Confidence = "unconfirmed",
        },
    }

    local function CurrentSea()
        if Movement and Movement.GetSeaId then
            local Sea = Movement.GetSeaId()
            if Sea then
                return Sea
            end
        end
        return PLACE_SEA[game.PlaceId]
    end

    -- Roblox raises when you read a property an Instance does not have, so a
    -- child found by name is never trusted to be a ValueBase. Blox Fruits has
    -- retyped these folders before; guard instead of crashing.
    local function ReadNumberValue(Container, ChildName)
        local Child = Container and Container:FindFirstChild(ChildName)
        if Child and Child:IsA("ValueBase") then
            return tonumber(Child.Value)
        end
        return nil
    end

    local function GetLevel()
        local Data = LocalPlayer:FindFirstChild("Data")
        return ReadNumberValue(Data, "Level")
    end

    -- ---------------------------------------------------------------- summary

    local Summary = Create("Frame", {
        Name = "SeaSummaryCard",
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 78),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(Summary, 8)
    AddStroke(Summary, Colors.Border, 0.35)
    Cache:Track(Summary)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 9),
        Size = UDim2.new(1, -24, 0, 18),
        BackgroundTransparency = 1,
        Text = "Current sea",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Summary)

    local SeaLabel = Create("TextLabel", {
        Position = UDim2.fromOffset(12, 30),
        Size = UDim2.new(1, -24, 0, 20),
        BackgroundTransparency = 1,
        Text = "Detecting...",
        TextColor3 = Colors.Text,
        TextSize = 16,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Summary)

    local MetaLabel = Create("TextLabel", {
        Position = UDim2.fromOffset(12, 52),
        Size = UDim2.new(1, -24, 0, 14),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Summary)

    -- ---------------------------------------------------------------- travel

    local TravelCard = Create("Frame", {
        Name = "SeaTravelCard",
        Position = UDim2.fromOffset(12, 98),
        Size = UDim2.new(1, -24, 0, 176),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(TravelCard, 8)
    AddStroke(TravelCard, Colors.Border, 0.35)
    Cache:Track(TravelCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 9),
        Size = UDim2.new(1, -24, 0, 16),
        BackgroundTransparency = 1,
        Text = "Travel",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, TravelCard)

    local Status = Create("TextLabel", {
        Name = "SeaStatus",
        Position = UDim2.fromOffset(12, 150),
        Size = UDim2.new(1, -24, 0, 16),
        BackgroundTransparency = 1,
        Text = "Idle",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, TravelCard)

    local function SetStatus(Text, IsError)
        Status.Text = Text
        Status.TextColor3 = IsError and Color3.fromRGB(220, 110, 110) or Colors.Muted
    end

    local Traveling = false

    local function Travel(Destination)
        if Traveling then
            return
        end
        if not CommF then
            SetStatus("CommF_ remote unavailable", true)
            return
        end

        Traveling = true
        SetStatus("Requesting " .. Destination.Title .. "...")

        task.spawn(function()
            local Ok, Result = pcall(function()
                return CommF:InvokeServer(Destination.Remote)
            end)

            Traveling = false

            if not Ok then
                SetStatus("Request failed: " .. tostring(Result), true)
                return
            end

            SetStatus("Request sent. If nothing happens, the in-game requirement is not met.")
        end)
    end

    local TravelRows = {}

    for Index, Destination in ipairs(DESTINATIONS) do
        local Row = Create("Frame", {
            Name = "Travel_" .. Destination.Remote,
            Position = UDim2.fromOffset(10, 28 + (Index - 1) * 60),
            Size = UDim2.new(1, -20, 0, 54),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
        }, TravelCard)
        AddCorner(Row, 7)

        Create("TextLabel", {
            Position = UDim2.fromOffset(10, 5),
            Size = UDim2.new(1, -104, 0, 14),
            BackgroundTransparency = 1,
            Text = Destination.Title,
            TextColor3 = Colors.Text,
            TextSize = 11,
            Font = Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        Create("TextLabel", {
            Position = UDim2.fromOffset(10, 21),
            Size = UDim2.new(1, -104, 0, 12),
            BackgroundTransparency = 1,
            Text = Destination.Requirement,
            TextColor3 = Colors.Muted,
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        Create("TextLabel", {
            Position = UDim2.fromOffset(10, 35),
            Size = UDim2.new(1, -104, 0, 12),
            BackgroundTransparency = 1,
            Text = Destination.Confidence == "verified" and "remote confirmed" or "remote name unconfirmed",
            TextColor3 = Destination.Confidence == "verified"
                and Color3.fromRGB(120, 190, 140)
                or Color3.fromRGB(190, 165, 120),
            TextSize = 8.5,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        local Go = Create("TextButton", {
            Name = "Go",
            Position = UDim2.new(1, -88, 0.5, -12),
            Size = UDim2.fromOffset(78, 24),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
            Text = "Travel",
            TextColor3 = Colors.Text,
            TextSize = 10,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = false,
        }, Row)
        AddCorner(Go, 6)

        Go.MouseButton1Click:Connect(function()
            Travel(Destination)
        end)

        TravelRows[Destination.Sea] = { Row = Row, Button = Go }
    end

    -- ---------------------------------------------------------------- refresh

    local function Refresh()
        local Sea = CurrentSea()
        local Level = GetLevel()

        SeaLabel.Text = Sea and (SEA_LABEL[Sea] or ("Sea " .. Sea)) or "Unknown place"

        local Parts = {}
        if Level then
            Parts[#Parts + 1] = "Level " .. Level
        end
        if Sea then
            local Root = Movement and Movement.GetRoot and Movement.GetRoot()
            local Position = Root and Root.Position
            if Position then
                Parts[#Parts + 1] = string.format("position %.0f, %.0f, %.0f",
                    Position.X, Position.Y, Position.Z)
            end
        else
            Parts[#Parts + 1] = "unrecognised place id " .. tostring(game.PlaceId)
        end
        MetaLabel.Text = table.concat(Parts, "  |  ")

        for DestinationSea, Row in pairs(TravelRows) do
            local IsHere = Sea == DestinationSea
            Row.Button.Text = IsHere and "You are here" or "Travel"
            Row.Button.Active = not IsHere
            Row.Button.TextColor3 = IsHere and Colors.Muted or Colors.Text
            Row.Button.BackgroundTransparency = IsHere and 0.5 or 0
        end
    end

    Refresh()

    task.spawn(function()
        while State.Generation == Generation and Page.Parent do
            local Ok = pcall(Refresh)
            if not Ok then
                break
            end
            task.wait(1)
        end
    end)

    Cache:OnDestroy(function()
        Traveling = false
    end)
end

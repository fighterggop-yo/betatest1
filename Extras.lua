-- Extras.lua | Codes, session report and settings shortcuts.
-- The code redeem remote is unconfirmed, so the button reports exactly what
-- came back instead of claiming success. The session report is read from what
-- the client can already see.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.ExtrasPage
    local Cache = UI.NewCache("Extras")
    local State = Context.State
    local Generation = Context.Generation
    local LocalPlayer = Context.LocalPlayer
    local CommF = Context.CommF

    local StartedAt = os.clock()

    -- ---------------------------------------------------------------- codes

    local CodeCard = Create("Frame", {
        Name = "CodeCard",
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 104),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(CodeCard, 8)
    AddStroke(CodeCard, Colors.Border, 0.35)
    Cache:Track(CodeCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 9),
        Size = UDim2.new(1, -24, 0, 15),
        BackgroundTransparency = 1,
        Text = "Redeem code",
        TextColor3 = Colors.Text,
        TextSize = 11.5,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, CodeCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 25),
        Size = UDim2.new(1, -24, 0, 13),
        BackgroundTransparency = 1,
        Text = "Sends the code to the game · the server decides if it is valid",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, CodeCard)

    local CodeBox = Create("TextBox", {
        Name = "CodeBox",
        Position = UDim2.fromOffset(12, 44),
        Size = UDim2.new(1, -110, 0, 26),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "",
        PlaceholderText = "code",
        PlaceholderColor3 = Colors.Muted,
        TextColor3 = Colors.Text,
        TextSize = 10,
        Font = Enum.Font.Gotham,
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, CodeCard)
    AddCorner(CodeBox, 6)
    Cache:Track(CodeBox)

    local RedeemButton = Create("TextButton", {
        Name = "Redeem",
        Position = UDim2.new(1, -90, 0, 44),
        Size = UDim2.fromOffset(78, 26),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "Redeem",
        TextColor3 = Colors.Text,
        TextSize = 9.5,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
    }, CodeCard)
    AddCorner(RedeemButton, 6)
    Cache:Track(RedeemButton)

    local CodeStatus = Create("TextLabel", {
        Name = "CodeStatus",
        Position = UDim2.fromOffset(12, 76),
        Size = UDim2.new(1, -24, 0, 13),
        BackgroundTransparency = 1,
        Text = "idle",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, CodeCard)

    local Redeeming = false

    Cache:Bind(RedeemButton.MouseButton1Click, function()
        if Redeeming then
            return
        end

        local Text = CodeBox.Text
        if type(Text) ~= "string" then
            return
        end
        Text = string.gsub(Text, "^%s*(.-)%s*$", "%1")
        if Text == "" then
            CodeStatus.Text = "Type a code first"
            return
        end
        if not CommF then
            CodeStatus.Text = "CommF_ remote unavailable"
            return
        end

        Redeeming = true
        CodeStatus.Text = "Sending " .. Text .. "..."

        local Ok, Result = pcall(function()
            return CommF:InvokeServer("Redeem", Text)
        end)

        Redeeming = false

        if not Ok then
            CodeStatus.Text = "Request failed: " .. tostring(Result)
            CodeStatus.TextColor3 = Color3.fromRGB(220, 110, 110)
            return
        end

        CodeStatus.Text = "Server replied: " .. tostring(Result)
        CodeStatus.TextColor3 = Colors.Muted
    end)

    -- ---------------------------------------------------------------- report

    local ReportCard = Create("Frame", {
        Name = "ReportCard",
        Position = UDim2.fromOffset(12, 126),
        Size = UDim2.new(1, -24, 0, 150),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(ReportCard, 8)
    AddStroke(ReportCard, Colors.Border, 0.35)
    Cache:Track(ReportCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 9),
        Size = UDim2.new(1, -24, 0, 15),
        BackgroundTransparency = 1,
        Text = "Session report",
        TextColor3 = Colors.Text,
        TextSize = 11.5,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, ReportCard)

    local function MakeField(Index, Title)
        local Y = 32 + (Index - 1) * 22

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, Y),
            Size = UDim2.fromOffset(96, 13),
            BackgroundTransparency = 1,
            Text = Title,
            TextColor3 = Colors.Muted,
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, ReportCard)

        return Create("TextLabel", {
            Position = UDim2.fromOffset(112, Y),
            Size = UDim2.new(1, -124, 0, 13),
            BackgroundTransparency = 1,
            Text = "-",
            TextColor3 = Colors.Text,
            TextSize = 9,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, ReportCard)
    end

    local UptimeLabel = MakeField(1, "Uptime")
    local LevelLabel = MakeField(2, "Level")
    local SeaLabel = MakeField(3, "Sea")
    local FruitLabel = MakeField(4, "Fruits held")
    local BuildLabel = MakeField(5, "Build")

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

    local function ReadLevel()
        local Data = LocalPlayer and LocalPlayer:FindFirstChild("Data")
        return ReadNumberValue(Data, "Level")
    end

    local function SeaOfPlace(PlaceId)
        local ByPlace = {
            [2753915549] = "First Sea", [85211729168715] = "First Sea",
            [113741252407134] = "First Sea", [114279672983750] = "First Sea",
            [4442272183] = "Second Sea", [79091703265657] = "Second Sea",
            [7449423635] = "Third Sea", [100117331123089] = "Third Sea",
        }
        return ByPlace[PlaceId] or ("Unknown (" .. tostring(PlaceId) .. ")")
    end

    -- Fruit tools live in the backpack once owned; count them by name.
    local function CountFruits()
        local Count = 0
        local Character = LocalPlayer and LocalPlayer.Character
        local Containers = {}

        local Backpack = LocalPlayer and LocalPlayer:FindFirstChild("Backpack")
        if Backpack then
            Containers[#Containers + 1] = Backpack
        end
        if Character then
            Containers[#Containers + 1] = Character
        end

        for Index = 1, #Containers do
            local Items = Containers[Index]:GetChildren()
            for Sub = 1, #Items do
                local Item = Items[Sub]
                if Item.ClassName == "Tool" and string.find(Item.Name, "%-") then
                    Count = Count + 1
                end
            end
        end

        return Count
    end

    local function FormatUptime(Seconds)
        local Total = math.floor(Seconds)
        local Minutes = math.floor(Total / 60)
        local Hours = math.floor(Minutes / 60)
        if Hours > 0 then
            return string.format("%dh %dm", Hours, Minutes % 60)
        end
        return string.format("%dm %ds", Minutes, Total % 60)
    end

    Cache:Every(2, function()
        if State.Generation ~= Generation or Page.Parent == nil or not Page.Visible then
            return
        end

        pcall(function()
            UptimeLabel.Text = FormatUptime(os.clock() - StartedAt)

            local Level = ReadLevel()
            LevelLabel.Text = Level and tostring(Level) or "unknown"

            SeaLabel.Text = SeaOfPlace(game.PlaceId)
            FruitLabel.Text = tostring(CountFruits())
            BuildLabel.Text = tostring(Context.Brand and Context.Brand.Build or "dev")
        end)
    end)

    -- ---------------------------------------------------------------- settings

    local SaveCard = Create("Frame", {
        Name = "SaveCard",
        Position = UDim2.fromOffset(12, 286),
        Size = UDim2.new(1, -24, 0, 66),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(SaveCard, 8)
    AddStroke(SaveCard, Colors.Border, 0.35)
    Cache:Track(SaveCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 9),
        Size = UDim2.new(1, -110, 0, 15),
        BackgroundTransparency = 1,
        Text = "Save settings",
        TextColor3 = Colors.Text,
        TextSize = 11.5,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, SaveCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 26),
        Size = UDim2.new(1, -110, 0, 13),
        BackgroundTransparency = 1,
        Text = "Writes the current values to the settings file",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, SaveCard)

    local SaveStatus = Create("TextLabel", {
        Name = "SaveStatus",
        Position = UDim2.fromOffset(12, 44),
        Size = UDim2.new(1, -110, 0, 13),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, SaveCard)

    local SaveButton = Create("TextButton", {
        Name = "Save",
        Position = UDim2.new(1, -90, 0, 20),
        Size = UDim2.fromOffset(78, 26),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "Save now",
        TextColor3 = Colors.Text,
        TextSize = 9.5,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
    }, SaveCard)
    AddCorner(SaveButton, 6)
    Cache:Track(SaveButton)

    Cache:Bind(SaveButton.MouseButton1Click, function()
        local Saver = Context.SaveSettings
        if type(Saver) ~= "function" then
            SaveStatus.Text = "No settings handler wired"
            return
        end
        local Ok = pcall(Saver)
        SaveStatus.Text = Ok and "Saved" or "Save failed"
    end)
end

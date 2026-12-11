-- Blox Fruits | Farm Settings

return function(Context)
    local Config = Context.Config
    local SaveSettings = Context.SaveSettings

    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.SettingsPage

    local WeaponOptions = {
        { Label = "Melee", Value = "Melee" },
        { Label = "Sword", Value = "Sword" },
        { Label = "Gun", Value = "Gun" },
        { Label = "Blox Fruit", Value = "Blox Fruit" },
    }

    local WeaponCard = Create("Frame", {
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 62),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(WeaponCard, 6)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 7),
        Size = UDim2.new(1, -174, 0, 20),
        BackgroundTransparency = 1,
        Text = "Farm weapon",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, WeaponCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 31),
        Size = UDim2.new(1, -174, 0, 17),
        BackgroundTransparency = 1,
        Text = "Tool category to equip",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, WeaponCard)

    local WeaponButton = Create("TextButton", {
        Position = UDim2.new(1, -154, 0.5, -15),
        Size = UDim2.fromOffset(142, 30),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = Config.FarmWeapon or "Melee",
        TextColor3 = Colors.Text,
        TextSize = 10,
        Font = Enum.Font.GothamSemibold,
        AutoButtonColor = true,
    }, WeaponCard)
    AddCorner(WeaponButton, 5)
    AddStroke(WeaponButton, Colors.Border, 0.2)

    local DropdownPopup = nil

    local function CloseDropdown()
        if DropdownPopup then
            DropdownPopup:Destroy()
            DropdownPopup = nil
        end
    end

    local function OpenDropdown()
        if DropdownPopup then
            CloseDropdown()
            return
        end

        DropdownPopup = Create("Frame", {
            Position = UDim2.new(1, -154, 0, 66),
            Size = UDim2.fromOffset(142, #WeaponOptions * 30 + 8),
            BackgroundColor3 = Colors.Background,
            BorderSizePixel = 0,
            ZIndex = 20,
        }, Page)
        AddCorner(DropdownPopup, 6)
        AddStroke(DropdownPopup, Colors.Border, 0)

        for Index, Option in ipairs(WeaponOptions) do
            local IsSelected = Config.FarmWeapon == Option.Value
            local OptionButton = Create("TextButton", {
                Position = UDim2.fromOffset(4, 4 + (Index - 1) * 30),
                Size = UDim2.new(1, -8, 0, 26),
                BackgroundColor3 = IsSelected and Colors.PanelHover or Colors.Panel,
                BorderSizePixel = 0,
                Text = Option.Label,
                TextColor3 = Colors.Text,
                TextSize = 10,
                Font = Enum.Font.GothamMedium,
                AutoButtonColor = true,
                ZIndex = 21,
            }, DropdownPopup)
            AddCorner(OptionButton, 4)

            OptionButton.MouseButton1Click:Connect(function()
                Config.FarmWeapon = Option.Value
                WeaponButton.Text = Option.Label

                if type(SaveSettings) == "function" then
                    SaveSettings()
                end

                CloseDropdown()
            end)
        end
    end

    WeaponButton.MouseButton1Click:Connect(OpenDropdown)

    local DistanceCard = Create("Frame", {
        Position = UDim2.fromOffset(12, 84),
        Size = UDim2.new(1, -24, 0, 62),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(DistanceCard, 6)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 7),
        Size = UDim2.new(1, -100, 0, 20),
        BackgroundTransparency = 1,
        Text = "Bring distance",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, DistanceCard)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 31),
        Size = UDim2.new(1, -100, 0, 17),
        BackgroundTransparency = 1,
        Text = "Each NPC's spawn sphere radius",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, DistanceCard)

    local DistanceInput = Create("TextBox", {
        Position = UDim2.new(1, -78, 0.5, -15),
        Size = UDim2.fromOffset(64, 30),
        BackgroundColor3 = Colors.Background,
        BorderSizePixel = 0,
        Text = tostring(Config.FarmBringDistance or 200),
        PlaceholderText = "200",
        ClearTextOnFocus = false,
        TextColor3 = Colors.Text,
        PlaceholderColor3 = Colors.Muted,
        TextSize = 11,
        Font = Enum.Font.GothamSemibold,
    }, DistanceCard)
    AddCorner(DistanceInput, 5)
    AddStroke(DistanceInput, Colors.Border, 0.2)

    DistanceInput.FocusLost:Connect(function()
        local Value = tonumber(DistanceInput.Text)
        if not Value then
            DistanceInput.Text = tostring(Config.FarmBringDistance or 200)
            return
        end

        Value = math.clamp(math.floor(Value / 10 + 0.5) * 10, 30, 1000)
        Config.FarmBringDistance = Value
        DistanceInput.Text = tostring(Value)

        if type(SaveSettings) == "function" then
            SaveSettings()
        end
    end)

end

return function(Context)
    local Config = Context.Config
    local State = Context.State
    local Generation = Context.Generation
    local LocalPlayer = Context.LocalPlayer
    local CommF = Context.CommF
    local StatOptions = Context.StatOptions
    local StatLabels = Context.StatLabels
    local SaveSettings = Context.SaveSettings

    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.MiscPage

    local AutoStatCard = Create("Frame", {
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 58),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(AutoStatCard, 6)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 7),
        Size = UDim2.new(1, -100, 0, 22),
        BackgroundTransparency = 1,
        Text = "Auto Stat",
        TextColor3 = Colors.Text,
        TextSize = 13,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, AutoStatCard)

    local AutoStatInfoLabel = Create("TextLabel", {
        Position = UDim2.fromOffset(12, 29),
        Size = UDim2.new(1, -100, 0, 18),
        BackgroundTransparency = 1,
        Text = "WAITING...",
        TextColor3 = Colors.Muted,
        TextSize = 10,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, AutoStatCard)

    local AutoStatToggleButton = Create("TextButton", {
        Position = UDim2.new(1, -72, 0.5, -14),
        Size = UDim2.fromOffset(60, 28),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "OFF",
        TextColor3 = Colors.Muted,
        TextSize = 11,
        Font = Enum.Font.GothamSemibold,
        AutoButtonColor = true,
    }, AutoStatCard)
    AddCorner(AutoStatToggleButton, 5)

    local AmountCard = Create("Frame", {
        Position = UDim2.fromOffset(12, 82),
        Size = UDim2.new(1, -24, 0, 58),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(AmountCard, 6)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -100, 1, 0),
        BackgroundTransparency = 1,
        Text = "POINTS / BATCH",
        TextColor3 = Colors.Text,
        TextSize = 11,
        Font = Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, AmountCard)

    local AmountInput = Create("TextBox", {
        Position = UDim2.new(1, -78, 0.5, -16),
        Size = UDim2.fromOffset(64, 32),
        BackgroundColor3 = Colors.Background,
        BorderSizePixel = 0,
        Text = tostring(Config.AutoStatAmount),
        PlaceholderText = "1",
        ClearTextOnFocus = false,
        TextColor3 = Colors.Text,
        PlaceholderColor3 = Colors.Muted,
        TextSize = 12,
        Font = Enum.Font.GothamSemibold,
    }, AmountCard)
    AddCorner(AmountInput, 5)
    AddStroke(AmountInput, Colors.Border, 0.2)

    AmountInput.FocusLost:Connect(function()
        local Value = tonumber(AmountInput.Text)
        if not Value then
            AmountInput.Text = tostring(Config.AutoStatAmount)
            return
        end

        local PreviousValue = Config.AutoStatAmount
        Config.AutoStatAmount = math.clamp(math.floor(Value), 1, 1000)
        AmountInput.Text = tostring(Config.AutoStatAmount)

        if Config.AutoStatAmount ~= PreviousValue and type(SaveSettings) == "function" then
            SaveSettings()
        end
    end)

    local PriorityButtons = {}
    local DropdownPopup = nil
    local OpenMenuIndex = nil
    local OpenPriorityMenu

    local function RefreshPriorityLabels()
        for Index, Button in ipairs(PriorityButtons) do
            local Value = Config.AutoStatPriority[Index]
            Button.Text = Value == "None" and "None" or StatLabels[Value] or "None"
        end
    end

    local function IsPriorityUsedElsewhere(Value, CurrentIndex)
        if Value == "None" then
            return false
        end

        for Index = 1, 3 do
            if Index ~= CurrentIndex and Config.AutoStatPriority[Index] == Value then
                return true
            end
        end

        return false
    end

    for Index = 1, 3 do
        local Row = Create("Frame", {
            Position = UDim2.fromOffset(12, 152 + (Index - 1) * 50),
            Size = UDim2.new(1, -24, 0, 42),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
        }, Page)
        AddCorner(Row, 6)

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, 0),
            Size = UDim2.new(1, -170, 1, 0),
            BackgroundTransparency = 1,
            Text = "PRIORITY " .. tostring(Index),
            TextColor3 = Colors.Text,
            TextSize = 11,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        local PriorityButton = Create("TextButton", {
            Position = UDim2.new(1, -174, 0.5, -14),
            Size = UDim2.fromOffset(162, 28),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
            Text = "",
            TextColor3 = Colors.Text,
            TextSize = 11,
            Font = Enum.Font.GothamSemibold,
            AutoButtonColor = true,
        }, Row)
        AddCorner(PriorityButton, 5)

        PriorityButtons[Index] = PriorityButton
        PriorityButton.MouseButton1Click:Connect(function()
            if OpenPriorityMenu then
                OpenPriorityMenu(Index)
            end
        end)
    end

    RefreshPriorityLabels()

    OpenPriorityMenu = function(Index)
        if DropdownPopup then
            DropdownPopup:Destroy()
            DropdownPopup = nil
            if OpenMenuIndex == Index then
                OpenMenuIndex = nil
                return
            end
        end

        OpenMenuIndex = Index

        local RowY = 152 + (Index - 1) * 50
        local PopupY = RowY + 46
        local PopupHeight = 100
        if PopupY + PopupHeight > 312 then
            PopupY = math.max(4, RowY - PopupHeight - 4)
        end

        DropdownPopup = Create("Frame", {
            Position = UDim2.fromOffset(120, PopupY),
            Size = UDim2.fromOffset(196, PopupHeight),
            BackgroundColor3 = Colors.Background,
            BorderSizePixel = 0,
            ZIndex = 20,
        }, Page)
        AddCorner(DropdownPopup, 6)
        AddStroke(DropdownPopup, Colors.Border, 0)

        for OptionIndex, Option in ipairs(StatOptions) do
            local OptionValue = Option.Value
            local Column = (OptionIndex - 1) % 2
            local RowIndex = math.floor((OptionIndex - 1) / 2)
            local IsUsed = IsPriorityUsedElsewhere(OptionValue, Index)

            local OptionButton = Create("TextButton", {
                Position = UDim2.fromOffset(5 + Column * 96, 5 + RowIndex * 30),
                Size = UDim2.fromOffset(91, 26),
                BackgroundColor3 = IsUsed and Colors.Panel or Colors.PanelHover,
                BorderSizePixel = 0,
                Text = Option.Label,
                TextColor3 = IsUsed and Colors.Muted or Colors.Text,
                TextSize = 10,
                Font = Enum.Font.GothamMedium,
                AutoButtonColor = not IsUsed,
                Active = not IsUsed,
                Selectable = not IsUsed,
                ZIndex = 21,
            }, DropdownPopup)
            AddCorner(OptionButton, 4)

            OptionButton.MouseButton1Click:Connect(function()
                if IsUsed then
                    return
                end

                Config.AutoStatPriority[Index] = OptionValue
                RefreshPriorityLabels()

                if type(SaveSettings) == "function" then
                    SaveSettings()
                end

                if DropdownPopup then
                    DropdownPopup:Destroy()
                    DropdownPopup = nil
                end
                OpenMenuIndex = nil
            end)
        end
    end

    local function RefreshAutoStatToggle()
        if Config.AutoStatEnabled then
            AutoStatToggleButton.Text = "ON"
            AutoStatToggleButton.TextColor3 = Colors.Text
            AutoStatToggleButton.BackgroundColor3 = Color3.fromRGB(70, 73, 80)
        else
            AutoStatToggleButton.Text = "OFF"
            AutoStatToggleButton.TextColor3 = Colors.Muted
            AutoStatToggleButton.BackgroundColor3 = Colors.PanelHover
        end
    end

    AutoStatToggleButton.MouseButton1Click:Connect(function()
        Config.AutoStatEnabled = not Config.AutoStatEnabled
        RefreshAutoStatToggle()
        AutoStatInfoLabel.Text = Config.AutoStatEnabled and "WAITING..." or "OFF"
    end)

    RefreshAutoStatToggle()

    local function GetAvailableStatPoints()
        local Data = LocalPlayer:FindFirstChild("Data")
        local Points = Data and Data:FindFirstChild("Points")
        if not Points or not (Points:IsA("IntValue") or Points:IsA("NumberValue")) then
            return nil
        end

        local Value = tonumber(Points.Value)
        if not Value then
            return nil
        end

        return math.max(0, math.floor(Value))
    end

    local function TryAddStat(Stat, BatchAmount)
        local function SendAmount(Amount)
            local Before = GetAvailableStatPoints()
            if Before == nil or Before <= 0 then
                return false, nil, 0
            end

            local RequestAmount = math.min(Amount, Before)
            local Success, ErrorMessage = pcall(function()
                Context.CommF:InvokeServer("AddPoint", Stat, RequestAmount)
            end)

            if not Success then
                return false, ErrorMessage, 0
            end

            task.wait(0.35)

            local After = GetAvailableStatPoints()
            if After ~= nil and After < Before then
                return true, nil, Before - After
            end

            return false, nil, 0
        end

        local Available = GetAvailableStatPoints()
        if Available == nil or Available <= 0 then
            return false, nil, 0
        end

        local Progress, ErrorMessage, Added = SendAmount(math.min(BatchAmount, Available))
        if Progress or ErrorMessage or BatchAmount <= 1 then
            return Progress, ErrorMessage, Added
        end

        local Remaining = GetAvailableStatPoints()
        if Remaining == nil or Remaining <= 0 then
            return false, nil, 0
        end

        return SendAmount(1)
    end

    task.spawn(function()
        while State.Generation == Generation and UI.ScreenGui.Parent do
            if not Config.AutoStatEnabled then
                local Available = GetAvailableStatPoints()
                AutoStatInfoLabel.Text = Available == nil
                    and "WAITING..."
                    or string.format("%d POINTS", Available)
                task.wait(0.5)
                continue
            end

            local Available = GetAvailableStatPoints()
            if Available == nil then
                AutoStatInfoLabel.Text = "WAITING..."
                task.wait(0.5)
                continue
            end

            if Available <= 0 then
                AutoStatInfoLabel.Text = "NO POINTS"
                task.wait(1)
                continue
            end

            local MadeProgress = false
            local HadError = nil
            local BatchAmount = math.clamp(math.floor(tonumber(Config.AutoStatAmount) or 1), 1, 1000)

            for Index = 1, 3 do
                if not Config.AutoStatEnabled then
                    break
                end

                local Stat = Config.AutoStatPriority[Index]
                if Stat and Stat ~= "None" then
                    local Progress, ErrorMessage, Added = TryAddStat(Stat, BatchAmount)
                    if ErrorMessage then
                        HadError = ErrorMessage
                        break
                    end

                    if Progress then
                        MadeProgress = true
                        AutoStatInfoLabel.Text = string.format(
                            "%s +%d",
                            StatLabels[Stat] or Stat,
                            Added
                        )
                        break
                    end
                end

                local Remaining = GetAvailableStatPoints()
                if Remaining == nil or Remaining <= 0 then
                    break
                end
            end

            if HadError then
                AutoStatInfoLabel.Text = "FAILED"
                warn(Context.Brand.Tag .. " AddPoint failed: " .. tostring(HadError))
                task.wait(1)
            elseif not MadeProgress then
                local Remaining = GetAvailableStatPoints()
                AutoStatInfoLabel.Text = Remaining == nil and "WAITING..." or "NO CHANGE"
                task.wait(1)
            else
                -- 5 Hz is plenty: each step is one remote call, and the server
                -- will not accept stat points faster than this anyway.
                task.wait(0.2)
            end
        end
    end)
end

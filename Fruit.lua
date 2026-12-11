-- Blox Fruits | Zioles Random Fruit Gacha
-- Uses the observed RF/GachaNetworkRF payloads and respects the normal 2-hour roll interval.

return function(Context)
    local LocalPlayer = Context.LocalPlayer
    local ReplicatedStorage = Context.ReplicatedStorage or game:GetService("ReplicatedStorage")
    local State = Context.State
    local Generation = Context.Generation

    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.FruitPage

    local GACHA_COOLDOWN = 2 * 60 * 60
    local RETRY_COOLDOWN = 60
    local AutoRandomEnabled = false
    local WorkerToken = 0
    local NextRollAt = 0
    local IsRequesting = false

    local Card = Create("Frame", {
        Name = "ZiolesGachaCard",
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 164),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(Card, 6)
    AddStroke(Card, Colors.Border, 0.35)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 9),
        Size = UDim2.new(1, -24, 0, 20),
        BackgroundTransparency = 1,
        Text = "Zioles Random Fruit",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamSemibold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Card)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 31),
        Size = UDim2.new(1, -24, 0, 18),
        BackgroundTransparency = 1,
        Text = "Level 50+  |  Costs Beli  |  2-hour server cooldown",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Card)

    local RollButton = Create("TextButton", {
        Name = "RollOnce",
        Position = UDim2.fromOffset(12, 61),
        Size = UDim2.fromOffset(132, 32),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "Random once",
        TextColor3 = Colors.Text,
        TextSize = 10,
        Font = Enum.Font.GothamSemibold,
        AutoButtonColor = true,
    }, Card)
    AddCorner(RollButton, 5)
    AddStroke(RollButton, Colors.Border, 0.3)

    local AutoButton = Create("TextButton", {
        Name = "AutoRandomFruit",
        Position = UDim2.new(1, -142, 0, 61),
        Size = UDim2.fromOffset(130, 32),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "Auto: OFF",
        TextColor3 = Colors.Muted,
        TextSize = 10,
        Font = Enum.Font.GothamSemibold,
        AutoButtonColor = true,
    }, Card)
    AddCorner(AutoButton, 5)
    AddStroke(AutoButton, Colors.Border, 0.3)

    local StatusLabel = Create("TextLabel", {
        Name = "GachaStatus",
        Position = UDim2.fromOffset(12, 104),
        Size = UDim2.new(1, -24, 0, 48),
        BackgroundTransparency = 1,
        Text = "Ready. Auto Random is OFF.",
        TextColor3 = Colors.Muted,
        TextSize = 9,
        Font = Enum.Font.Gotham,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
    }, Card)

    local function SetStatus(Message)
        if StatusLabel and StatusLabel.Parent then
            StatusLabel.Text = tostring(Message)
        end
    end

    local function RefreshAutoButton()
        local Enabled = AutoRandomEnabled
        AutoButton.Text = Enabled and "Auto: ON" or "Auto: OFF"
        AutoButton.TextColor3 = Enabled and Colors.Text or Colors.Muted
        AutoButton.BackgroundColor3 = Enabled
            and Color3.fromRGB(70, 73, 80)
            or Colors.PanelHover
    end

    local function FormatRemaining(Seconds)
        Seconds = math.max(0, math.floor(Seconds))
        local Hours = math.floor(Seconds / 3600)
        local Minutes = math.floor((Seconds % 3600) / 60)
        local Remainder = Seconds % 60
        return string.format("%02d:%02d:%02d", Hours, Minutes, Remainder)
    end

    local function SummarizeResult(Value)
        if Value == nil then return "nil" end
        if type(Value) == "string" or type(Value) == "number" or type(Value) == "boolean" then
            return tostring(Value)
        end
        if type(Value) == "table" then
            local Parts = {}
            for Key, Item in pairs(Value) do
                if type(Item) ~= "table" then
                    table.insert(Parts, tostring(Key) .. "=" .. tostring(Item))
                end
            end
            table.sort(Parts)
            if #Parts > 0 then return table.concat(Parts, ", ") end
            return "table response"
        end
        return typeof(Value)
    end

    local function GetGachaRemote()
        local Modules = ReplicatedStorage:FindFirstChild("Modules")
        local Net = Modules and Modules:FindFirstChild("Net")
        local Remote = Net and Net:FindFirstChild("RF/GachaNetworkRF")
        if Remote and Remote:IsA("RemoteFunction") then return Remote end
        return nil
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

    local function GetPlayerLevel()
        local Data = LocalPlayer:FindFirstChild("Data")
        return ReadNumberValue(Data, "Level")
    end

    local function InvokeGacha()
        local Level = GetPlayerLevel()
        if Level and Level < 50 then
            return false, "Zioles Gacha requires level 50."
        end

        local Remote = GetGachaRemote()
        if not Remote then return false, "GachaNetworkRF is unavailable." end

        local CheckSuccess, CheckResult = pcall(function()
            return Remote:InvokeServer({
                BoxName = "ZiolesGacha",
                Context = "Check",
                SpokeNPC = "Blox Fruit Gacha",
            })
        end)
        if not CheckSuccess then
            return false, "Gacha check failed: " .. tostring(CheckResult)
        end

        local PurchaseSuccess, PurchaseResult = pcall(function()
            return Remote:InvokeServer({
                BoxName = "ZiolesGacha",
                Context = "Purchase",
            })
        end)
        if not PurchaseSuccess then
            return false, "Gacha purchase request failed: " .. tostring(PurchaseResult)
        end
        return true, PurchaseResult, CheckResult
    end

    local function RequestRoll()
        if IsRequesting then
            SetStatus("A gacha request is already running.")
            return false
        end

        local Remaining = NextRollAt - os.time()
        if Remaining > 0 then
            SetStatus("Next local attempt in " .. FormatRemaining(Remaining) .. ".")
            return false
        end

        IsRequesting = true
        RollButton.Text = "Checking..."
        RollButton.AutoButtonColor = false
        SetStatus("Checking Zioles Gacha...")

        local Success, Result, CheckResult = InvokeGacha()
        IsRequesting = false
        RollButton.Text = "Random once"
        RollButton.AutoButtonColor = true

        if Success then
            NextRollAt = os.time() + GACHA_COOLDOWN
            local ResponseText = SummarizeResult(Result)
            SetStatus("Purchase request returned: " .. ResponseText
                .. ". Next local attempt in " .. FormatRemaining(GACHA_COOLDOWN)
                .. ". Server decides whether the roll is accepted.")
            warn(Context.Brand.Tag .. " Zioles Gacha response: " .. ResponseText
                .. " | Check: " .. SummarizeResult(CheckResult))
            return true
        end

        NextRollAt = os.time() + RETRY_COOLDOWN
        SetStatus(tostring(Result) .. " Retry in " .. FormatRemaining(RETRY_COOLDOWN) .. ".")
        warn(Context.Brand.Tag .. " " .. tostring(Result))
        return false
    end

    local function SetAutoRandom(Enabled)
        AutoRandomEnabled = Enabled == true
        WorkerToken = WorkerToken + 1
        local Token = WorkerToken
        RefreshAutoButton()

        if not AutoRandomEnabled then
            SetStatus("Auto Random Fruit is OFF.")
            return
        end

        SetStatus("Auto Random Fruit is ON. Waiting for an available roll.")
        task.spawn(function()
            while AutoRandomEnabled
                and WorkerToken == Token
                and State.Generation == Generation
                and UI.ScreenGui.Parent do
                local Remaining = NextRollAt - os.time()
                if Remaining <= 0 then
                    RequestRoll()
                    task.wait(1)
                else
                    SetStatus("Auto Random Fruit ON — next attempt in " .. FormatRemaining(Remaining) .. ".")
                    task.wait(1)
                end
            end
        end)
    end

    local RollConnection = RollButton.MouseButton1Click:Connect(function()
        task.spawn(RequestRoll)
    end)
    local AutoConnection = AutoButton.MouseButton1Click:Connect(function()
        SetAutoRandom(not AutoRandomEnabled)
    end)

    if type(Context.KeepUIConnection) == "function" then
        Context.KeepUIConnection(RollConnection)
        Context.KeepUIConnection(AutoConnection)
    end
    RefreshAutoButton()
end

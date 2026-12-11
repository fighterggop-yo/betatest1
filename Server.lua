-- Server.lua | Server info and hop.
-- Reads what the client can already see (place id, job id, player count, uptime)
-- and offers a rejoin through TeleportService. The hop is deliberately
-- request-only: it asks the game to move you and reports the result.

return function(Context)
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.ServerPage
    local Cache = UI.NewCache("Server")
    local State = Context.State
    local Generation = Context.Generation
    local LocalPlayer = Context.LocalPlayer
    local Players = Context.Players or game:GetService("Players")

    local REFRESH = 2

    local TeleportService
    local OkService, Service = pcall(function()
        return game:GetService("TeleportService")
    end)
    if OkService then
        TeleportService = Service
    end

    local StartedAt = os.clock()

    -- ---------------------------------------------------------------- ui

    local Info = Create("Frame", {
        Name = "ServerInfo",
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 132),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(Info, 8)
    AddStroke(Info, Colors.Border, 0.35)
    Cache:Track(Info)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 8),
        Size = UDim2.new(1, -24, 0, 16),
        BackgroundTransparency = 1,
        Text = "This server",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Info)

    local function MakeField(Index, Title)
        local Y = 30 + (Index - 1) * 24

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, Y),
            Size = UDim2.fromOffset(90, 14),
            BackgroundTransparency = 1,
            Text = Title,
            TextColor3 = Colors.Muted,
            TextSize = 9.5,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Info)

        return Create("TextLabel", {
            Position = UDim2.fromOffset(106, Y),
            Size = UDim2.new(1, -118, 0, 14),
            BackgroundTransparency = 1,
            Text = "-",
            TextColor3 = Colors.Text,
            TextSize = 9.5,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
            -- Enum.TextTruncate has no AtMiddle. Its only members are None,
            -- AtEnd and SplitWord; indexing any other name makes Roblox raise
            -- instead of returning nil, and that aborts the whole boot.
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, Info)
    end

    local PlaceLabel = MakeField(1, "Place id")
    local JobLabel = MakeField(2, "Job id")
    local PlayerLabel = MakeField(3, "Players")
    local TimeLabel = MakeField(4, "Session")

    -- ---------------------------------------------------------------- hop

    local Action = Create("Frame", {
        Name = "ServerAction",
        Position = UDim2.fromOffset(12, 154),
        Size = UDim2.new(1, -24, 0, 108),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(Action, 8)
    AddStroke(Action, Colors.Border, 0.35)
    Cache:Track(Action)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 8),
        Size = UDim2.new(1, -24, 0, 16),
        BackgroundTransparency = 1,
        Text = "Server hop",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Action)

    local Status = Create("TextLabel", {
        Name = "HopStatus",
        Position = UDim2.fromOffset(12, 82),
        Size = UDim2.new(1, -24, 0, 14),
        BackgroundTransparency = 1,
        Text = "Idle",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true,
    }, Action)

    local Hopping = false

    local Hop = Create("TextButton", {
        Name = "Hop",
        Position = UDim2.fromOffset(12, 30),
        Size = UDim2.fromOffset(120, 28),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "Rejoin server",
        TextColor3 = Colors.Text,
        TextSize = 10,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
    }, Action)
    AddCorner(Hop, 7)

    local function SetStatus(Text, IsError)
        Status.Text = Text
        Status.TextColor3 = IsError and Color3.fromRGB(220, 110, 110) or Colors.Muted
    end

    Hop.MouseButton1Click:Connect(function()
        if Hopping then
            return
        end
        if not TeleportService then
            SetStatus("TeleportService unavailable in this environment", true)
            return
        end

        Hopping = true
        SetStatus("Asking the game to move you...")

        local Ok, Err = pcall(function()
            TeleportService:Teleport(game.PlaceId, LocalPlayer)
        end)

        if Ok then
            SetStatus("Request sent. If nothing happens the game refused the hop.")
        else
            SetStatus("Hop failed: " .. tostring(Err), true)
        end

        Hopping = false
    end)

    local CopyButton = Create("TextButton", {
        Name = "CopyJob",
        Position = UDim2.fromOffset(140, 30),
        Size = UDim2.fromOffset(104, 28),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
        Text = "Copy job id",
        TextColor3 = Colors.Text,
        TextSize = 10,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
    }, Action)
    AddCorner(CopyButton, 7)

    CopyButton.MouseButton1Click:Connect(function()
        local Job = game.JobId or ""
        local Done = false
        if type(setclipboard) == "function" then
            Done = pcall(setclipboard, Job)
        elseif type(toclipboard) == "function" then
            Done = pcall(toclipboard, Job)
        end
        CopyButton.Text = Done and "Copied" or "No access"
    end)

    -- ---------------------------------------------------------------- readout

    local function FormatUptime(Seconds)
        local Total = math.floor(Seconds)
        local Minutes = math.floor(Total / 60)
        local Hours = math.floor(Minutes / 60)
        if Hours > 0 then
            return string.format("%dh %dm", Hours, Minutes % 60)
        end
        return string.format("%dm %ds", Minutes, Total % 60)
    end

    Cache:Every(REFRESH, function()
        if State.Generation ~= Generation or Page.Parent == nil or not Page.Visible then
            return
        end

        local Ok, Err = pcall(function()
            PlaceLabel.Text = tostring(game.PlaceId)
            JobLabel.Text = tostring(game.JobId or "unknown")

            local All = Players:GetPlayers()
            local Max = 12
            local OkMax, Result = pcall(function()
                return #All
            end)
            if OkMax then
                Max = Result
            end
            PlayerLabel.Text = string.format("%d online", Max)

            TimeLabel.Text = FormatUptime(os.clock() - StartedAt)
        end)

        if not Ok then
            SetStatus("Readout failed: " .. tostring(Err), true)
        end
    end)
end

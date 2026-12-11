-- Blox Fruits | Miscellaneous features

return function(Context)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")

    local LocalPlayer = Context.LocalPlayer or Players.LocalPlayer
    local Workspace = Context.Workspace or workspace
    local Config = Context.Config
    local State = Context.State
    local Generation = Context.Generation
    local SaveSettings = Context.SaveSettings
    local UI = Context.UI

    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local Colors = UI.Colors
    local Page = UI.MiscPage

    local function CreateToggleCard(Y, Title, Description, InitialValue)
        local Card = Create("Frame", {
            Position = UDim2.fromOffset(12, Y),
            Size = UDim2.new(1, -24, 0, 62),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
        }, Page)
        AddCorner(Card, 6)

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, 7),
            Size = UDim2.new(1, -100, 0, 20),
            BackgroundTransparency = 1,
            Text = Title,
            TextColor3 = Colors.Text,
            TextSize = 12,
            Font = Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Card)

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, 31),
            Size = UDim2.new(1, -100, 0, 17),
            BackgroundTransparency = 1,
            Text = Description,
            TextColor3 = Colors.Muted,
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, Card)

        local ToggleButton = Create("TextButton", {
            Position = UDim2.new(1, -72, 0.5, -14),
            Size = UDim2.fromOffset(60, 28),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
            Text = InitialValue and "ON" or "OFF",
            TextColor3 = InitialValue and Colors.Text or Colors.Muted,
            TextSize = 11,
            Font = Enum.Font.GothamSemibold,
            AutoButtonColor = true,
        }, Card)
        AddCorner(ToggleButton, 5)

        return ToggleButton
    end

    local function RefreshToggle(Button, Enabled)
        Button.Text = Enabled and "ON" or "OFF"
        Button.TextColor3 = Enabled and Colors.Text or Colors.Muted
        Button.BackgroundColor3 = Enabled
            and Color3.fromRGB(70, 73, 80)
            or Colors.PanelHover
    end

    local HakiButton = CreateToggleCard(
        312,
        "Auto Armament Haki",
        "Keep Buso active automatically",
        Config.AutoHakiEnabled == true
    )

    local WaterButton = CreateToggleCard(
        384,
        "Walk on Water",
        "Invisible platform follows you over water",
        Config.WalkOnWaterEnabled == true
    )

    local PLATFORM_NAME = "BF_WaterWalkPlatform"
    local Platform = nil
    local PlatformY = nil
    local PlatformCharacter = nil
    local LastUpdate = 0

    local ExistingPlatform = Workspace:FindFirstChild(PLATFORM_NAME)
    if ExistingPlatform then
        pcall(function()
            ExistingPlatform:Destroy()
        end)
    end

    local function DestroyPlatform()
        if Platform then
            pcall(function()
                Platform:Destroy()
            end)
        end
        Platform = nil
        PlatformY = nil
        PlatformCharacter = nil
    end

    local function GetSurfaceBelow(Character, Root)
        local Params = RaycastParams.new()
        Params.FilterType = Enum.RaycastFilterType.Exclude
        Params.IgnoreWater = false

        local Exclusions = { Character }
        if Platform then
            Exclusions[#Exclusions + 1] = Platform
        end
        Params.FilterDescendantsInstances = Exclusions

        local Success, Result = pcall(function()
            return Workspace:Raycast(
                Root.Position + Vector3.new(0, 6, 0),
                Vector3.new(0, -48, 0),
                Params
            )
        end)

        return Success and Result or nil
    end

    local function CreatePlatform(Character, Root, Surface)
        local BaseY = Surface and Surface.Material == Enum.Material.Water
            and Surface.Position.Y
            or Root.Position.Y - 3
        PlatformY = BaseY - 1.5

        Platform = Instance.new("Part")
        Platform.Name = PLATFORM_NAME
        Platform.Size = Vector3.new(30, 1, 30)
        Platform.Anchored = true
        Platform.CanCollide = true
        Platform.CanTouch = false
        Platform.CanQuery = false
        Platform.CastShadow = false
        Platform.Transparency = 1
        Platform.Material = Enum.Material.SmoothPlastic
        Platform.Position = Vector3.new(Root.Position.X, PlatformY, Root.Position.Z)
        Platform.Parent = Workspace
        PlatformCharacter = Character

        if Root.Position.Y < PlatformY + 2.3 then
            Root.CFrame = Root.CFrame + Vector3.new(0, PlatformY + 3 - Root.Position.Y, 0)
            local Velocity = Root.AssemblyLinearVelocity
            Root.AssemblyLinearVelocity = Vector3.new(Velocity.X, math.max(Velocity.Y, 0), Velocity.Z)
        end
    end

    local function HoldAbovePlatform(Root)
        if Root.Position.Y < PlatformY + 2.3 then
            Root.CFrame = Root.CFrame + Vector3.new(0, PlatformY + 3 - Root.Position.Y, 0)
            local Velocity = Root.AssemblyLinearVelocity
            Root.AssemblyLinearVelocity = Vector3.new(Velocity.X, math.max(Velocity.Y, 0), Velocity.Z)
        end
    end

    local WaterConnection
    WaterConnection = RunService.Heartbeat:Connect(function(DeltaTime)
        if State.Generation ~= Generation or not UI.ScreenGui.Parent then
            DestroyPlatform()
            if WaterConnection then
                WaterConnection:Disconnect()
            end
            return
        end

        LastUpdate = LastUpdate + DeltaTime
        if LastUpdate < 0.15 then
            return
        end
        LastUpdate = 0

        if not Config.WalkOnWaterEnabled or Config.AutoFarmEnabled then
            DestroyPlatform()
            return
        end

        local Character = LocalPlayer.Character
        local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
        local Root = Character and Character:FindFirstChild("HumanoidRootPart")

        if not Character or not Humanoid or not Root then
            DestroyPlatform()
            return
        end

        if PlatformCharacter ~= Character then
            DestroyPlatform()
        end

        local IsSwimming = Humanoid:GetState() == Enum.HumanoidStateType.Swimming
        local Surface = GetSurfaceBelow(Character, Root)

        if not Platform and IsSwimming then
            CreatePlatform(Character, Root, Surface)
        end

        if Platform then
            local IsWaterBelow = Surface and Surface.Material == Enum.Material.Water
            if IsSwimming or IsWaterBelow or Surface == nil then
                Platform.Position = Vector3.new(Root.Position.X, PlatformY, Root.Position.Z)
                HoldAbovePlatform(Root)
            else
                DestroyPlatform()
            end
        end
    end)

    local function ToggleAutoHaki()
        Config.AutoHakiEnabled = not Config.AutoHakiEnabled
        RefreshToggle(HakiButton, Config.AutoHakiEnabled)
        if type(SaveSettings) == "function" then
            SaveSettings()
        end
    end

    local function ToggleWalkOnWater()
        Config.WalkOnWaterEnabled = not Config.WalkOnWaterEnabled
        RefreshToggle(WaterButton, Config.WalkOnWaterEnabled)
        if not Config.WalkOnWaterEnabled then
            DestroyPlatform()
        end
        if type(SaveSettings) == "function" then
            SaveSettings()
        end
    end

    local HakiConnection = HakiButton.MouseButton1Click:Connect(ToggleAutoHaki)
    local WaterToggleConnection = WaterButton.MouseButton1Click:Connect(ToggleWalkOnWater)

    if type(Context.KeepUIConnection) == "function" then
        Context.KeepUIConnection(WaterConnection)
        Context.KeepUIConnection(HakiConnection)
        Context.KeepUIConnection(WaterToggleConnection)
    end
end

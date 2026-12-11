return function(Context)
    local LocalPlayer = Context.LocalPlayer
    local UserInputService = Context.UserInputService
    local KeepUIConnection = Context.KeepUIConnection
    local Brand = Context.Brand or {
        Name = "OPINTHECHAT",
        Short = "OP",
        GuiName = "OPINTHECHATUI",
        Build = "dev",
    }

    local Env = Context.Env
    local CacheLib = Context.Cache
    local CacheKey = tostring(Brand.EnvPrefix or "Client") .. "UICache"

    -- A previous load's cache: tear down its window and signal handlers first,
    -- so reloading the script never leaves two hubs listening at once.
    if type(Env) == "table" then
        local Previous = Env[CacheKey]
        if type(Previous) == "table" and type(Previous.Destroy) == "function" then
            pcall(function()
                Previous:Destroy()
            end)
        end
    end

    local UICache
    if CacheLib and type(CacheLib.New) == "function" then
        UICache = CacheLib.New("UI")
    else
        -- Fallback so the UI still cleans up if Cache.lua is unavailable.
        UICache = { Instances = {}, Connections = {}, Destroyed = false }

        function UICache:Track(Thing)
            if self.Destroyed or Thing == nil then
                return Thing
            end

            local Kind = type(Thing)
            if Kind == "table" or Kind == "userdata" then
                -- typeof() separates a connection from an Instance safely.
                -- Probing `.Disconnect` on an Instance raises in Roblox, so it
                -- is only used as a fallback outside the game.
                local IsConnection = false
                local Ok, TypeName = pcall(function()
                    return typeof(Thing)
                end)
                if Ok and TypeName ~= nil then
                    IsConnection = TypeName == "RBXScriptConnection"
                else
                    local Probed, HasDisconnect = pcall(function()
                        return type(Thing.Disconnect) == "function"
                    end)
                    IsConnection = Probed and HasDisconnect
                end

                if IsConnection then
                    self.Connections[#self.Connections + 1] = Thing
                else
                    self.Instances[#self.Instances + 1] = Thing
                end
            end

            return Thing
        end

        function UICache:OnDestroy(Callback)
            if type(Callback) ~= "function" then
                return Callback
            end
            if self.Destroyed then
                pcall(Callback)
            else
                self.Callbacks = self.Callbacks or {}
                self.Callbacks[#self.Callbacks + 1] = Callback
            end
            return Callback
        end

        function UICache:Destroy()
            if self.Destroyed then
                return false
            end
            self.Destroyed = true
            for Index = #(self.Callbacks or {}), 1, -1 do
                pcall(self.Callbacks[Index])
            end
            self.Callbacks = {}
            for Index = #self.Connections, 1, -1 do
                local Connection = self.Connections[Index]
                pcall(function()
                    Connection:Disconnect()
                end)
            end
            self.Connections = {}
            for Index = #self.Instances, 1, -1 do
                local Object = self.Instances[Index]
                pcall(function()
                    Object:Destroy()
                end)
            end
            self.Instances = {}
            return true
        end
    end

    if type(Env) == "table" then
        Env[CacheKey] = UICache
    end

    -- A page-owned cache: features get their own tracked instances, and the
    -- whole lot is torn down when the window is destroyed.
    local function NewPageCache(Name)
        local FeatureCache
        if CacheLib and type(CacheLib.New) == "function" then
            FeatureCache = CacheLib.New(Name)
        else
            FeatureCache = {}
            function FeatureCache:Track(Thing)
                return Thing
            end
            function FeatureCache:OnDestroy(Callback)
                if type(Callback) == "function" then
                    pcall(Callback)
                end
                return Callback
            end
            function FeatureCache:Destroy()
                return false
            end
        end

        UICache:OnDestroy(function()
            FeatureCache:Destroy()
        end)

        return FeatureCache
    end

    local function KeepConnection(Connection)
        UICache:Track(Connection)
        if type(KeepUIConnection) == "function" then
            KeepUIConnection(Connection)
        end
        return Connection
    end

    local MIN_WIDTH = 640
    local MIN_HEIGHT = 340
    local MAX_WIDTH = 1180
    local MAX_HEIGHT = 800
    local MINIMIZED_SIZE = 52
    local SIDEBAR_WIDTH = 216
    local HEADER_HEIGHT = 64
    local NAV_HEIGHT = 34

    local function Create(ClassName, Properties, Parent)
        local Object = Instance.new(ClassName)
        for Property, Value in pairs(Properties) do
            Object[Property] = Value
        end
        -- Assigning Parent = nil does not raise, so a missing parent used to
        -- build a whole window that was never shown. Guard it here once.
        if Parent then
            Object.Parent = Parent
        end
        return Object
    end

    local function AddCorner(Object, Radius)
        return Create("UICorner", {
            CornerRadius = UDim.new(0, Radius),
        }, Object)
    end

    local function AddStroke(Object, Color, Transparency, Thickness)
        return Create("UIStroke", {
            Color = Color,
            Transparency = Transparency or 0,
            Thickness = Thickness or 1,
        }, Object)
    end

    local function GetGuiParent()
        if type(gethui) == "function" then
            local Success, Result = pcall(gethui)
            if Success and Result then
                return Result
            end
        end

        return Context.CoreGui
    end

    local GuiParent = GetGuiParent()
    pcall(function()
        local Existing = GuiParent:FindFirstChild(Brand.GuiName)
        if Existing then
            Existing:Destroy()
        end
    end)

    local ScreenGui = Create("ScreenGui", {
        Name = Brand.GuiName,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 900,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, nil)

    -- gethui() is the safe home on most executors, but it can be missing or
    -- blocked while CoreGui is too. Parent = nil does not raise, so check the
    -- result rather than trusting pcall: an unparented ScreenGui is invisible
    -- and looks exactly like "the script never started".
    local ParentSuccess = GuiParent ~= nil and pcall(function()
        ScreenGui.Parent = GuiParent
    end)

    if not ParentSuccess or ScreenGui.Parent == nil then
        local PlayerGui = LocalPlayer
            and (LocalPlayer:FindFirstChild("PlayerGui")
                or LocalPlayer:WaitForChild("PlayerGui", 10))
        if PlayerGui then
            ScreenGui.Parent = PlayerGui
        end
    end

    if ScreenGui.Parent == nil then
        -- Nothing accepted us: say so instead of showing a blank game.
        error("[OPINTHECHAT] Could not attach the window to CoreGui or PlayerGui. "
            .. "This executor may block GUI parenting.", 0)
    end

    UICache:Track(ScreenGui)

    -- Monochrome dark palette: near-black shell, soft white text and controls.
    local Colors = {
        Background = Color3.fromRGB(10, 10, 12),
        Sidebar = Color3.fromRGB(14, 14, 17),
        Panel = Color3.fromRGB(20, 20, 24),
        PanelHover = Color3.fromRGB(30, 30, 36),
        Track = Color3.fromRGB(38, 38, 45),
        Fill = Color3.fromRGB(232, 232, 238),
        Text = Color3.fromRGB(242, 242, 246),
        Muted = Color3.fromRGB(138, 138, 148),
        Border = Color3.fromRGB(34, 34, 40),
        Accent = Color3.fromRGB(232, 232, 238),
        AccentAlt = Color3.fromRGB(150, 150, 165),
        AccentSoft = Color3.fromRGB(30, 30, 36),
        OnAccent = Color3.fromRGB(12, 12, 14),
    }

    local Main = Create("Frame", {
        Name = "Main",
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0.5, -470, 0, 70),
        Size = UDim2.fromOffset(940, 560),
        BackgroundColor3 = Colors.Background,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, ScreenGui)
    local MainCorner = AddCorner(Main, 14)
    AddStroke(Main, Colors.Border, 0.15)

    local Sidebar = Create("Frame", {
        Name = "Sidebar",
        Size = UDim2.fromOffset(SIDEBAR_WIDTH, 0) + UDim2.fromScale(0, 1),
        BackgroundColor3 = Colors.Sidebar,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, Main)

    local SidebarDivider = Create("Frame", {
        Name = "SidebarDivider",
        Position = UDim2.new(1, -1, 0, 0),
        Size = UDim2.new(0, 1, 1, 0),
        BackgroundColor3 = Colors.Border,
        BorderSizePixel = 0,
    }, Sidebar)

    local BrandBlock = Create("Frame", {
        Name = "BrandBlock",
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.new(1, 0, 0, 66),
        BackgroundTransparency = 1,
    }, Sidebar)

    local BrandLogo = Create("Frame", {
        Name = "BrandLogo",
        Position = UDim2.fromOffset(16, 16),
        Size = UDim2.fromOffset(34, 34),
        BackgroundColor3 = Colors.Fill,
        BorderSizePixel = 0,
    }, BrandBlock)
    AddCorner(BrandLogo, 17)

    Create("TextLabel", {
        Name = "BrandInitials",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = Brand.Short,
        TextColor3 = Colors.OnAccent,
        TextSize = 13,
        Font = Enum.Font.GothamBold,
    }, BrandLogo)

    Create("TextLabel", {
        Name = "BrandName",
        Position = UDim2.fromOffset(60, 17),
        Size = UDim2.new(1, -70, 0, 16),
        BackgroundTransparency = 1,
        Text = Brand.Name,
        TextColor3 = Colors.Text,
        TextSize = 13,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, BrandBlock)

    Create("TextLabel", {
        Name = "BrandGame",
        Position = UDim2.fromOffset(60, 33),
        Size = UDim2.new(1, -70, 0, 14),
        BackgroundTransparency = 1,
        Text = "Blox Fruits",
        TextColor3 = Colors.Muted,
        TextSize = 10,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, BrandBlock)

    local NavList = Create("ScrollingFrame", {
        Name = "NavList",
        Position = UDim2.fromOffset(0, 66),
        Size = UDim2.new(1, 0, 1, -66 - 84),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Colors.Track,
        ScrollBarImageTransparency = 0.4,
        ElasticBehavior = Enum.ElasticBehavior.Never,
    }, Sidebar)

    Create("UIPadding", {
        PaddingLeft = UDim.new(0, 10),
        PaddingRight = UDim.new(0, 10),
        PaddingTop = UDim.new(0, 2),
    }, NavList)

    Create("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        HorizontalAlignment = Enum.HorizontalAlignment.Left,
        VerticalAlignment = Enum.VerticalAlignment.Top,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 3),
    }, NavList)

    -- Nav icons are drawn from primitives so they never depend on font glyphs.
    local function DrawIcon(Parent, Kind, Size, Color, ExactPosition)
        local Box = Create("Frame", {
            Name = "Icon",
            AnchorPoint = Vector2.new(0, 0.5),
            Size = UDim2.fromOffset(Size, Size),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
        }, Parent)

        if ExactPosition then
            Box.AnchorPoint = Vector2.new(0, 0)
            Box.Position = ExactPosition
        else
            Box.Position = UDim2.new(0, 12, 0.5, 0)
        end
        local Center = Size / 2

        local function Bar(Width, Height, XOffset, YOffset, Rotation)
            return Create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromOffset(Center + XOffset, Center + YOffset),
                Size = UDim2.fromOffset(Width, Height),
                Rotation = Rotation or 0,
                BackgroundColor3 = Color,
                BorderSizePixel = 0,
            }, Box)
        end

        if Kind == "home" then
            AddCorner(Bar(9, 8, 0, 2.5, 0), 2)
            local Roof = Bar(9, 9, 0, -3, 45)
            AddCorner(Roof, 1)
        elseif Kind == "info" then
            local Ring = Bar(11, 11, 0, 0, 0)
            AddCorner(Ring, 6)
            AddStroke(Ring, Color, 0, 1.4)
            Ring.BackgroundTransparency = 1
            Bar(2, 5, 0, 1, 0)
            Bar(2, 2, 0, -3, 0)
        elseif Kind == "farm" then
            local Left = Bar(2, 12, 0, 0, 45)
            local Right = Bar(2, 12, 0, 0, -45)
            AddCorner(Left, 1)
            AddCorner(Right, 1)
        elseif Kind == "settings" then
            local Ring = Bar(12, 12, 0, 0, 0)
            AddCorner(Ring, 6)
            AddStroke(Ring, Color, 0, 1.4)
            Ring.BackgroundTransparency = 1
            Bar(3, 3, 0, 0, 0)
        elseif Kind == "shop" then
            local Bag = Bar(11, 9, 0, 1, 0)
            AddCorner(Bag, 2)
            local Handle = Bar(6, 4, 0, -5, 0)
            AddCorner(Handle, 2)
            AddStroke(Handle, Color, 0, 1.4)
            Handle.BackgroundTransparency = 1
        elseif Kind == "fruit" then
            local Body = Bar(11, 11, 0, 1, 0)
            AddCorner(Body, 6)
            Bar(2, 4, 2, -6, 25)
        elseif Kind == "teleport" then
            -- paper plane
            local Body = Bar(10, 4, 0, 0, -20)
            AddCorner(Body, 1)
            Bar(6, 2, -2, 3, 20)
        elseif Kind == "sea" then
            -- three waves
            for Index = 1, 3 do
                Bar(11, 1.6, 0, (Index - 2) * 4, 0)
            end
        elseif Kind == "boss" then
            -- skull: a round head with two eyes
            local Head = Bar(11, 9, 0, -1, 0)
            AddCorner(Head, 4)
            local EyeL = Bar(2.6, 3, -2.6, -1, 0)
            local EyeR = Bar(2.6, 3, 2.6, -1, 0)
            EyeL.BackgroundColor3 = Colors.Background
            EyeR.BackgroundColor3 = Colors.Background
            Bar(6, 2, 0, 5, 0)
        elseif Kind == "loot" then
            -- chest: box with a lid line
            local Box = Bar(11, 9, 0, 1, 0)
            AddCorner(Box, 2)
            Bar(11, 1.6, 0, -2, 0).BackgroundColor3 = Colors.Background
        elseif Kind == "mastery" then
            -- star burst
            for Index = 1, 3 do
                Bar(2, 12, 0, 0, (Index - 1) * 60)
            end
        elseif Kind == "quest" then
            -- flag on a pole
            Bar(1.6, 13, -4, 0, 0)
            local Flag = Bar(8, 6, 0, -4, 0)
            AddCorner(Flag, 1)
        elseif Kind == "raid" then
            -- flame: two tapering bars
            local Outer = Bar(8, 11, 0, 0, 45)
            AddCorner(Outer, 4)
            local Inner = Bar(4, 6, 0, 2, 45)
            AddCorner(Inner, 2)
            Inner.BackgroundColor3 = Colors.Background
        elseif Kind == "race" then
            -- crown
            local Base = Bar(11, 3, 0, 4, 0)
            Bar(11, 6, 0, 0, 0).BackgroundTransparency = 1
            Bar(2, 6, -4, 0, 0)
            Bar(2, 6, 0, -1, 0)
            Bar(2, 6, 4, 0, 0)
            Base.BackgroundColor3 = Color
        elseif Kind == "esp" then
            -- eye: lens outline with a pupil
            local Lens = Bar(12, 8, 0, 0, 0)
            AddCorner(Lens, 4)
            AddStroke(Lens, Color, 0, 1.4)
            Lens.BackgroundTransparency = 1
            Bar(3, 3, 0, 0, 0)
        elseif Kind == "server" then
            -- three stacked plates
            for Index = 1, 3 do
                local Plate = Bar(11, 2.6, 0, (Index - 2) * 4.4, 0)
                AddCorner(Plate, 1)
            end
        elseif Kind == "players" then
            -- two figures
            local Head = Bar(4, 4, -2.5, -4, 0)
            AddCorner(Head, 2)
            local Body = Bar(6, 5, -2.5, 2, 0)
            AddCorner(Body, 2)
            local Head2 = Bar(3.4, 3.4, 3.4, -3, 0)
            AddCorner(Head2, 2)
            Bar(4.6, 4, 3.4, 2, 0)
        elseif Kind == "combat" then
            -- crossed blades
            local Left = Bar(2, 13, 0, 0, 45)
            local Right = Bar(2, 13, 0, 0, -45)
            AddCorner(Left, 1)
            AddCorner(Right, 1)
            Bar(5, 2, 0, 5, 0)
        elseif Kind == "extras" then
            -- gift/present: box with a ribbon
            local Body = Bar(11, 8, 0, 2.5, 0)
            AddCorner(Body, 1)
            Bar(1.8, 10, 0, 2.5, 0).BackgroundColor3 = Colors.Background
            Bar(9, 1.8, 0, 2.5, 0).BackgroundColor3 = Colors.Background
            Bar(11, 1.8, 0, -4.5, 0).BackgroundColor3 = Color
        elseif Kind == "search" then
            local Lens = Bar(9, 9, -1, -1, 0)
            AddCorner(Lens, 5)
            AddStroke(Lens, Color, 0, 1.4)
            Lens.BackgroundTransparency = 1
            Bar(2, 6, 5, 5, -45)
        else
            local Dot = Bar(6, 6, 0, 0, 0)
            AddCorner(Dot, 3)
        end

        return Box
    end

    local function CreateNavItem(Text, Order, IconKind)
        local Button = Create("TextButton", {
            Name = Text .. "Nav",
            LayoutOrder = Order,
            Size = UDim2.new(1, 0, 0, NAV_HEIGHT),
            BackgroundColor3 = Colors.PanelHover,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            ClipsDescendants = true,
        }, NavList)
        AddCorner(Button, 9)

        local Highlight = Create("Frame", {
            Name = "Highlight",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0, 3, 0.5, 0),
            Size = UDim2.fromOffset(3, 16),
            BackgroundColor3 = Colors.Accent,
            BorderSizePixel = 0,
            Visible = false,
        }, Button)
        AddCorner(Highlight, 2)

        local Icon = DrawIcon(Button, IconKind, 16, Colors.Muted)

        local Label = Create("TextLabel", {
            Name = "Label",
            Position = UDim2.fromOffset(36, 0),
            Size = UDim2.new(1, -46, 1, 0),
            BackgroundTransparency = 1,
            Text = Text,
            TextColor3 = Colors.Muted,
            TextSize = 11.5,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, Button)

        return Button, Label, Icon, Highlight
    end

    -- Bottom profile card, mirroring the reference layout.
    local ProfileCard = Create("Frame", {
        Name = "ProfileCard",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 10, 1, -12),
        Size = UDim2.new(1, -20, 0, 56),
        BackgroundColor3 = Colors.PanelHover,
        BorderSizePixel = 0,
    }, Sidebar)
    AddCorner(ProfileCard, 10)

    local Avatar = Create("Frame", {
        Name = "Avatar",
        Position = UDim2.fromOffset(10, 11),
        Size = UDim2.fromOffset(34, 34),
        BackgroundColor3 = Colors.Fill,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, ProfileCard)
    AddCorner(Avatar, 17)

    Create("TextLabel", {
        Name = "AvatarInitials",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = Brand.Short,
        TextColor3 = Colors.OnAccent,
        TextSize = 13,
        Font = Enum.Font.GothamBold,
    }, Avatar)

    local PlayerName = Create("TextLabel", {
        Name = "PlayerName",
        Position = UDim2.fromOffset(54, 12),
        Size = UDim2.new(1, -86, 0, 16),
        BackgroundTransparency = 1,
        Text = "Player",
        TextColor3 = Colors.Text,
        TextSize = 11.5,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, ProfileCard)

    local PlayerStatus = Create("TextLabel", {
        Name = "PlayerStatus",
        Position = UDim2.fromOffset(54, 28),
        Size = UDim2.new(1, -86, 0, 14),
        BackgroundTransparency = 1,
        Text = "Free  •  Blox Fruits",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, ProfileCard)

    local StatusDot = Create("Frame", {
        Name = "StatusDot",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, -16, 0, 29),
        Size = UDim2.fromOffset(7, 7),
        BackgroundColor3 = Color3.fromRGB(90, 200, 130),
        BorderSizePixel = 0,
    }, ProfileCard)
    AddCorner(StatusDot, 4)

    local Content = Create("Frame", {
        Name = "Content",
        Position = UDim2.fromOffset(SIDEBAR_WIDTH, 0),
        Size = UDim2.new(1, -SIDEBAR_WIDTH, 1, 0),
        BackgroundColor3 = Colors.Background,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, Main)

    local Header = Create("Frame", {
        Name = "Header",
        Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
        BackgroundTransparency = 1,
    }, Content)

    local PageIcon = Create("Frame", {
        Name = "PageIcon",
        Position = UDim2.fromOffset(22, 0),
        Size = UDim2.fromOffset(18, 18),
        BackgroundTransparency = 1,
    }, Header)
    PageIcon.Position = UDim2.new(0, 22, 0.5, 0)

    local PageTitle = Create("TextLabel", {
        Name = "PageTitle",
        Position = UDim2.fromOffset(52, 0),
        Size = UDim2.new(1, -344, 1, 0),
        BackgroundTransparency = 1,
        Text = "Farm",
        TextColor3 = Colors.Text,
        TextSize = 17,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, Header)

    local SearchBox = Create("Frame", {
        Name = "SearchBox",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -72, 0.5, 0),
        Size = UDim2.fromOffset(212, 32),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Header)
    AddCorner(SearchBox, 9)
    AddStroke(SearchBox, Colors.Border, 0.35)

    DrawIcon(SearchBox, "search", 13, Colors.Muted).Position = UDim2.new(0, 9, 0.5, 0)

    local SearchInput = Create("TextBox", {
        Name = "SearchInput",
        Position = UDim2.fromOffset(28, 0),
        Size = UDim2.new(1, -38, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        PlaceholderText = "Search",
        PlaceholderColor3 = Colors.Muted,
        TextColor3 = Colors.Text,
        TextSize = 11,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
    }, SearchBox)

    local MinimizeButton = Create("TextButton", {
        Name = "MinimizeButton",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -18, 0.5, 0),
        Size = UDim2.fromOffset(30, 30),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
        Text = "—",
        TextColor3 = Colors.Muted,
        TextSize = 14,
        Font = Enum.Font.GothamMedium,
        AutoButtonColor = false,
    }, Header)
    local MinimizeCorner = AddCorner(MinimizeButton, 9)
    AddStroke(MinimizeButton, Colors.Border, 0.4)

    local HeaderDivider = Create("Frame", {
        Name = "HeaderDivider",
        Position = UDim2.new(0, 0, 0, HEADER_HEIGHT - 1),
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = Colors.Border,
        BorderSizePixel = 0,
    }, Content)

    local Body = Create("Frame", {
        Name = "Body",
        Position = UDim2.fromOffset(0, HEADER_HEIGHT),
        Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, Content)

    local DragArea = Create("TextButton", {
        Name = "DragArea",
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Active = true,
        ZIndex = 0,
    }, Header)
    SearchBox.ZIndex = 3
    MinimizeButton.ZIndex = 3

    local function CreatePage(Name)
        local Page = Create("ScrollingFrame", {
            Name = Name,
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Visible = false,
            Active = true,
            ClipsDescendants = true,
            CanvasPosition = Vector2.zero,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollBarThickness = 4,
            ScrollBarImageColor3 = Colors.Muted,
            ScrollBarImageTransparency = 0.5,
            ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
        }, Body)

        -- No UIPadding here: feature modules position their cards with their own
        -- 12 px offsets and full-width sizes. Padding would double the inset.
        return Page
    end

    local AutoFarmPage = CreatePage("AutoFarmPage")
    local FastAttackPage = CreatePage("FastAttackPage")
    local MiscPage = CreatePage("MiscPage")
    local ShopPage = CreatePage("ShopPage")
    local FruitPage = CreatePage("FruitPage")
    local TeleportPage = CreatePage("TeleportPage")
    local SeaPage = CreatePage("SeaPage")
    local BossesPage = CreatePage("BossesPage")
    local LootPage = CreatePage("LootPage")
    local MasteryPage = CreatePage("MasteryPage")
    local QuestsPage = CreatePage("QuestsPage")
    local RaidsPage = CreatePage("RaidsPage")
    local RacePage = CreatePage("RacePage")
    local EspPage = CreatePage("EspPage")
    local PlayersPage = CreatePage("PlayersPage")
    local ServerPage = CreatePage("ServerPage")
    local CombatPage = CreatePage("CombatPage")
    local ExtrasPage = CreatePage("ExtrasPage")
    local SettingsPage = CreatePage("SettingsPage")

    local ResizeHandle = Create("TextButton", {
        Name = "ResizeHandle",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -4, 1, -4),
        Size = UDim2.fromOffset(20, 20),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Active = true,
        ZIndex = 10,
    }, Main)

    for Index = 1, 3 do
        Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 2 + Index * 2, 0.5, 2 + Index * 2),
            Size = UDim2.fromOffset(8, 1),
            Rotation = -45,
            BackgroundColor3 = Colors.Muted,
            BorderSizePixel = 0,
            ZIndex = 11,
        }, ResizeHandle)
    end

    local ActiveTab = "AutoFarm"
    local Minimized = false
    local ActiveSlider = nil
    local Dragging = false
    local Resizing = false
    local DragStart = nil
    local DragStartPosition = nil
    local ResizeStart = nil
    local ResizeStartSize = nil
    local ExpandedSize = Vector2.new(940, 560)

    local FarmNav = CreateNavItem("Farm", 1, "farm")
    local BossesNav = CreateNavItem("Bosses", 2, "boss")
    local LootNav = CreateNavItem("Loot", 3, "loot")
    local MasteryNav = CreateNavItem("Mastery", 4, "mastery")
    local AttackNav = CreateNavItem("Attack", 5, "farm")
    local CombatNav = CreateNavItem("Combat", 6, "combat")
    local FruitNav = CreateNavItem("Fruit", 7, "fruit")
    local QuestsNav = CreateNavItem("Quests", 8, "quest")
    local RaidsNav = CreateNavItem("Raids", 9, "raid")
    local ShopNav = CreateNavItem("Shop", 10, "shop")
    local TeleportNav = CreateNavItem("Teleport", 11, "teleport")
    local SeaNav = CreateNavItem("Sea", 12, "sea")
    local RaceNav = CreateNavItem("Race", 13, "race")
    local EspNav = CreateNavItem("ESP", 14, "esp")
    local PlayersNav = CreateNavItem("Players", 15, "players")
    local ServerNav = CreateNavItem("Server", 16, "server")
    local ExtrasNav = CreateNavItem("Extras", 17, "extras")
    local MiscNav = CreateNavItem("Misc", 18, "settings")
    local SettingsNav = CreateNavItem("Settings", 19, "settings")

    local TabButtons = {
        AutoFarm = FarmNav,
        Bosses = BossesNav,
        Loot = LootNav,
        Mastery = MasteryNav,
        FastAttack = AttackNav,
        Combat = CombatNav,
        Fruit = FruitNav,
        Quests = QuestsNav,
        Raids = RaidsNav,
        Shop = ShopNav,
        Teleport = TeleportNav,
        Sea = SeaNav,
        Race = RaceNav,
        ESP = EspNav,
        Players = PlayersNav,
        Server = ServerNav,
        Extras = ExtrasNav,
        Misc = MiscNav,
        Settings = SettingsNav,
    }

    local Pages = {
        AutoFarm = AutoFarmPage,
        Bosses = BossesPage,
        Loot = LootPage,
        Mastery = MasteryPage,
        FastAttack = FastAttackPage,
        Combat = CombatPage,
        Fruit = FruitPage,
        Quests = QuestsPage,
        Raids = RaidsPage,
        Shop = ShopPage,
        Teleport = TeleportPage,
        Sea = SeaPage,
        Race = RacePage,
        ESP = EspPage,
        Players = PlayersPage,
        Server = ServerPage,
        Extras = ExtrasPage,
        Misc = MiscPage,
        Settings = SettingsPage,
    }

    local TabMeta = {
        AutoFarm = { Title = "Farm", Icon = "farm" },
        Bosses = { Title = "Bosses", Icon = "boss" },
        Loot = { Title = "Loot", Icon = "loot" },
        Mastery = { Title = "Mastery", Icon = "mastery" },
        FastAttack = { Title = "Attack", Icon = "farm" },
        Combat = { Title = "Combat", Icon = "combat" },
        Fruit = { Title = "Fruit", Icon = "fruit" },
        Quests = { Title = "Quests", Icon = "quest" },
        Raids = { Title = "Raids", Icon = "raid" },
        Shop = { Title = "Shop", Icon = "shop" },
        Teleport = { Title = "Teleport", Icon = "teleport" },
        Sea = { Title = "Sea", Icon = "sea" },
        Race = { Title = "Race", Icon = "race" },
        ESP = { Title = "ESP", Icon = "esp" },
        Players = { Title = "Players", Icon = "players" },
        Server = { Title = "Server", Icon = "server" },
        Extras = { Title = "Extras", Icon = "extras" },
        Misc = { Title = "Misc", Icon = "settings" },
        Settings = { Title = "Settings", Icon = "settings" },
    }

    local function SetPageIcon(Kind)
        for _, Child in ipairs(PageIcon:GetChildren()) do
            if Child:IsA("GuiObject") then
                Child:Destroy()
            end
        end

        DrawIcon(PageIcon, Kind, 18, Colors.Text, UDim2.fromOffset(0, 0))
    end

    local function RefreshTabs()
        for Name, Page in pairs(Pages) do
            Page.Visible = ActiveTab == Name
        end

        for Name, Button in pairs(TabButtons) do
            local IsActive = ActiveTab == Name
            Button.BackgroundTransparency = IsActive and 0 or 1
            Button.BackgroundColor3 = IsActive and Colors.PanelHover or Colors.Panel

            -- .TextColor3 only exists on text classes; reading it from a
            -- Frame raises. Check the class before touching it.
            local Label = Button:FindFirstChild("Label")
            if Label and Label:IsA("TextLabel") then
                Label.TextColor3 = IsActive and Colors.Text or Colors.Muted
            end

            local Highlight = Button:FindFirstChild("Highlight")
            if Highlight and Highlight:IsA("GuiObject") then
                Highlight.Visible = IsActive
            end

            local Icon = Button:FindFirstChild("Icon")
            if Icon then
                for _, Part in ipairs(Icon:GetDescendants()) do
                    if Part:IsA("Frame") then
                        Part.BackgroundColor3 = IsActive and Colors.Text or Colors.Muted
                    elseif Part:IsA("UIStroke") then
                        Part.Color = IsActive and Colors.Text or Colors.Muted
                    end
                end
            end
        end

        local Meta = TabMeta[ActiveTab]
        if Meta then
            PageTitle.Text = Meta.Title
            SetPageIcon(Meta.Icon)
        end
    end

    local RestoreButton = Create("TextButton", {
        Name = "RestoreButton",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Colors.Sidebar,
        BorderSizePixel = 0,
        Text = Brand.Short,
        TextColor3 = Colors.Text,
        TextSize = 15,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
        Visible = false,
        ZIndex = 5,
    }, Main)
    AddCorner(RestoreButton, 16)

    local function GetViewportSize()
        local Viewport = ScreenGui.AbsoluteSize
        if Viewport.X <= 0 or Viewport.Y <= 0 then
            local Camera = workspace.CurrentCamera
            if Camera then
                Viewport = Camera.ViewportSize
            end
        end

        return Viewport
    end

    -- Fit the default window to small screens (phones) instead of overflowing.
    pcall(function()
        local Viewport = GetViewportSize()
        if Viewport.X > 0 and Viewport.Y > 0 then
            local FitWidth = math.min(940, math.max(MIN_WIDTH, Viewport.X - 24))
            local FitHeight = math.min(560, math.max(MIN_HEIGHT, Viewport.Y - 24))
            Main.Size = UDim2.fromOffset(FitWidth, FitHeight)
            Main.Position = UDim2.fromOffset(
                math.max(8, (Viewport.X - FitWidth) / 2),
                math.max(8, (Viewport.Y - FitHeight) / 2)
            )
            ExpandedSize = Vector2.new(FitWidth, FitHeight)
        end
    end)


    -- Search hides cards that contain no matching label text; clearing restores them.
    local HiddenBySearch = {}

    local function CardMatches(Card, Query)
        if Card:IsA("TextLabel") or Card:IsA("TextButton") or Card:IsA("TextBox") then
            local Text = Card.Text
            if type(Text) == "string" and string.find(string.lower(Text), Query, 1, true) then
                return true
            end
        end

        if Card:IsA("UIStroke") or Card:IsA("UICorner") or Card:IsA("UIPadding")
            or Card:IsA("UIListLayout") or Card:IsA("UIGradient") then
            return false
        end

        for _, Child in ipairs(Card:GetChildren()) do
            if CardMatches(Child, Query) then
                return true
            end
        end

        return false
    end

    local function ApplySearch(RawQuery)
        local Page = Pages[ActiveTab]
        if not Page then
            return
        end

        local Query = string.lower(RawQuery or "")
        Query = string.gsub(Query, "^%s+", "")
        Query = string.gsub(Query, "%s+$", "")

        for Card, WasVisible in pairs(HiddenBySearch) do
            if Card.Parent then
                Card.Visible = WasVisible
            end
        end
        HiddenBySearch = {}

        if Query == "" then
            return
        end

        for _, Card in ipairs(Page:GetChildren()) do
            if Card:IsA("GuiObject") and Card.Visible and not CardMatches(Card, Query) then
                HiddenBySearch[Card] = Card.Visible
                Card.Visible = false
            end
        end
    end

    SearchInput:GetPropertyChangedSignal("Text"):Connect(function()
        ApplySearch(SearchInput.Text)
    end)

    local function SetActiveTab(Name)
        ActiveTab = Name
        -- A slider on the page we are leaving must not keep receiving drags.
        ActiveSlider = nil
        SearchInput.Text = ""
        ApplySearch("")
        RefreshTabs()
    end

    FarmNav.MouseButton1Click:Connect(function()
        SetActiveTab("AutoFarm")
    end)

    AttackNav.MouseButton1Click:Connect(function()
        SetActiveTab("FastAttack")
    end)

    BossesNav.MouseButton1Click:Connect(function()
        SetActiveTab("Bosses")
    end)

    LootNav.MouseButton1Click:Connect(function()
        SetActiveTab("Loot")
    end)

    MasteryNav.MouseButton1Click:Connect(function()
        SetActiveTab("Mastery")
    end)

    QuestsNav.MouseButton1Click:Connect(function()
        SetActiveTab("Quests")
    end)

    RaidsNav.MouseButton1Click:Connect(function()
        SetActiveTab("Raids")
    end)

    RaceNav.MouseButton1Click:Connect(function()
        SetActiveTab("Race")
    end)

    EspNav.MouseButton1Click:Connect(function()
        SetActiveTab("ESP")
    end)

    PlayersNav.MouseButton1Click:Connect(function()
        SetActiveTab("Players")
    end)

    ServerNav.MouseButton1Click:Connect(function()
        SetActiveTab("Server")
    end)

    TeleportNav.MouseButton1Click:Connect(function()
        SetActiveTab("Teleport")
    end)

    SeaNav.MouseButton1Click:Connect(function()
        SetActiveTab("Sea")
    end)

    ExtrasNav.MouseButton1Click:Connect(function()
        SetActiveTab("Extras")
    end)

    MiscNav.MouseButton1Click:Connect(function()
        SetActiveTab("Misc")
    end)

    ShopNav.MouseButton1Click:Connect(function()
        SetActiveTab("Shop")
    end)

    CombatNav.MouseButton1Click:Connect(function()
        SetActiveTab("Combat")
    end)

    FruitNav.MouseButton1Click:Connect(function()
        SetActiveTab("Fruit")
    end)

    SettingsNav.MouseButton1Click:Connect(function()
        SetActiveTab("Settings")
    end)

    local function RefreshIdentity()
        local Player = LocalPlayer
        if Player then
            PlayerName.Text = Player.DisplayName ~= "" and Player.DisplayName or Player.Name
            PlayerStatus.Text = "@" .. Player.Name
        end
    end

    RefreshIdentity()
    if LocalPlayer then
        -- Registered with the cache, so a reload tears this handler down with
        -- the window. Without this it kept firing into a destroyed tree.
        pcall(function()
            KeepConnection(LocalPlayer:GetPropertyChangedSignal("DisplayName"):Connect(RefreshIdentity))
        end)
    end

    local function SetMinimized(Value)
        local ShouldMinimize = Value == true
        if Minimized == ShouldMinimize then
            return
        end

        if ShouldMinimize then
            local CurrentSize = Main.AbsoluteSize
            if CurrentSize.X >= MIN_WIDTH and CurrentSize.Y >= MIN_HEIGHT then
                ExpandedSize = CurrentSize
            end

            Minimized = true
            Sidebar.Visible = false
            Content.Visible = false
            ResizeHandle.Visible = false
            RestoreButton.Visible = true
            RestoreButton.Text = Brand.Short

            Main.Size = UDim2.fromOffset(MINIMIZED_SIZE, MINIMIZED_SIZE)
            MainCorner.CornerRadius = UDim.new(0, 16)
        else
            Minimized = false
            Main.Size = UDim2.fromOffset(ExpandedSize.X, ExpandedSize.Y)
            Sidebar.Visible = true
            Content.Visible = true
            ResizeHandle.Visible = true
            RestoreButton.Visible = false
            MainCorner.CornerRadius = UDim.new(0, 14)

            local Viewport = GetViewportSize()
            local CurrentPosition = Main.AbsolutePosition
            local NewX = math.clamp(
                CurrentPosition.X,
                8,
                math.max(8, Viewport.X - ExpandedSize.X - 8)
            )
            local NewY = math.clamp(
                CurrentPosition.Y,
                8,
                math.max(8, Viewport.Y - ExpandedSize.Y - 8)
            )
            Main.Position = UDim2.fromOffset(NewX, NewY)
        end
    end

    local function IsPrimaryInput(Input)
        return Input.UserInputType == Enum.UserInputType.MouseButton1
            or Input.UserInputType == Enum.UserInputType.Touch
    end

    local function IsPointerMove(Input)
        return Input.UserInputType == Enum.UserInputType.MouseMovement
            or Input.UserInputType == Enum.UserInputType.Touch
    end

    local function GetPointer(Input)
        return Vector2.new(Input.Position.X, Input.Position.Y)
    end

    -- The minimised bubble doubles as a drag handle; a small movement threshold
    -- keeps a plain click working as "restore".
    local BubblePressInput = nil
    local BubblePressStart = nil
    local BubblePressPosition = nil
    local BubbleMoved = false

    RestoreButton.InputBegan:Connect(function(Input)
        if not IsPrimaryInput(Input) or not Minimized then
            return
        end

        BubblePressInput = Input
        BubblePressStart = GetPointer(Input)
        BubblePressPosition = Main.AbsolutePosition
        BubbleMoved = false
    end)

    MinimizeButton.MouseButton1Click:Connect(function()
        SetMinimized(true)
    end)

    DragArea.InputBegan:Connect(function(Input)
        if IsPrimaryInput(Input) and not Minimized then
            Dragging = true
            DragStart = GetPointer(Input)
            DragStartPosition = Main.AbsolutePosition
        end
    end)

    ResizeHandle.InputBegan:Connect(function(Input)
        if IsPrimaryInput(Input) and not Minimized then
            Resizing = true
            ResizeStart = GetPointer(Input)
            ResizeStartSize = Main.AbsoluteSize
        end
    end)

    KeepConnection(UserInputService.InputChanged:Connect(function(Input)
        -- ActiveSlider comes from the public SetActiveSlider API, so it is not
        -- guaranteed to be a slider - a stale reference from a torn-down page
        -- would otherwise throw on every pointer move.
        if ActiveSlider
            and type(ActiveSlider) == "table"
            and type(ActiveSlider.SetFromX) == "function"
            and IsPointerMove(Input)
        then
            ActiveSlider.SetFromX(Input.Position.X)
        end

        if BubblePressInput and Minimized and BubblePressStart and BubblePressPosition
            and IsPointerMove(Input) then
            local Delta = GetPointer(Input) - BubblePressStart
            if Delta.Magnitude >= 6 then
                BubbleMoved = true

                local Viewport = GetViewportSize()
                local NewX = math.clamp(
                    BubblePressPosition.X + Delta.X,
                    8,
                    math.max(8, Viewport.X - MINIMIZED_SIZE - 8)
                )
                local NewY = math.clamp(
                    BubblePressPosition.Y + Delta.Y,
                    8,
                    math.max(8, Viewport.Y - MINIMIZED_SIZE - 8)
                )
                Main.Position = UDim2.fromOffset(NewX, NewY)
            end
        end

        if Dragging and DragStart and not Minimized and IsPointerMove(Input) then
            local Delta = GetPointer(Input) - DragStart
            local Viewport = GetViewportSize()
            local NewX = math.clamp(
                DragStartPosition.X + Delta.X,
                8,
                math.max(8, Viewport.X - Main.AbsoluteSize.X - 8)
            )
            local NewY = math.clamp(
                DragStartPosition.Y + Delta.Y,
                8,
                math.max(8, Viewport.Y - Main.AbsoluteSize.Y - 8)
            )
            Main.Position = UDim2.fromOffset(NewX, NewY)
        end

        if Resizing and ResizeStart and ResizeStartSize and not Minimized and IsPointerMove(Input) then
            local Delta = GetPointer(Input) - ResizeStart
            local Viewport = GetViewportSize()
            local AvailableWidth = math.max(
                MIN_WIDTH,
                Viewport.X - Main.AbsolutePosition.X - 8
            )
            local AvailableHeight = math.max(
                MIN_HEIGHT,
                Viewport.Y - Main.AbsolutePosition.Y - 8
            )

            local NewWidth = math.clamp(
                ResizeStartSize.X + Delta.X,
                MIN_WIDTH,
                math.min(MAX_WIDTH, AvailableWidth)
            )
            local NewHeight = math.clamp(
                ResizeStartSize.Y + Delta.Y,
                MIN_HEIGHT,
                math.min(MAX_HEIGHT, AvailableHeight)
            )

            ExpandedSize = Vector2.new(NewWidth, NewHeight)
            Main.Size = UDim2.fromOffset(NewWidth, NewHeight)
        end
    end))

    KeepConnection(UserInputService.InputEnded:Connect(function(Input)
        local IsBubbleRelease = BubblePressInput ~= nil
            and (
                (BubblePressInput.UserInputType == Enum.UserInputType.MouseButton1
                    and Input.UserInputType == Enum.UserInputType.MouseButton1)
                or (BubblePressInput.UserInputType == Enum.UserInputType.Touch
                    and Input.UserInputType == Enum.UserInputType.Touch)
            )

        if IsBubbleRelease then
            local WasDragged = BubbleMoved
            BubblePressInput = nil
            BubblePressStart = nil
            BubblePressPosition = nil
            BubbleMoved = false

            if not WasDragged then
                SetMinimized(false)
            end
        end

        if IsPrimaryInput(Input) then
            ActiveSlider = nil
            Dragging = false
            Resizing = false
            DragStart = nil
            ResizeStart = nil
            ResizeStartSize = nil
        end
    end))

    RefreshTabs()

    return {
        ScreenGui = ScreenGui,
        Main = Main,
        Sidebar = Sidebar,
        Content = Content,
        Body = Body,
        Header = Header,
        AutoFarmPage = AutoFarmPage,
        FastAttackPage = FastAttackPage,
        MiscPage = MiscPage,
        ShopPage = ShopPage,
        FruitPage = FruitPage,
        TeleportPage = TeleportPage,
        SeaPage = SeaPage,
        BossesPage = BossesPage,
        LootPage = LootPage,
        MasteryPage = MasteryPage,
        QuestsPage = QuestsPage,
        RaidsPage = RaidsPage,
        RacePage = RacePage,
        EspPage = EspPage,
        PlayersPage = PlayersPage,
        ServerPage = ServerPage,
        CombatPage = CombatPage,
        ExtrasPage = ExtrasPage,
        SettingsPage = SettingsPage,
        Colors = Colors,
        Create = Create,
        AddCorner = AddCorner,
        AddStroke = AddStroke,
        KeepConnection = KeepConnection,
        Cache = UICache,
        NewCache = NewPageCache,
        SetActiveTab = SetActiveTab,
        SetMinimized = SetMinimized,
        SetActiveSlider = function(Slider)
            ActiveSlider = Slider
        end,
    }
end

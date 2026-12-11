-- ESP.lua | Highlights for players, enemies and ground fruits.
-- Uses Instance.new("Highlight") rather than drawing boxes every frame: one
-- Highlight per target costs the renderer almost nothing, needs no Heartbeat
-- loop, and is destroyed the moment its target leaves or the toggle goes off.
-- A pool keeps re-scans cheap: existing targets keep their Highlight, only new
-- and stale ones are created or destroyed.

return function(Context)

    -- CoreGui access can be denied by the executor. game:GetService("CoreGui")
    -- raises there, which used to abort the whole highlight pass inside a pcall
    -- and leave ESP silently showing nothing. Resolve once, with a fallback.
    local function ResolveGuiParent()
        local Ok, Parent = pcall(function()
            return Context.CoreGui or game:GetService("CoreGui")
        end)
        if Ok and Parent then
            return Parent
        end

        local Player = Context.LocalPlayer
            or (game:GetService("Players") and game:GetService("Players").LocalPlayer)
        if Player then
            local Gui = Player:FindFirstChild("PlayerGui")
                or Player:WaitForChild("PlayerGui", 10)
            if Gui then
                return Gui
            end
        end

        return nil
    end

    local GuiParent = ResolveGuiParent()
    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.EspPage
    local Cache = UI.NewCache("ESP")
    local Movement = Context.Movement
    local State = Context.State
    local Generation = Context.Generation
    local Workspace = Context.Workspace or workspace
    local LocalPlayer = Context.LocalPlayer

    -- Mobile budget: each target costs a Highlight (and a BillboardGui when
    -- names are on), so a hard cap keeps draw calls and GUI instances bounded.
    local MAX_TARGETS = 60
    local SCAN_INTERVAL = 1

    local Options = {
        Players = false,
        Enemies = false,
        Fruits = false,
        Names = false,
    }

    -- Target Instance -> Highlight. Cleared wholesale on destroy.
    local Highlights = Cache:TrackTable({})
    local NameTags = Cache:TrackTable({})

    -- ---------------------------------------------------------------- cards

    local HEADER = Create("Frame", {
        Name = "EspHeader",
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 0, 58),
        BackgroundColor3 = Colors.Panel,
        BorderSizePixel = 0,
    }, Page)
    AddCorner(HEADER, 8)
    AddStroke(HEADER, Colors.Border, 0.35)
    Cache:Track(HEADER)

    Create("TextLabel", {
        Position = UDim2.fromOffset(12, 8),
        Size = UDim2.new(1, -24, 0, 16),
        BackgroundTransparency = 1,
        Text = "Highlight ESP",
        TextColor3 = Colors.Text,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, HEADER)

    local Summary = Create("TextLabel", {
        Name = "EspSummary",
        Position = UDim2.fromOffset(12, 26),
        Size = UDim2.new(1, -24, 0, 14),
        BackgroundTransparency = 1,
        Text = "All off · no targets tracked",
        TextColor3 = Colors.Muted,
        TextSize = 9.5,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, HEADER)

    -- Forward declared: the toggle handlers below call these, but the bodies are
    -- defined after the cards exist. Locals, not globals, so they cannot leak.
    local Refresh
    local SeedFruits

    local function MakeToggle(Index, Key, Title, Subtitle, Color)
        local Row = Create("Frame", {
            Name = "Esp_" .. Key,
            Position = UDim2.fromOffset(12, 80 + (Index - 1) * 46),
            Size = UDim2.new(1, -24, 0, 40),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
        }, Page)
        AddCorner(Row, 8)
        Cache:Track(Row)

        -- colour swatch doubles as the enable state
        local Swatch = Create("Frame", {
            Position = UDim2.fromOffset(12, 14),
            Size = UDim2.fromOffset(12, 12),
            BackgroundColor3 = Color,
            BackgroundTransparency = 0.65,
            BorderSizePixel = 0,
        }, Row)
        AddCorner(Swatch, 3)

        Create("TextLabel", {
            Position = UDim2.fromOffset(32, 5),
            Size = UDim2.new(1, -100, 0, 15),
            BackgroundTransparency = 1,
            Text = Title,
            TextColor3 = Colors.Text,
            TextSize = 11,
            Font = Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        Create("TextLabel", {
            Position = UDim2.fromOffset(32, 21),
            Size = UDim2.new(1, -100, 0, 12),
            BackgroundTransparency = 1,
            Text = Subtitle,
            TextColor3 = Colors.Muted,
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Row)

        local Toggle = Create("TextButton", {
            Name = "Toggle",
            Position = UDim2.new(1, -60, 0.5, -11),
            Size = UDim2.fromOffset(48, 22),
            BackgroundColor3 = Colors.PanelHover,
            BorderSizePixel = 0,
            Text = "OFF",
            TextColor3 = Colors.Muted,
            TextSize = 9.5,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = false,
        }, Row)
        AddCorner(Toggle, 6)

        local function Paint()
            local On = Options[Key]
            Toggle.Text = On and "ON" or "OFF"
            Toggle.TextColor3 = On and Colors.Text or Colors.Muted
            Swatch.BackgroundTransparency = On and 0 or 0.65
        end

        Toggle.MouseButton1Click:Connect(function()
            Options[Key] = not Options[Key]
            Paint()
            -- Seed and refresh once on enable; the loop handles the rest.
            if Options.Fruits then
                SeedFruits()
            end
            Refresh()
        end)

        Paint()
    end

    MakeToggle(1, "Players", "Players", "Cyan outline around other players", Color3.fromRGB(110, 200, 235))
    MakeToggle(2, "Enemies", "Enemies", "Red outline around mobs in Workspace.Enemies", Color3.fromRGB(225, 105, 105))
    MakeToggle(3, "Fruits", "Ground fruits", "Gold outline around spawned devil fruits", Color3.fromRGB(230, 190, 100))
    MakeToggle(4, "Names", "Name labels", "Billboard name above tracked enemies", Color3.fromRGB(220, 220, 230))

    -- ---------------------------------------------------------------- target finding

    local function RootOf(Character)
        if not Character then
            return nil
        end
        return Character:FindFirstChild("HumanoidRootPart")
    end

    local function LocalRoot()
        if Movement and Movement.GetRoot then
            local Root = Movement.GetRoot()
            if Root then
                return Root
            end
        end
        return RootOf(LocalPlayer.Character)
    end

    local function IsFruit(Instance)
        local Fruit = string.match(Instance.Name, "^.-%-(.+)$")
        if not Fruit then
            return false
        end
        return Instance:FindFirstChild("Handle") ~= nil
    end

    -- Fruits spawn as direct children of Workspace, so tracking them with
    -- ChildAdded/ChildRemoved costs nothing per frame. The old approach walked
    -- every descendant of the map on a timer, which on mobile meant tens of
    -- thousands of instances copied several times a second.
    local Fruits = Cache:TrackTable({})
    local Seeded = false

    local function AddFruit(Item)
        if Item == nil or Fruits[Item] then
            return
        end
        if IsFruit(Item) then
            Fruits[Item] = Item.Name
        end
    end

    -- One bounded pass to pick up fruits that already existed before we loaded.
    SeedFruits = function()
        if Seeded then
            return
        end
        Seeded = true
        local Children = Workspace:GetChildren()
        for Index = 1, #Children do
            if Index > 500 then
                break
            end
            AddFruit(Children[Index])
        end
    end

    Cache:Bind(Workspace.ChildAdded, function(Item)
        if Options.Fruits then
            AddFruit(Item)
        end
    end)

    Cache:Bind(Workspace.ChildRemoved, function(Item)
        Fruits[Item] = nil
    end)

    local function Collect()
        local Targets = {}
        local Count = 0

        local function Add(Instance, Color, Label)
            if Count >= MAX_TARGETS or Instance == nil then
                return
            end
            Count = Count + 1
            Targets[Instance] = { Color = Color, Label = Label }
        end

        if Options.Players then
            local Others = game:GetService("Players"):GetPlayers()
            for Index = 1, #Others do
                local Player = Others[Index]
                if Player ~= LocalPlayer and Player.Character then
                    Add(Player.Character, Color3.fromRGB(110, 200, 235), Player.Name)
                end
            end
        end

        if Options.Enemies or Options.Names then
            local Container = Workspace:FindFirstChild("Enemies")
            if Container then
                local Children = Container:GetChildren()
                for Index = 1, #Children do
                    local Enemy = Children[Index]
                    if Enemy:FindFirstChildOfClass("Humanoid") or Enemy:FindFirstChild("HumanoidRootPart") then
                        Add(Enemy, Color3.fromRGB(225, 105, 105), Enemy.Name)
                    end
                end
            end
        end

        if Options.Fruits then
            SeedFruits()
            for Item, Name in pairs(Fruits) do
                if Count >= MAX_TARGETS then
                    break
                end
                if Item.Parent == Workspace then
                    Add(Item, Color3.fromRGB(230, 190, 100), Name)
                else
                    -- Parent went nil between the ChildRemoved and this pass.
                    Fruits[Item] = nil
                end
            end
        end

        return Targets
    end

    -- ---------------------------------------------------------------- render

    local function DestroyTag(Instance)
        local Tag = NameTags[Instance]
        if Tag then
            pcall(function()
                Tag:Destroy()
            end)
            NameTags[Instance] = nil
        end
    end

    Refresh = function()
        -- Nothing enabled and nothing still highlighted: no work at all.
        if not Options.Players and not Options.Enemies and not Options.Fruits and not Options.Names then
            if next(Highlights) == nil then
                Summary.Text = "All off · no targets tracked"
                return
            end
        end

        local Ok, Targets = pcall(Collect)
        if not Ok then
            Summary.Text = "Scan failed: " .. tostring(Targets)
            return
        end

        -- Drop highlights whose target is gone or no longer wanted.
        for Target, Highlight in pairs(Highlights) do
            if Targets[Target] == nil or Target.Parent == nil then
                pcall(function()
                    Highlight:Destroy()
                end)
                Highlights[Target] = nil
                DestroyTag(Target)
            end
        end

        local Added = 0
        for Target, Info in pairs(Targets) do
            local Existing = Highlights[Target]
            if Existing == nil then
                local OkNew, Highlight = pcall(function()
                    local New = Instance.new("Highlight")
                    New.Name = "OPINTHESP"
                    New.Adornee = Target
                    New.FillColor = Info.Color
                    New.FillTransparency = 0.75
                    New.OutlineColor = Info.Color
                    New.OutlineTransparency = 0.1
                    New.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    New.Parent = GuiParent
                    return New
                end)
                if OkNew and Highlight then
                    Highlights[Target] = Highlight
                    Added = Added + 1
                end
            end

            if Options.Names and Info.Label and NameTags[Target] == nil then
                local OkTag, Tag = pcall(function()
                    local Part = Target:FindFirstChild("HumanoidRootPart") or Target:FindFirstChild("Handle")
                    if not Part then
                        return nil
                    end
                    local Billboard = Instance.new("BillboardGui")
                    Billboard.Name = "OPINTHTAG"
                    Billboard.Adornee = Part
                    Billboard.Size = UDim2.fromOffset(120, 22)
                    Billboard.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
                    Billboard.AlwaysOnTop = true
                    Billboard.MaxDistance = 2000
                    local Label = Instance.new("TextLabel")
                    Label.Size = UDim2.fromScale(1, 1)
                    Label.BackgroundTransparency = 1
                    Label.Text = Info.Label
                    Label.TextColor3 = Color3.fromRGB(235, 235, 242)
                    Label.TextStrokeTransparency = 0.3
                    Label.TextSize = 12
                    Label.Font = Enum.Font.GothamSemibold
                    Label.Parent = Billboard
                    Billboard.Parent = GuiParent
                    return Billboard
                end)
                if OkTag and Tag then
                    NameTags[Target] = Tag
                end
            elseif not Options.Names then
                DestroyTag(Target)
            end
        end

        local Total = 0
        for _ in pairs(Highlights) do
            Total = Total + 1
        end

        local Active = {}
        if Options.Players then
            Active[#Active + 1] = "players"
        end
        if Options.Enemies then
            Active[#Active + 1] = "enemies"
        end
        if Options.Fruits then
            Active[#Active + 1] = "fruits"
        end

        if #Active == 0 then
            Summary.Text = "All off · no targets tracked"
        else
            Summary.Text = string.format("%d tracked · %s on%s", Total, table.concat(Active, ", "),
                Added > 0 and (" · " .. Added .. " new") or "")
        end
    end

    -- Turning names off should release the billboards immediately.
    Cache:OnDestroy(function()
        Options.Names = false
    end)

    -- One scan loop, rate limited per pass; it stops when the cache dies.
    Cache:Every(SCAN_INTERVAL, function()
        if State.Generation ~= Generation or Page.Parent == nil then
            return
        end
        Refresh()
    end)

    Cache:OnDestroy(function()
        for Target, Highlight in pairs(Highlights) do
            pcall(function()
                Highlight:Destroy()
            end)
            Highlights[Target] = nil
        end
        for Target, Tag in pairs(NameTags) do
            pcall(function()
                Tag:Destroy()
            end)
            NameTags[Target] = nil
        end
        Cache.Clear(Highlights)
        Cache.Clear(NameTags)
    end)
end

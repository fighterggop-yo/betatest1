-- Blox Fruits | Shared Tool Equipment and Mouse Input
-- Provides actual simulated left-click input for action-gated movement.

return function(Context)
    local LocalPlayer = Context.LocalPlayer

    local function GetToolCategory(Tool)
        if not Tool or not Tool:IsA("Tool") then
            return nil
        end

        local Tooltip = ""
        pcall(function()
            Tooltip = Tool.ToolTip
        end)

        Tooltip = string.lower(tostring(Tooltip or ""))

        if Tooltip == "melee" or Tooltip == "sword" or Tooltip == "gun" then
            return string.upper(string.sub(Tooltip, 1, 1)) .. string.sub(Tooltip, 2)
        end

        if Tooltip == "blox fruit" or Tooltip == "demon fruit" then
            return "Blox Fruit"
        end

        if Tooltip == "" and string.lower(Tool.Name) == "combat" then
            return "Melee"
        end

        return nil
    end

    local function FindTool(Category)
        local Character = LocalPlayer.Character
        local Backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
            or LocalPlayer:FindFirstChild("Backpack")

        if not Character or not Backpack then
            return nil
        end

        -- Prefer the already-equipped matching tool.
        for _, Tool in ipairs(Character:GetChildren()) do
            if Tool:IsA("Tool") and GetToolCategory(Tool) == Category then
                return Tool
            end
        end

        for _, Tool in ipairs(Backpack:GetChildren()) do
            if Tool:IsA("Tool") and GetToolCategory(Tool) == Category then
                return Tool
            end
        end

        return nil
    end

    local function Equip(Category)
        local Character = LocalPlayer.Character
        local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
        local Tool = FindTool(Category)

        if not Character or not Humanoid or not Tool then
            return nil
        end

        if Tool.Parent ~= Character then
            local Success = pcall(function()
                Humanoid:EquipTool(Tool)
            end)

            if not Success or Tool.Parent ~= Character then
                return nil
            end
        end

        return Tool
    end

    local function GetExecutorFunction(Name)
        local Env = _G

        if type(getgenv) == "function" then
            local Success, Result = pcall(getgenv)
            if Success and type(Result) == "table" then
                Env = Result
            end
        end

        local Candidate = Env[Name]
        if type(Candidate) == "function" then
            return Candidate
        end

        Candidate = _G[Name]
        if type(Candidate) == "function" then
            return Candidate
        end

        return nil
    end

    local function ClickMouse1(Tool)
        local Character = LocalPlayer.Character
        if not Tool or not Tool:IsA("Tool") or Tool.Parent ~= Character then
            return false, "Melee tool is not equipped"
        end

        -- Some executors expose a focus check. Do not send input to another app.
        local IsRobloxActive = GetExecutorFunction("isrbxactive")
        if IsRobloxActive then
            local FocusSuccess, IsActive = pcall(IsRobloxActive)
            if FocusSuccess and IsActive == false then
                return false, "Roblox window is not focused"
            end
        end

        -- Preferred executor API: one complete left mouse click, not Tool:Activate().
        local Mouse1Click = GetExecutorFunction("mouse1click")
        if Mouse1Click then
            local Success, ErrorMessage = pcall(Mouse1Click)
            if Success then
                return true, "mouse1click"
            end
            warn(Context.Brand.Tag .. " mouse1click failed: " .. tostring(ErrorMessage))
        end

        -- Compatible fallback: explicitly send a press followed by a release.
        local Mouse1Press = GetExecutorFunction("mouse1press")
        local Mouse1Release = GetExecutorFunction("mouse1release")
        if Mouse1Press and Mouse1Release then
            local PressSuccess, PressError = pcall(Mouse1Press)
            if PressSuccess then
                task.wait(0.08)
                local ReleaseSuccess, ReleaseError = pcall(Mouse1Release)
                if ReleaseSuccess then
                    return true, "mouse1press/mouse1release"
                end
                return false, "mouse1release failed: " .. tostring(ReleaseError)
            end
            -- A failed press must not be reported as a click.
            return false, "mouse1press failed: " .. tostring(PressError)
        end

        -- Official Roblox virtual-input fallback, when available to this runtime.
        local UserInputService = game:GetService("UserInputService")
        local CreateSuccess, VirtualInput = pcall(function()
            return UserInputService:CreateVirtualInput()
        end)

        if CreateSuccess and VirtualInput then
            local Position = UserInputService:GetMouseLocation()
            local PressSuccess, PressError = pcall(function()
                VirtualInput:SendMouseButton(
                    Position,
                    Enum.UserInputType.MouseButton1,
                    true,
                    0
                )
            end)

            if PressSuccess then
                task.wait(0.08)
                local ReleaseSuccess, ReleaseError = pcall(function()
                    VirtualInput:SendMouseButton(
                        Position,
                        Enum.UserInputType.MouseButton1,
                        false,
                        0
                    )
                end)

                if ReleaseSuccess then
                    return true, "VirtualInput:SendMouseButton"
                end

                return false, "virtual mouse release failed: " .. tostring(ReleaseError)
            end

            return false, "virtual mouse press failed: " .. tostring(PressError)
        end

        return false,
            "No mouse input API available; executor must provide mouse1click or mouse1press/mouse1release"
    end

    return {
        GetToolCategory = GetToolCategory,
        FindTool = FindTool,
        Equip = Equip,
        ClickMouse1 = ClickMouse1,
    }
end

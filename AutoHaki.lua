-- Blox Fruits | Automatic Armament Haki (Buso)

return function(Context)
    local LocalPlayer = Context.LocalPlayer
    local CommF = Context.CommF
    local State = Context.State
    local Config = Context.Config
    local Generation = Context.Generation

    local RETRY_DELAY = 5
    local CHECK_INTERVAL = 0.5
    local NextAttemptAt = 0

    local function HasBuso(Character)
        if not Character or not Character.Parent then
            return false
        end

        -- This is the character marker commonly used by Blox Fruits scripts
        -- to detect whether Armament Haki is already active.
        return Character:FindFirstChild("HasBuso") ~= nil
    end

    local function TryEnableBuso()
        local Character = LocalPlayer.Character
        if not Character or not Character:FindFirstChildOfClass("Humanoid") then
            return
        end

        if HasBuso(Character) or os.clock() < NextAttemptAt then
            return
        end

        -- Buso is requested only while its active marker is absent.
        -- Rate-limit retries in case the player has not unlocked Haki or
        -- the server does not accept the request at this moment.
        NextAttemptAt = os.clock() + RETRY_DELAY

        local Success, Result = pcall(function()
            return CommF:InvokeServer("Buso")
        end)

        if not Success then
            State.AutoHakiLastError = tostring(Result)
            warn(Context.Brand.Tag .. " Auto Haki request failed: " .. tostring(Result))
            return
        end

        State.AutoHakiLastError = nil
    end

    task.spawn(function()
        while State.Generation == Generation do
            if Config.AutoHakiEnabled then
                local Success, ErrorMessage = pcall(TryEnableBuso)
                if not Success then
                    State.AutoHakiLastError = tostring(ErrorMessage)
                end
            end

            task.wait(CHECK_INTERVAL)
        end
    end)
end

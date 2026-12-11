-- Cache.lua | Lifecycle owner.
-- Tracks Instances and Connections created by one feature, so a reload or a
-- disable tears everything down in a single call. Repeated script loads would
-- otherwise stack signal handlers and leave orphaned GUIs behind.

return function(Context)
    local Cache = {}
    Cache.__index = Cache

    -- RBXScriptConnection exposes Disconnect; Instances expose Destroy.
    -- typeof() is the only safe way to tell them apart: reading `.Disconnect`
    -- from an Instance raises "Disconnect is not a valid member of ScreenGui"
    -- in Roblox, which used to crash the very first Track() call.
    local function Classify(Thing)
        local ThingType = type(Thing)
        if ThingType ~= "table" and ThingType ~= "userdata" then
            return nil
        end

        local Ok, Kind = pcall(function()
            return typeof(Thing)
        end)

        if Ok then
            if Kind == "RBXScriptConnection" then
                return "connection"
            elseif Kind == "Instance" then
                return "instance"
            end
        end

        -- Plain Lua / no typeof(): probe the member, but defensively.
        local Probed, HasDisconnect = pcall(function()
            return type(Thing.Disconnect) == "function"
        end)
        if Probed and HasDisconnect then
            return "connection"
        end
        return "instance"
    end

    function Cache.New(Name)
        return setmetatable({
            Name = Name or "Cache",
            Instances = {},
            Connections = {},
            Callbacks = {},
            Destroyed = false,
        }, Cache)
    end

    -- Register something now and forget it once it is destroyed.
    function Cache:Track(Thing)
        if self.Destroyed or Thing == nil then
            return Thing
        end

        local Kind = Classify(Thing)
        if Kind == "connection" then
            self.Connections[#self.Connections + 1] = Thing
        elseif Kind == "instance" then
            self.Instances[#self.Instances + 1] = Thing
        end

        return Thing
    end

    -- Run this when the cache is destroyed (e.g. stop a loop, clear a table).
    function Cache:OnDestroy(Callback)
        if type(Callback) ~= "function" then
            return Callback
        end

        if self.Destroyed then
            pcall(Callback)
        else
            self.Callbacks[#self.Callbacks + 1] = Callback
        end

        return Callback
    end

    -- ---------------------------------------------------------------- tables

    -- Clearing a table releases the references inside it so the garbage
    -- collector can reclaim them. Table.clear does this in one C call; the
    -- fallback loops when the executor's Lua is older.
    function Cache.Clear(Table)
        if type(Table) ~= "table" then
            return Table
        end
        if type(table.clear) == "function" then
            table.clear(Table)
            return Table
        end
        for Key in next, Table do
            Table[Key] = nil
        end
        return Table
    end

    -- A table that is emptied when the cache is destroyed: use this for
    -- per-frame state (tracked mobs, cached targets) so it does not grow.
    function Cache:TrackTable(Table)
        if type(Table) == "table" then
            self:OnDestroy(function()
                Cache.Clear(Table)
            end)
        end
        return Table
    end

    -- ---------------------------------------------------------------- signals

    -- Connect and track in one call: Bind(Humanoid.Died, Handler).
    function Cache:Bind(Signal, Handler)
        if self.Destroyed or Signal == nil or type(Handler) ~= "function" then
            return nil
        end
        local Ok, Connection = pcall(function()
            return Signal:Connect(Handler)
        end)
        if not Ok or Connection == nil then
            return nil
        end
        return self:Track(Connection)
    end

    -- ---------------------------------------------------------------- timing

    -- Returns a function that is true at most once per Interval seconds.
    -- Wrap it around expensive handlers (ChildAdded, Heartbeat, InputBegan)
    -- so a burst of events runs the body once instead of dozens of times.
    function Cache:Guard(Interval)
        local Wait = tonumber(Interval) or 0
        local Last = 0
        return function()
            if self.Destroyed then
                return false
            end
            local Now = os.clock()
            if Now - Last < Wait then
                return false
            end
            Last = Now
            return true
        end
    end

    -- Named debounce: same name shares one window, so several call sites can
    -- rate-limit one job (e.g. "rescan").
    function Cache:Debounce(Name, Interval)
        self.Timers = self.Timers or {}
        local Wait = tonumber(Interval) or 0
        local Now = os.clock()
        local Last = self.Timers[Name]
        if Last and Now - Last < Wait then
            return false
        end
        self.Timers[Name] = Now
        return true
    end

    -- A loop that stops when this cache is destroyed, without leaving a
    -- coroutine parked on task.wait. Returns a stop function.
    function Cache:Every(Interval, Callback)
        if self.Destroyed or type(Callback) ~= "function" then
            return function() end
        end

        local Wait = tonumber(Interval) or 1
        local Stopped = false

        local function Stop()
            Stopped = true
        end

        self:OnDestroy(Stop)

        task.spawn(function()
            while not Stopped and not self.Destroyed do
                local Ok, Err = pcall(Callback)
                if not Ok then
                    warn("[cache:" .. tostring(self.Name) .. "] " .. tostring(Err))
                    Stopped = true
                end
                if Stopped or self.Destroyed then
                    break
                end
                -- Sleep in chunks no larger than 0.25s. Destroy still takes
                -- effect quickly, but a 2.5s scan wakes 10 times instead of 25,
                -- which matters on a phone where every scheduler wake costs.
                local Step = math.min(0.25, Wait)
                -- Never let the chunk shrink to 0: task.wait(0) would spin.
                if Step < 0.05 then
                    Step = 0.05
                end
                local Elapsed = 0
                while Elapsed < Wait and not Stopped and not self.Destroyed do
                    task.wait(Step)
                    Elapsed = Elapsed + Step
                end
            end
        end)

        return Stop
    end

    -- Idempotent: calling it twice is safe, which matters on hot reloads.
    function Cache:Destroy()
        if self.Destroyed then
            return false
        end
        self.Destroyed = true

        local Callbacks = self.Callbacks
        local Connections = self.Connections
        local Instances = self.Instances
        self.Callbacks = {}
        self.Connections = {}
        self.Instances = {}
        self.Timers = nil

        -- Reverse order so later-created things go first.
        for Index = #Callbacks, 1, -1 do
            pcall(Callbacks[Index])
        end

        for Index = #Connections, 1, -1 do
            local Connection = Connections[Index]
            pcall(function()
                Connection:Disconnect()
            end)
        end

        for Index = #Instances, 1, -1 do
            local Object = Instances[Index]
            pcall(function()
                Object:Destroy()
            end)
        end

        return true
    end

    return {
        New = Cache.New,
        Classify = Classify,
        Clear = Cache.Clear,
    }
end

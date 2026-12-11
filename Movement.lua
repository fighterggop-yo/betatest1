-- Blox Fruits | Character Movement and Stable Hover

return function(Context)
    local LocalPlayer = Context.LocalPlayer
    local State = Context.State
    local Generation = Context.Generation
    local CommF = Context.CommF
    local WeaponUtils = Context.WeaponUtils

    -- Entrance shortcuts are enabled only for recognized Sea places.
    -- Sea 1 includes measured Sky 1/Sky 2 portal routes, Whirlpool, and Underwater City.
    -- Sky 2 -> Sky 1 uses the physical portal trigger; it does not assume a reverse Remote.
    local SeaByPlaceId = {
        [2753915549] = 1,
        [85211729168715] = 1,
        [113741252407134] = 1,
        [114279672983750] = 1,
        [4442272183] = 2,
        [79091703265657] = 2,
        [7449423635] = 3,
        [100117331123089] = 3,
    }
    local SeaId = SeaByPlaceId[game.PlaceId]

    -- Route modes are explicit:
    -- Remote: direct requestEntrance teleport, cost is Arrival -> target.
    -- Touch: physical portal, cost is current -> Source + Arrival -> target.
    -- MeleePortal: action gate, same source-aware cost, clear with normal Melee M1.
    -- Underwater City and Whirlpool landings are measured from the user's logger.
    local EntranceRoutes = {
        [1] = {
            {
                Name = "Whirlpool",
                Mode = "Remote",
                Remote = Vector3.new(3864.6879882812, 6.7369995117188, -1926.2139892578),
                Arrival = Vector3.new(3864.688, 8.319, -1926.212),
                ArrivalTolerance = 500,
            },
            {
                Name = "Skylands -> Upper Skylands",
                Mode = "MeleePortal",
                -- Measured lower Skylands portal/cloud clearing point.
                Source = Vector3.new(-4207.001, 1092.881, -372.310),
                SourceCFrame = CFrame.new(
                    -4207.001, 1092.881, -372.310,
                    0.747, 0, -0.665,
                    0, 1, 0,
                    0.665, 0, 0.747
                ),
                SourceTolerance = 25,
                -- Measured position after the cloud barrier is cleared and the game transitions.
                Arrival = Vector3.new(-6023.577, 5469.574, 2203.308),
                ArrivalTolerance = 120,
                MinimumDisplacement = 1000,
                ActivationTimeout = 25,
                AttackInterval = 0.18,
            },
            {
                Name = "Upper Skylands -> Skylands",
                Mode = "Touch",
                -- Captured immediately before the game teleported the character.
                Source = Vector3.new(-6023.423, 5469.574, 2214.820),
                SourceCFrame = CFrame.new(
                    -6023.423, 5469.574, 2214.820,
                    -0.990, 0, 0.141,
                    0, 1, 0,
                    -0.141, 0, -0.990
                ),
                SourceTolerance = 20,
                -- Captured stable position after the portal transition.
                Arrival = Vector3.new(-4166.610, 1092.881, -347.162),
                ArrivalTolerance = 80,
                MinimumDisplacement = 2500,
                ActivationTimeout = 8,
            },
            {
                Name = "Underwater City",
                Mode = "Remote",
                Remote = Vector3.new(61163.8515625, 11.6800079, 1819.7840576),
                Arrival = Vector3.new(61163.883, 5.372, 1819.778),
                ArrivalTolerance = 500,
            },
        },
        [2] = {
            {
                Name = "Dock",
                Mode = "Remote",
                Remote = Vector3.new(2284.9091796875, 15.537796020508, 905.46417236328),
                Arrival = Vector3.new(2284.9091796875, 15.537796020508, 905.46417236328),
                ArrivalTolerance = 1800,
            },
            {
                Name = "Cafe",
                Mode = "Remote",
                Remote = Vector3.new(-286.98596191406, 306.13739013672, 597.89910888672),
                Arrival = Vector3.new(-286.98596191406, 306.13739013672, 597.89910888672),
                ArrivalTolerance = 1800,
            },
            {
                Name = "Ice Castle approach",
                Mode = "Remote",
                Remote = Vector3.new(-6508.5581054688, 89.035003662109, -132.83999633789),
                Arrival = Vector3.new(-6508.5581054688, 89.035003662109, -132.83999633789),
                ArrivalTolerance = 1800,
            },
            {
                Name = "Cursed Ship",
                Mode = "Remote",
                Remote = Vector3.new(923.21301269531, 126.9759979248, 32852.83203125),
                Arrival = Vector3.new(923.21301269531, 126.9759979248, 32852.83203125),
                ArrivalTolerance = 1800,
            },
        },
        [3] = {
            {
                Name = "Mansion",
                Mode = "Remote",
                Remote = Vector3.new(-12463.602539062, 378.32705688477, -7533.0830078125),
                Arrival = Vector3.new(-12463.602539062, 378.32705688477, -7533.0830078125),
                ArrivalTolerance = 1800,
            },
            {
                Name = "Castle on the Sea",
                Mode = "Remote",
                Remote = Vector3.new(-5060.4116210938, 318.50201416016, -3160.2248535156),
                Arrival = Vector3.new(-5060.4116210938, 318.50201416016, -3160.2248535156),
                ArrivalTolerance = 1800,
            },
            {
                Name = "Hydra Island",
                Mode = "Remote",
                Remote = Vector3.new(5650.9477539062, 1017.2747802734, -300.3791809082),
                Arrival = Vector3.new(5650.9477539062, 1017.2747802734, -300.3791809082),
                ArrivalTolerance = 1800,
            },
        },
    }

    local RunService = Context.RunService or game:GetService("RunService")
    local Workspace = Context.Workspace or workspace

    local ActiveTravel = nil
    local ActiveNoclip = nil
    local MovementToken = 0
    local HoverRoot = nil
    local HoverAttachment = nil
    local HoverAlignPosition = nil
    local HoverTarget = nil

    local TRAVEL_ACCELERATION = 900
    local TRAVEL_BRAKING = 900
    local TRAVEL_ARRIVAL_RADIUS = 2
    local TRAVEL_STOP_SPEED = 10
    local HOVER_ACCELERATION = 900

    local function GetRoot()
        local Character = LocalPlayer.Character
        return Character and Character:FindFirstChild("HumanoidRootPart") or nil
    end

    local function GetMassScaledForce(Root, Acceleration)
        local Mass = Root.AssemblyMass
        if type(Mass) ~= "number" or Mass ~= Mass or Mass == math.huge or Mass <= 0 then
            Mass = 70
        end
        Mass = math.clamp(Mass, 1, 1000)
        return math.max(50000, Mass * (Workspace.Gravity + Acceleration) * 1.5)
    end

    local function ReleaseHover()
        if HoverAlignPosition then pcall(function() HoverAlignPosition:Destroy() end) end
        if HoverAttachment then pcall(function() HoverAttachment:Destroy() end) end
        HoverRoot, HoverAttachment, HoverAlignPosition = nil, nil, nil
    end

    local function RestoreTravelNoclip(Session)
        if not Session or Session.Released then return end
        Session.Released = true
        if Session.PreSimulationConnection then
            Session.PreSimulationConnection:Disconnect()
            Session.PreSimulationConnection = nil
        end
        if Session.DescendantAddedConnection then
            Session.DescendantAddedConnection:Disconnect()
            Session.DescendantAddedConnection = nil
        end
        for _, Connection in ipairs(Session.CollisionConnections or {}) do
            pcall(function() Connection:Disconnect() end)
        end
        Session.CollisionConnections = nil

        local Humanoid = Session.Humanoid
        if Humanoid and Humanoid.Parent and Humanoid.Health > 0 then
            if Session.EvaluateStateMachineApplied then
                pcall(function()
                    Humanoid.EvaluateStateMachine = Session.OriginalEvaluateStateMachine
                end)
            end
            if Session.ChangedToPhysics then
                -- Freefall lets the restored state machine choose Running or Swimming from the current environment.
                pcall(function()
                    Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
                end)
            end
        end

        for Part, OriginalCanCollide in pairs(Session.CollisionStates or {}) do
            if Part and Part.Parent then
                pcall(function() Part.CanCollide = OriginalCanCollide end)
            end
        end
        Session.CollisionStates = nil
        if ActiveNoclip == Session then ActiveNoclip = nil end
    end

    -- Keep noclip and the Humanoid-physics override active for the entire public MoveTo call, including gate waits.
    local function EnableTravelNoclip(Character)
        if not Character or not Character.Parent then return nil end
        if ActiveNoclip and not ActiveNoclip.Released then
            RestoreTravelNoclip(ActiveNoclip)
        end
        local Humanoid = Character:FindFirstChildOfClass("Humanoid")
        local Session = {
            Character = Character,
            Humanoid = Humanoid,
            CollisionStates = {},
            CollisionConnections = {},
            Released = false,
        }

        -- Disable the Humanoid's own movement forces/sensors so LinearVelocity remains
        -- the sole movement controller on ground and in Terrain water.
        if Humanoid and Humanoid.Health > 0 then
            local ReadStateMachine, OriginalStateMachine = pcall(function()
                return Humanoid.EvaluateStateMachine
            end)

            if ReadStateMachine and type(OriginalStateMachine) == "boolean" then
                Session.OriginalEvaluateStateMachine = OriginalStateMachine
                if OriginalStateMachine then
                    local Disabled = pcall(function()
                        Humanoid.EvaluateStateMachine = false
                    end)
                    Session.EvaluateStateMachineApplied = Disabled
                else
                    -- Preserve a pre-existing disabled state without forcing another state.
                    Session.EvaluateStateMachineApplied = false
                end
            end

            if OriginalStateMachine ~= false then
                local Changed = pcall(function()
                    Humanoid:ChangeState(Enum.HumanoidStateType.Physics)
                end)
                Session.ChangedToPhysics = Changed
            end
        end

        local function DisablePartCollision(Instance)
            if not Instance:IsA("BasePart") then return end
            if Session.CollisionStates[Instance] ~= nil then return end
            Session.CollisionStates[Instance] = Instance.CanCollide
            if Instance.CanCollide then Instance.CanCollide = false end
            local Connection = Instance:GetPropertyChangedSignal("CanCollide"):Connect(function()
                if not Session.Released and Instance.Parent and Instance.CanCollide then
                    Instance.CanCollide = false
                end
            end)
            table.insert(Session.CollisionConnections, Connection)
        end
        for _, Descendant in ipairs(Character:GetDescendants()) do
            DisablePartCollision(Descendant)
        end
        Session.DescendantAddedConnection = Character.DescendantAdded:Connect(DisablePartCollision)
        -- Reassert before every physics step in case another client script toggles collisions.
        Session.PreSimulationConnection = RunService.PreSimulation:Connect(function()
            if Session.Released then return end
            if not Character.Parent or LocalPlayer.Character ~= Character then
                RestoreTravelNoclip(Session)
                return
            end
            -- Also drops entries whose part is gone, so a long session with
            -- several respawns cannot grow this table without bound.
            for Part in pairs(Session.CollisionStates) do
                if Part == nil or Part.Parent == nil then
                    Session.CollisionStates[Part] = nil
                elseif Part.CanCollide then
                    Part.CanCollide = false
                end
            end

            local Humanoid = Session.Humanoid
            if Humanoid and Humanoid.Parent and Humanoid.Health > 0 then
                if Session.EvaluateStateMachineApplied then
                    local ReadSuccess, IsEnabled = pcall(function()
                        return Humanoid.EvaluateStateMachine
                    end)
                    if ReadSuccess and IsEnabled then
                        pcall(function() Humanoid.EvaluateStateMachine = false end)
                    end
                end
                if Session.ChangedToPhysics then
                    local StateSuccess, CurrentState = pcall(function()
                        return Humanoid:GetState()
                    end)
                    if StateSuccess and CurrentState ~= Enum.HumanoidStateType.Physics then
                        pcall(function()
                            Humanoid:ChangeState(Enum.HumanoidStateType.Physics)
                        end)
                    end
                end
            end
        end)
        ActiveNoclip = Session
        return Session
    end

    local function ReleaseTravel(Travel, StopVelocity)
        if not Travel or Travel.Released then return end
        Travel.Released = true
        if Travel.PreSimulationConnection then
            Travel.PreSimulationConnection:Disconnect()
            Travel.PreSimulationConnection = nil
        end
        if Travel.PostSimulationConnection then
            Travel.PostSimulationConnection:Disconnect()
            Travel.PostSimulationConnection = nil
        end
        if Travel.LinearVelocity then
            pcall(function()
                Travel.LinearVelocity.VectorVelocity = Vector3.zero
                Travel.LinearVelocity:Destroy()
            end)
            Travel.LinearVelocity = nil
        end
        if Travel.AlignOrientation then
            pcall(function() Travel.AlignOrientation:Destroy() end)
            Travel.AlignOrientation = nil
        end
        if Travel.Attachment then
            pcall(function() Travel.Attachment:Destroy() end)
            Travel.Attachment = nil
        end
        if StopVelocity and Travel.Root and Travel.Root.Parent then
            pcall(function() Travel.Root.AssemblyLinearVelocity = Vector3.zero end)
        end
        if ActiveTravel == Travel then ActiveTravel = nil end
    end

    local function CancelTravel()
        MovementToken = MovementToken + 1
        if ActiveTravel then ReleaseTravel(ActiveTravel, true) end
        RestoreTravelNoclip(ActiveNoclip)
    end

    local function Stop()
        CancelTravel()
        HoverTarget = nil
        ReleaseHover()
    end

    local function EnsureHover(Root, Position)
        if HoverRoot ~= Root
            or not HoverAlignPosition
            or not HoverAlignPosition.Parent
            or not HoverAttachment
            or not HoverAttachment.Parent then
            ReleaseHover()
            HoverAttachment = Instance.new("Attachment")
            HoverAttachment.Name = "BFAutoFarmHoverAttachment"
            HoverAttachment.Parent = Root

            HoverAlignPosition = Instance.new("AlignPosition")
            HoverAlignPosition.Name = "BFAutoFarmHover"
            HoverAlignPosition.Mode = Enum.PositionAlignmentMode.OneAttachment
            HoverAlignPosition.Attachment0 = HoverAttachment
            HoverAlignPosition.ApplyAtCenterOfMass = true
            HoverAlignPosition.RigidityEnabled = false
            HoverAlignPosition.MaxForce = GetMassScaledForce(Root, HOVER_ACCELERATION)
            HoverAlignPosition.MaxVelocity = 140
            HoverAlignPosition.Responsiveness = 75
            HoverAlignPosition.Position = Position
            HoverAlignPosition.Parent = Root
            HoverRoot = Root
        else
            HoverAlignPosition.Position = Position
        end
    end

    local function HoldPosition(Target)
        local Position
        if typeof(Target) == "CFrame" then
            Position = Target.Position
        elseif typeof(Target) == "Vector3" then
            Position = Target
        end
        local Root = GetRoot()
        if not Position or not Root or State.Generation ~= Generation then return false end
        HoverTarget = Position
        EnsureHover(Root, Position)
        return true
    end

    local function HoldAltitude(Height)
        local Root = GetRoot()
        if not Root or type(Height) ~= "number" then return false end
        return HoldPosition(Vector3.new(Root.Position.X, Height, Root.Position.Z))
    end

    local function IsMoving()
        return ActiveTravel ~= nil
    end

    local function IsAtRouteArrival(Route, OriginPosition)
        local CurrentRoot = GetRoot()
        if not CurrentRoot or not CurrentRoot.Parent then
            return nil
        end

        local LandingDistance = (CurrentRoot.Position - Route.Arrival).Magnitude
        local TravelledDistance = (CurrentRoot.Position - OriginPosition).Magnitude
        local MinimumDisplacement = Route.MinimumDisplacement or math.min(
            150,
            math.max(5, (OriginPosition - Route.Arrival).Magnitude * 0.1)
        )

        if LandingDistance <= (Route.ArrivalTolerance or 1800)
            and TravelledDistance >= MinimumDisplacement then
            return CurrentRoot
        end

        return nil
    end

    -- Shared cancellable physics travel primitive used for portal approach and final travel.
    -- ArrivalCheck lets a physical portal interrupt the approach travel if teleport occurs
    -- before the tween reaches its exact endpoint.
    -- Physics travel: acceleration-limited velocity with distance-based braking.
    -- This never writes HRP.CFrame. Scoped noclip disables CanCollide only while travelling; CanTouch stays intact.
    local function PhysicsMoveTo(Root, Target, Speed, Token, ArrivalCheck)
        local TargetPosition
        if typeof(Target) == "CFrame" then
            TargetPosition = Target.Position
        elseif typeof(Target) == "Vector3" then
            TargetPosition = Target
        end
        if typeof(TargetPosition) ~= "Vector3" or not Root or not Root.Parent then
            return false, GetRoot() or Root, false
        end

        local InitialDistance = (Root.Position - TargetPosition).Magnitude
        if InitialDistance <= 0.05 then return true, Root, false end
        local MoveSpeed = math.clamp(tonumber(Speed) or 160, 40, 180)
        local Timeout = math.clamp(InitialDistance / MoveSpeed * 2.5 + 8, 10, 90)

        local Attachment = Instance.new("Attachment")
        Attachment.Name = "BFAutoFarmTravelAttachment"
        Attachment.Parent = Root

        local LinearVelocity = Instance.new("LinearVelocity")
        LinearVelocity.Name = "BFAutoFarmTravelVelocity"
        LinearVelocity.Attachment0 = Attachment
        LinearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
        LinearVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
        LinearVelocity.ForceLimitsEnabled = true
        LinearVelocity.ForceLimitMode = Enum.ForceLimitMode.Magnitude
        LinearVelocity.MaxForce = GetMassScaledForce(Root, TRAVEL_ACCELERATION)
        LinearVelocity.VectorVelocity = Root.AssemblyLinearVelocity
        LinearVelocity.Parent = Root

        local AlignOrientation
        if typeof(Target) == "CFrame" then
            local OrientationMass = Root.AssemblyMass
            if type(OrientationMass) ~= "number" or OrientationMass ~= OrientationMass or OrientationMass == math.huge then
                OrientationMass = 70
            end
            OrientationMass = math.clamp(OrientationMass, 1, 1000)

            AlignOrientation = Instance.new("AlignOrientation")
            AlignOrientation.Name = "BFAutoFarmTravelOrientation"
            AlignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
            AlignOrientation.Attachment0 = Attachment
            AlignOrientation.RigidityEnabled = false
            AlignOrientation.MaxTorque = math.max(20000, OrientationMass * 10000)
            AlignOrientation.MaxAngularVelocity = math.rad(120)
            AlignOrientation.Responsiveness = 20
            AlignOrientation.CFrame = Target.Rotation
            AlignOrientation.Parent = Root
        end

        local Travel = {
            Root = Root,
            Attachment = Attachment,
            LinearVelocity = LinearVelocity,
            AlignOrientation = AlignOrientation,
            CommandVelocity = Root.AssemblyLinearVelocity,
            Direction = Vector3.zero,
            LastPosition = Root.Position,
            CorrectionSamples = 0,
            CorrectionDetected = false,
            StartedAt = os.clock(),
        }
        ActiveTravel = Travel

        Travel.PreSimulationConnection = RunService.PreSimulation:Connect(function(DeltaTime)
            if Token ~= MovementToken
                or State.Generation ~= Generation
                or ActiveTravel ~= Travel
                or Travel.Released
                or not Root.Parent then
                return
            end

            local Offset = TargetPosition - Root.Position
            local Distance = Offset.Magnitude
            local DesiredVelocity = Vector3.zero
            local Direction = Vector3.zero

            if Distance > TRAVEL_ARRIVAL_RADIUS then
                Direction = Offset.Unit
                local BrakingDistance = math.max(0, Distance - TRAVEL_ARRIVAL_RADIUS)
                local DesiredSpeed = math.min(MoveSpeed, math.sqrt(2 * TRAVEL_BRAKING * BrakingDistance))
                DesiredVelocity = Direction * DesiredSpeed
            end

            local DeltaVelocity = DesiredVelocity - Travel.CommandVelocity
            local MaxDelta = TRAVEL_ACCELERATION * math.max(DeltaTime, 1 / 240)
            if DeltaVelocity.Magnitude > MaxDelta then
                Travel.CommandVelocity = Travel.CommandVelocity + DeltaVelocity.Unit * MaxDelta
            else
                Travel.CommandVelocity = DesiredVelocity
            end
            Travel.Direction = Direction
            LinearVelocity.VectorVelocity = Travel.CommandVelocity
        end)

        -- Inspect actual displacement after physics; do not keep fighting a clear correction.
        Travel.PostSimulationConnection = RunService.PostSimulation:Connect(function(DeltaTime)
            if ActiveTravel ~= Travel or Travel.Released or not Root.Parent then return end
            local CurrentPosition = Root.Position
            local Displacement = CurrentPosition - Travel.LastPosition
            local Direction = Travel.Direction
            local CommandedForwardSpeed = Travel.CommandVelocity:Dot(Direction)

            if Direction.Magnitude > 0.5 and CommandedForwardSpeed > 20 then
                local BackwardThreshold = math.max(1.5, DeltaTime * 15)
                if Displacement:Dot(Direction) < -BackwardThreshold then
                    Travel.CorrectionSamples = Travel.CorrectionSamples + 1
                else
                    Travel.CorrectionSamples = math.max(0, Travel.CorrectionSamples - 1)
                end
                if Travel.CorrectionSamples >= 2 then Travel.CorrectionDetected = true end
            else
                Travel.CorrectionSamples = 0
            end
            Travel.LastPosition = CurrentPosition
        end)

        local Completed, EarlyArrival, InvalidCharacter = false, false, false
        while Token == MovementToken
            and State.Generation == Generation
            and ActiveTravel == Travel
            and not Travel.Released do
            task.wait()

            local CurrentRoot = GetRoot() or Root
            if not Root.Parent or CurrentRoot ~= Root then
                InvalidCharacter = true
                break
            end
            if ArrivalCheck and ArrivalCheck(CurrentRoot) then
                EarlyArrival = true
                break
            end
            if Travel.CorrectionDetected then
                warn(Context.Brand.Tag .. " Travel stopped: backwards position correction detected.")
                break
            end

            local RemainingDistance = (TargetPosition - Root.Position).Magnitude
            local ActualSpeed = Root.AssemblyLinearVelocity.Magnitude
            if RemainingDistance <= TRAVEL_ARRIVAL_RADIUS + 0.5 and ActualSpeed <= TRAVEL_STOP_SPEED then
                Completed = true
                break
            end
            if os.clock() - Travel.StartedAt > Timeout then
                warn(string.format(Context.Brand.Tag .. " Travel timed out (remaining %.1f studs).", RemainingDistance))
                break
            end
        end

        local FinalRoot = GetRoot() or Root
        local WasCancelled = Token ~= MovementToken or State.Generation ~= Generation
        ReleaseTravel(Travel, not EarlyArrival)
        if WasCancelled or InvalidCharacter then return false, GetRoot() or FinalRoot, false end
        if EarlyArrival then return true, GetRoot() or FinalRoot, true end
        return Completed, GetRoot() or FinalRoot, false
    end

    local function SelectEntranceRoute(SourcePosition, TargetPosition)
        local DirectDistance = (SourcePosition - TargetPosition).Magnitude
        local BestCost = DirectDistance
        local BestRoute = nil

        -- Source-aware routes include the required approach to the gate.
        -- Legacy remote routes without Source retain their previous zero-approach model.
        for _, Route in ipairs(EntranceRoutes[SeaId] or {}) do
            local ApproachDistance = Route.Source
                and (SourcePosition - Route.Source).Magnitude
                or 0
            local RemainingDistance = (Route.Arrival - TargetPosition).Magnitude
            local RouteCost = ApproachDistance + RemainingDistance

            if RouteCost < BestCost then
                BestCost = RouteCost
                BestRoute = Route
            end
        end

        return BestRoute, DirectDistance, BestCost
    end

    local function WaitForRouteArrival(Route, OriginPosition, Root, Token, Timeout)
        local Deadline = os.clock() + (Timeout or 2.5)

        repeat
            local ArrivedRoot = IsAtRouteArrival(Route, OriginPosition)
            if ArrivedRoot then
                return ArrivedRoot, true, false
            end

            if Token ~= MovementToken or State.Generation ~= Generation then
                return GetRoot() or Root, false, true
            end

            if os.clock() >= Deadline then
                break
            end

            task.wait(0.1)
        until false

        return GetRoot() or Root, false, false
    end

    local function TryEntranceShortcut(Root, TargetPosition, Token, Speed)
        if not SeaId then
            return Root, false, false
        end

        local OriginalPosition = Root.Position
        local Route, DirectDistance, RouteCost =
            SelectEntranceRoute(OriginalPosition, TargetPosition)

        if not Route then
            return Root, false, false
        end

        local RouteOrigin = Route.Source or OriginalPosition

        -- Always approach a measured source before invoking a position-checked remote
        -- or entering a physical portal.
        if Route.Source then
            local SourceDistance = (Root.Position - Route.Source).Magnitude

            if SourceDistance > 0.05 then
                local ArrivalCheck
                if Route.Mode == "Touch" or Route.Mode == "MeleePortal" then
                    ArrivalCheck = function()
                        return IsAtRouteArrival(Route, RouteOrigin) ~= nil
                    end
                end

                local ReachedSource, NewRoot, ArrivedDuringApproach =
                    PhysicsMoveTo(Root, Route.SourceCFrame or CFrame.new(Route.Source), Speed, Token, ArrivalCheck)

                Root = NewRoot or GetRoot() or Root

                if ArrivedDuringApproach then
                    return Root, true, false
                end

                if not ReachedSource then
                    return Root, false,
                        Token ~= MovementToken or State.Generation ~= Generation
                end
            end

            Root = GetRoot() or Root
            if not Root or not Root.Parent then
                return Root, false, false
            end

            -- The portal can fire just after the approach travel completes.
            -- Check for that race before requiring the root to remain at Source.
            if Route.Mode == "Touch" or Route.Mode == "MeleePortal" then
                local AlreadyArrived = IsAtRouteArrival(Route, RouteOrigin)
                if AlreadyArrived then
                    return AlreadyArrived, true, false
                end
            end

            local RemainingToSource = (Root.Position - Route.Source).Magnitude
            if RemainingToSource > (Route.SourceTolerance or 20) then
                warn(string.format(
                    Context.Brand.Tag .. " %s source approach rejected (%.1f studs); using direct travel",
                    Route.Name,
                    RemainingToSource
                ))
                return Root, false, false
            end
        end

        -- Sky 1 -> Sky 2 is a cloud-clear gate: use the equipped Melee Tool's
        -- simulated left mouse input so the game receives its normal M1 input path.
        -- Do not use FastAttack's NPC-only RegisterAttack/RegisterHit batch here.
        if Route.Mode == "MeleePortal" then
            if not WeaponUtils then
                warn(Context.Brand.Tag .. " Melee portal unavailable: WeaponUtils not initialized")
                return Root, false, false
            end

            local Tool = WeaponUtils.Equip("Melee")
            if not Tool then
                warn(Context.Brand.Tag .. " Melee portal unavailable: no Melee tool could be equipped")
                return Root, false, false
            end

            local Deadline = os.clock() + (Route.ActivationTimeout or 25)
            local AttackInterval = math.clamp(tonumber(Route.AttackInterval) or 0.18, 0.12, 0.5)
            local NextAttack = 0
            local NextEquipAttempt = 0
            local ReportedInputBackend = false
            local LastClickError = nil

            warn(Context.Brand.Tag .. " Sky portal: clearing clouds with simulated left mouse clicks")

            repeat
                local ArrivedRoot = IsAtRouteArrival(Route, RouteOrigin)
                if ArrivedRoot then
                    return ArrivedRoot, true, false
                end

                if Token ~= MovementToken or State.Generation ~= Generation then
                    return GetRoot() or Root, false, true
                end

                local Character = LocalPlayer.Character
                if (not Tool or Tool.Parent ~= Character) and os.clock() >= NextEquipAttempt then
                    Tool = WeaponUtils.Equip("Melee")
                    NextEquipAttempt = os.clock() + 0.5
                end

                if Tool and Tool.Parent == Character and os.clock() >= NextAttack then
                    local Clicked, ClickResult = WeaponUtils.ClickMouse1(Tool)
                    if Clicked then
                        if not ReportedInputBackend then
                            warn(Context.Brand.Tag .. " Sky M1 input backend: " .. tostring(ClickResult))
                            ReportedInputBackend = true
                        end
                        LastClickError = nil
                        NextAttack = os.clock() + AttackInterval
                    else
                        -- Do not spam the same diagnostic every attack cycle.
                        if LastClickError ~= ClickResult then
                            warn(Context.Brand.Tag .. " Melee portal click failed: " .. tostring(ClickResult))
                            LastClickError = ClickResult
                        end
                        if ClickResult == "Melee tool is not equipped" then
                            Tool = nil
                        end
                        NextAttack = os.clock() + 0.5
                    end
                end

                task.wait(0.04)
            until os.clock() >= Deadline

            local ArrivedRoot = IsAtRouteArrival(Route, RouteOrigin)
            if ArrivedRoot then
                return ArrivedRoot, true, false
            end

            warn(string.format(
                Context.Brand.Tag .. " Sky 1 -> Sky 2 cloud gate did not teleport within %.1fs; using direct travel",
                Route.ActivationTimeout or 25
            ))
            return GetRoot() or Root, false, false
        end

        -- Sky 2 -> Sky 1 is a physical portal: entering the measured trigger point
        -- lets the game perform the transition. No unverified Remote argument is sent.
        if Route.Mode == "Touch" then
            local ArrivedRoot, Arrived, WasCancelled = WaitForRouteArrival(
                Route,
                RouteOrigin,
                Root,
                Token,
                Route.ActivationTimeout or 8
            )

            if Arrived then
                return ArrivedRoot, true, false
            end

            if not WasCancelled then
                warn(string.format(
                    Context.Brand.Tag .. " %s did not activate within %.1fs; using direct travel",
                    Route.Name,
                    Route.ActivationTimeout or 8
                ))
            end

            return ArrivedRoot, false, WasCancelled
        end

        -- Direct Remote shortcuts have no physical Source; their route cost is Arrival -> target.
        if Route.Mode ~= "Remote" then
            warn(Context.Brand.Tag .. " Unsupported entrance route mode: " .. tostring(Route.Mode))
            return Root, false, false
        end

        if not CommF or not CommF:IsA("RemoteFunction") then
            return Root, false, false
        end

        local Success, Result = pcall(function()
            return CommF:InvokeServer("requestEntrance", Route.Remote)
        end)

        if not Success then
            warn(Context.Brand.Tag .. " requestEntrance " .. Route.Name .. " failed: " .. tostring(Result))
            return GetRoot() or Root, false, false
        end

        local ArrivedRoot, Arrived, WasCancelled = WaitForRouteArrival(
            Route,
            RouteOrigin,
            Root,
            Token,
            2.5
        )

        if not Arrived and not WasCancelled then
            warn(string.format(
                Context.Brand.Tag .. " requestEntrance %s failed landing validation (direct %.1f, route %.1f); using direct travel",
                Route.Name,
                DirectDistance,
                RouteCost
            ))
        end

        return ArrivedRoot, Arrived, WasCancelled
    end

    local function MoveTo(Target, Speed, HoldAfter)
        local PreserveOrientation = typeof(Target) == "CFrame"
        if typeof(Target) == "Vector3" then
            Target = CFrame.new(Target)
        end
        if typeof(Target) ~= "CFrame" then return false, "Invalid destination" end
        if State.Generation ~= Generation then return false, "Stale generation" end
        local Root = GetRoot()
        if not Root then return false, "Character unavailable" end

        CancelTravel()
        local Token = MovementToken
        HoverTarget = nil
        ReleaseHover()

        local NoclipSession = EnableTravelNoclip(Root.Parent)
        local Success, Result, Detail = xpcall(function()
            -- Keep one session across route approach, gate activation, and final travel.
            local RoutedRoot, _, WasCancelled =
                TryEntranceShortcut(Root, Target.Position, Token, Speed)
            if WasCancelled or Token ~= MovementToken or State.Generation ~= Generation then
                return false, "Cancelled"
            end
            Root = RoutedRoot or GetRoot() or Root
            if not Root or not Root.Parent then return false, "Character unavailable" end

            local Distance = (Root.Position - Target.Position).Magnitude
            if Distance <= 0.05 then
                if HoldAfter == true then HoldPosition(Target) end
                return true
            end

            local TravelTarget = PreserveOrientation and Target or Target.Position
            local Completed, FinalRoot = PhysicsMoveTo(Root, TravelTarget, Speed, Token)
            Root = FinalRoot or GetRoot() or Root
            if Token ~= MovementToken or State.Generation ~= Generation then
                return false, "Cancelled"
            end
            if Completed and HoldAfter == true and Root and Root.Parent then
                HoldPosition(Target)
            end
            return Completed
        end, function(Error)
            if debug and type(debug.traceback) == "function" then
                return debug.traceback(tostring(Error), 2)
            end
            return tostring(Error)
        end)

        if not Success and ActiveTravel then ReleaseTravel(ActiveTravel, true) end
        RestoreTravelNoclip(NoclipSession)
        if not Success then
            warn(Context.Brand.Tag .. " MoveTo failed:\\n" .. tostring(Result))
            return false, "Movement error"
        end
        return Result, Detail
    end

    local HoverConnection = RunService.PreSimulation:Connect(function()
        if State.Generation ~= Generation or not HoverTarget then return end
        local Root = GetRoot()
        if not Root then return end
        EnsureHover(Root, HoverTarget)
        if HoverAlignPosition then HoverAlignPosition.Position = HoverTarget end
    end)

    local CharacterConnection = LocalPlayer.CharacterAdded:Connect(Stop)
    if type(Context.KeepUIConnection) == "function" then
        Context.KeepUIConnection(CharacterConnection)
        Context.KeepUIConnection(HoverConnection)
    else
        HoverConnection:Disconnect()
    end

    State.StopMovement = Stop

    return {
        MoveTo = MoveTo,
        Stop = Stop,
        HoldPosition = HoldPosition,
        HoldAltitude = HoldAltitude,
        ReleaseHover = ReleaseHover,
        GetRoot = GetRoot,
        GetSeaId = function() return SeaByPlaceId[game.PlaceId] end,
        IsMoving = IsMoving,
    }
end

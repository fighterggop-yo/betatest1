-- Blox Fruits | Ground-aware Cluster Bring

return function(Context)
    local Enemies = Context.Enemies
    local Workspace = Context.Workspace or workspace
    local LocalPlayer = Context.LocalPlayer
    local State = Context.State
    local EnemyUtils = Context.EnemyUtils

    -- One anchor plus nine gathered NPCs matches the 10-target attack batch.
    local FIRST_SEEN_DELAY = 0.40
    local BRING_INTERVAL = 0.40
    local VERIFY_DELAY = 0.65
    local BRING_RETRY_COOLDOWN = 1.0
    local MAX_MOVES_PER_PASS = 4
    local MAX_GROUND_HEIGHT_DIFFERENCE = 12
    local DESTINATION_TOLERANCE = 7
    local VERIFY_TOLERANCE = 7
    local MAX_GROUP_TARGETS = 9
    local MAX_SLOT_GROUND_PROBES = 3
    local ATTACK_RANGE_MARGIN = 2
    local SPAWN_GROUND_RETRY_INTERVAL = 3

    local GroundParams = RaycastParams.new()
    GroundParams.FilterType = Enum.RaycastFilterType.Exclude
    GroundParams.IgnoreWater = false
    pcall(function()
        GroundParams.RespectCanCollide = true
    end)

    local LastBringAt = 0

    -- Weak model keys avoid retaining NPC instances after they are removed.
    local FirstSeenAt = setmetatable({}, { __mode = "k" })
    local LastMovedAt = setmetatable({}, { __mode = "k" })
    local PendingMoves = setmetatable({}, { __mode = "k" })
    local FailedUntil = setmetatable({}, { __mode = "k" })
    local SlotsByModel = setmetatable({}, { __mode = "k" })
    local SlotOwners = {}
    local SpawnGroundCache = setmetatable({}, { __mode = "k" })
    local PendingBringTargets = setmetatable({}, { __mode = "k" })
    local RejectedBringTargets = setmetatable({}, { __mode = "k" })

    -- These maps control LOCK only. FastAttack always receives the full target list.
    State.BringPendingTargets = PendingBringTargets
    State.BringRejectedTargets = RejectedBringTargets

    local function GetHumanoid(Model)
        return Model and Model:FindFirstChildOfClass("Humanoid") or nil
    end

    local function GetRoot(Model)
        if not Model then
            return nil
        end

        local Root = Model:FindFirstChild("HumanoidRootPart") or Model.PrimaryPart
        return Root and Root:IsA("BasePart") and Root or nil
    end

    -- ReceiveAge is not a reliable client-side ownership gate. A hard pre-check
    -- can reject server-simulated NPCs before PivotTo is even attempted.
    -- Only anchored assemblies are rejected here; bounded position verification
    -- below decides whether the move survives server reconciliation.
    local function IsAssemblyMovable(Root)
        if not Root or not Root.Parent then
            return false
        end

        local Success, AssemblyRoot = pcall(function()
            return Root.AssemblyRootPart or Root
        end)

        return Success
            and AssemblyRoot ~= nil
            and AssemblyRoot.Parent ~= nil
            and not AssemblyRoot.Anchored
    end
    local function IsAlive(Model, Name)
        if not Model or not Model:IsA("Model") or Model.Name ~= Name then
            return false
        end

        local Humanoid = GetHumanoid(Model)
        return Humanoid ~= nil and Humanoid.Health > 0 and GetRoot(Model) ~= nil
    end

    local function UpdateGroundFilter()
        local Excluded = { Enemies }
        local Character = LocalPlayer and LocalPlayer.Character
        if Character then
            Excluded[#Excluded + 1] = Character
        end
        GroundParams.FilterDescendantsInstances = Excluded
    end

    local function GetGroundAt(Position, ReferenceY)
        local Origin = Vector3.new(
            Position.X,
            ReferenceY + 18,
            Position.Z
        )
        local Result = Workspace:Raycast(
            Origin,
            Vector3.new(0, -80, 0),
            GroundParams
        )

        if not Result or Result.Material == Enum.Material.Water then
            return nil
        end

        return Result.Position
    end

    local function GetRootClearance(Model, Root, Humanoid)
        local Success, BoxCFrame, BoxSize = pcall(function()
            return Model:GetBoundingBox()
        end)

        if Success and typeof(BoxCFrame) == "CFrame" and typeof(BoxSize) == "Vector3" then
            local ModelBottomY = BoxCFrame.Position.Y - BoxSize.Y * 0.5
            local Clearance = Root.Position.Y - ModelBottomY
            if Clearance > 0 then
                return math.clamp(Clearance, 1.5, 8)
            end
        end

        return math.clamp(
            (tonumber(Humanoid.HipHeight) or 0) + Root.Size.Y * 0.5 + 0.5,
            2,
            8
        )
    end

    local function GetCachedSpawnGround(Model, SpawnOrigin, Now)
        local Cached = SpawnGroundCache[Model]
        if Cached and Cached.Origin == SpawnOrigin then
            if Cached.Ground then
                return Cached.Ground
            end

            -- A failed raycast may mean the spawn terrain is not streamed yet.
            if Now - Cached.CheckedAt < SPAWN_GROUND_RETRY_INTERVAL then
                return nil
            end
        end

        local Ground = GetGroundAt(SpawnOrigin, SpawnOrigin.Y)
        SpawnGroundCache[Model] = {
            Origin = SpawnOrigin,
            Ground = Ground,
            CheckedAt = Now,
        }
        return Ground
    end

    -- Solve the horizontal cross-section of the two 3D spheres at the NPC's
    -- expected grounded root height. Radial distance is solved continuously.
    local function GetIntersectionSlot(
        AttackOrigin,
        AttackRange,
        AttackGroundY,
        SpawnOrigin,
        SpawnSphereRadius,
        RootClearance,
        SlotIndex,
        SlotCount
    )
        local TargetY = AttackGroundY + RootClearance + 0.5
        local SafeAttackRadius = math.max(0, AttackRange - ATTACK_RANGE_MARGIN)
        local AttackHeight = TargetY - AttackOrigin.Y
        local SpawnHeight = TargetY - SpawnOrigin.Y

        local AttackRadiusSquared = SafeAttackRadius * SafeAttackRadius - AttackHeight * AttackHeight
        local SpawnRadiusSquared = SpawnSphereRadius * SpawnSphereRadius - SpawnHeight * SpawnHeight
        if AttackRadiusSquared <= 0 or SpawnRadiusSquared <= 0 then
            return nil
        end

        local AttackHorizontalRadius = math.sqrt(AttackRadiusSquared)
        local SpawnHorizontalRadius = math.sqrt(SpawnRadiusSquared)
        local MinimumRadius = math.min(
            AttackHorizontalRadius * 0.5,
            SpawnHorizontalRadius * 0.5
        )
        if MinimumRadius <= 1 then
            return nil
        end

        local OffsetX = SpawnOrigin.X - AttackOrigin.X
        local OffsetZ = SpawnOrigin.Z - AttackOrigin.Z
        local CenterDistance = math.sqrt(OffsetX * OffsetX + OffsetZ * OffsetZ)
        local BaseAngle = CenterDistance > 0.001 and math.atan2(OffsetZ, OffsetX) or 0

        local FullCircle = false
        local HalfAngle = math.pi

        if CenterDistance <= 0.001
            or CenterDistance + MinimumRadius <= SpawnHorizontalRadius then
            FullCircle = true
        else
            -- If the player is inside the spawn cross-section, directions
            -- must fit the minimum-spacing ring. Otherwise, rays must enter
            -- the spawn sphere before reaching the safe attack boundary.
            local BoundaryRadius = CenterDistance <= SpawnHorizontalRadius
                and MinimumRadius
                or AttackHorizontalRadius

            local CosLimit = (
                CenterDistance * CenterDistance
                + BoundaryRadius * BoundaryRadius
                - SpawnHorizontalRadius * SpawnHorizontalRadius
            ) / (2 * CenterDistance * BoundaryRadius)

            if CosLimit > 1.0001 then
                return nil
            end

            if CosLimit <= -1 then
                FullCircle = true
            else
                HalfAngle = math.acos(math.clamp(CosLimit, -1, 1))
            end
        end

        local RelativeAngle
        if FullCircle then
            RelativeAngle = (SlotIndex - 1) * (2 * math.pi / SlotCount)
        else
            local SlotFraction = SlotCount <= 1
                and 0.5
                or (SlotIndex - 1) / (SlotCount - 1)
            RelativeAngle = (SlotFraction * 2 - 1) * HalfAngle
        end

        local Projection = CenterDistance * math.cos(RelativeAngle)
        local PerpendicularSquared = math.max(
            0,
            CenterDistance * CenterDistance - Projection * Projection
        )
        local Discriminant = SpawnHorizontalRadius * SpawnHorizontalRadius
            - PerpendicularSquared
        if Discriminant < -0.01 then
            return nil
        end

        local RootDiscriminant = math.sqrt(math.max(0, Discriminant))
        local EntryDistance = Projection - RootDiscriminant
        local ExitDistance = Projection + RootDiscriminant
        local Radius = math.max(MinimumRadius, EntryDistance, 0)

        if Radius > ExitDistance + 0.05
            or Radius > AttackHorizontalRadius + 0.05 then
            return nil
        end

        local Angle = BaseAngle + RelativeAngle
        return Vector3.new(
            AttackOrigin.X + math.cos(Angle) * Radius,
            TargetY,
            AttackOrigin.Z + math.sin(Angle) * Radius
        )
    end

    local function GetSafeDestination(
        AttackOrigin,
        AttackRange,
        AttackGroundY,
        ProposedPosition,
        SpawnOrigin,
        SpawnSphereRadius,
        SourceGround,
        RootClearance
    )
        if typeof(SpawnOrigin) ~= "Vector3"
            or typeof(ProposedPosition) ~= "Vector3"
            or not SourceGround then
            return nil
        end

        if SpawnOrigin.Y < SourceGround.Y + 0.5
            or math.abs(SourceGround.Y - AttackGroundY) > MAX_GROUND_HEIGHT_DIFFERENCE then
            return nil
        end

        local Ground = GetGroundAt(ProposedPosition, AttackOrigin.Y)
        if not Ground
            or math.abs(Ground.Y - AttackGroundY) > MAX_GROUND_HEIGHT_DIFFERENCE then
            return nil
        end

        local Destination = Vector3.new(
            ProposedPosition.X,
            Ground.Y + RootClearance + 0.5,
            ProposedPosition.Z
        )

        -- Final 3D checks remain authoritative after snapping to real terrain.
        if (Destination - SpawnOrigin).Magnitude > SpawnSphereRadius then
            return nil
        end

        if (Destination - AttackOrigin).Magnitude > AttackRange then
            return nil
        end

        return Destination
    end

    local function ReleaseSlot(Model)
        local Slot = SlotsByModel[Model]
        if Slot then
            if SlotOwners[Slot] == Model then
                SlotOwners[Slot] = nil
            end
            SlotsByModel[Model] = nil
        end
    end

    local function GetSlot(
        Model,
        Root,
        Humanoid,
        SpawnOrigin,
        SourceGround,
        AttackOrigin,
        AttackRange,
        AttackGroundY,
        SpawnSphereRadius
    )
        local RootClearance = GetRootClearance(Model, Root, Humanoid)
        local GroundProbesUsed = 0

        local Existing = SlotsByModel[Model]
        if Existing and SlotOwners[Existing] == Model then
            local ProposedPosition = GetIntersectionSlot(
                AttackOrigin,
                AttackRange,
                AttackGroundY,
                SpawnOrigin,
                SpawnSphereRadius,
                RootClearance,
                Existing,
                MAX_GROUP_TARGETS
            )

            local Destination = nil
            if ProposedPosition then
                GroundProbesUsed = GroundProbesUsed + 1
                Destination = GetSafeDestination(
                    AttackOrigin,
                    AttackRange,
                    AttackGroundY,
                    ProposedPosition,
                    SpawnOrigin,
                    SpawnSphereRadius,
                    SourceGround,
                    RootClearance
                )
            end

            if Destination then
                return Existing, Destination
            end

            ReleaseSlot(Model)
        end

        local Options = {}
        for Index = 1, MAX_GROUP_TARGETS do
            if not SlotOwners[Index] or SlotOwners[Index] == Model then
                local ProposedPosition = GetIntersectionSlot(
                    AttackOrigin,
                    AttackRange,
                    AttackGroundY,
                    SpawnOrigin,
                    SpawnSphereRadius,
                    RootClearance,
                    Index,
                    MAX_GROUP_TARGETS
                )

                if ProposedPosition then
                    Options[#Options + 1] = {
                        Index = Index,
                        Position = ProposedPosition,
                        TravelDistance = (ProposedPosition - Root.Position).Magnitude,
                    }
                end
            end
        end

        -- Prefer the geometrically closest slot, but only raycast a small
        -- number of candidates instead of probing every formation point.
        table.sort(Options, function(A, B)
            if A.TravelDistance ~= B.TravelDistance then
                return A.TravelDistance < B.TravelDistance
            end
            return A.Index < B.Index
        end)

        local ProbeCount = math.min(MAX_SLOT_GROUND_PROBES - GroundProbesUsed, #Options)
        for OptionIndex = 1, ProbeCount do
            local Option = Options[OptionIndex]
            local Destination = GetSafeDestination(
                AttackOrigin,
                AttackRange,
                AttackGroundY,
                Option.Position,
                SpawnOrigin,
                SpawnSphereRadius,
                SourceGround,
                RootClearance
            )

            if Destination then
                SlotsByModel[Model] = Option.Index
                SlotOwners[Option.Index] = Model
                return Option.Index, Destination
            end
        end

        return nil, nil
    end

    local function VerifyPreviousMove(Model, Root, Now)
        local Pending = PendingMoves[Model]
        if not Pending then
            return false
        end

        if Now - Pending.At < VERIFY_DELAY then
            return true
        end

        PendingMoves[Model] = nil
        PendingBringTargets[Model] = nil

        local RemainingDistance = (Root.Position - Pending.Destination).Magnitude
        local ReachedStep = RemainingDistance <= VERIFY_TOLERANCE

        -- A failed server reconciliation blocks only another Bring attempt.
        -- FastAttack still hits this NPC; LOCK skips it briefly so a local freeze
        -- cannot hide the server-corrected position.
        if not ReachedStep then
            FailedUntil[Model] = Now + BRING_RETRY_COOLDOWN
            RejectedBringTargets[Model] = Now + BRING_RETRY_COOLDOWN
            ReleaseSlot(Model)
            return false
        end

        RejectedBringTargets[Model] = nil
        return false
    end

    local function CleanupSlots(Name)
        for Model in pairs(SlotsByModel) do
            local Humanoid = GetHumanoid(Model)
            local Root = GetRoot(Model)
            local SpawnOrigin = EnemyUtils.GetSpawnOrigin(Model)

            if Model.Parent ~= Enemies
                or Model.Name ~= Name
                or not Humanoid
                or Humanoid.Health <= 0
                or not Root
                or not SpawnOrigin then
                PendingMoves[Model] = nil
                PendingBringTargets[Model] = nil
                RejectedBringTargets[Model] = nil
                ReleaseSlot(Model)
            end
        end
    end

    local function Bring(Name, Anchor, ConfiguredSphereRadius, MaxTargets, ConfiguredAttackRange)
        local Now = os.clock()
        if Now - LastBringAt < BRING_INTERVAL then
            return 0
        end

        if type(Name) ~= "string" or Name == "" then
            return 0
        end

        local AnchorRoot = GetRoot(Anchor)
        local Character = LocalPlayer and LocalPlayer.Character
        local AttackRoot = Character and Character:FindFirstChild("HumanoidRootPart")
        if not AnchorRoot or not AnchorRoot.Parent or not IsAlive(Anchor, Name)
            or not AttackRoot or not AttackRoot.Parent then
            return 0
        end

        LastBringAt = Now

        local SpawnSphereRadius = math.clamp(tonumber(ConfiguredSphereRadius) or 200, 30, 1000)
        local AttackRange = math.clamp(tonumber(ConfiguredAttackRange) or 60, 55, 65)
        local TargetLimit = math.clamp(
            math.floor(tonumber(MaxTargets) or MAX_GROUP_TARGETS),
            1,
            MAX_GROUP_TARGETS
        )

        -- Match FastAttack:GetTargets exactly: its range is measured from the
        -- player's current HumanoidRootPart, not from the anchor's spawn point.
        local AttackOrigin = AttackRoot.Position
        UpdateGroundFilter()

        local AttackGround = GetGroundAt(AttackOrigin, AttackOrigin.Y)
        if not AttackGround then
            return 0
        end

        -- The anchor remains the first attack target. Other NPCs are spread
        -- around the player inside the actual attack sphere.
        -- If a recently moved candidate becomes the anchor, keep its LOCK guard
        -- until the same position verification completes; never filter its hits.
        if PendingMoves[Anchor] then
            VerifyPreviousMove(Anchor, AnchorRoot, Now)
        else
            PendingBringTargets[Anchor] = nil
        end
        ReleaseSlot(Anchor)
        CleanupSlots(Name)

        local Candidates = {}

        for _, Model in ipairs(EnemyUtils.GetAlive(Name)) do
            if Model ~= Anchor then
                local Humanoid = GetHumanoid(Model)
                local Root = GetRoot(Model)
                local SpawnOrigin = EnemyUtils.GetSpawnOrigin(Model)

                if Humanoid and Root and typeof(SpawnOrigin) == "Vector3" then
                    local FirstSeen = FirstSeenAt[Model]
                    if not FirstSeen then
                        FirstSeenAt[Model] = Now
                    elseif Now - FirstSeen >= FIRST_SEEN_DELAY then
                        local WaitingForVerification = VerifyPreviousMove(Model, Root, Now)

                        if not WaitingForVerification
                            and (FailedUntil[Model] or 0) <= Now then
                            -- Prioritize candidates nearest the player's attack area.
                            -- Eligibility is decided by the intersection of the NPC's
                            -- spawn sphere and the player's attack sphere.
                            local CurrentAttackDistance = (Root.Position - AttackOrigin).Magnitude
                            local OriginDistance = (SpawnOrigin - AttackOrigin).Magnitude

                            -- Already-valid attack targets need no movement. The sphere
                            -- intersection test also avoids work for unreachable spawns:
                            -- distance between centers cannot exceed both radii combined.
                            if CurrentAttackDistance > AttackRange
                                and OriginDistance <= SpawnSphereRadius + AttackRange then
                                Candidates[#Candidates + 1] = {
                                    Model = Model,
                                    SpawnOrigin = SpawnOrigin,
                                    OriginDistance = OriginDistance,
                                    Slot = SlotsByModel[Model],
                                    LastMoved = LastMovedAt[Model] or -math.huge,
                                }
                            else
                                ReleaseSlot(Model)
                            end
                        end
                    end
                end
            end
        end

        -- Preserve existing slots first, then prefer candidates whose spawn origins are
        -- closest to the player attack origin. Eligibility is decided by both spheres.
        table.sort(Candidates, function(A, B)
            if (A.Slot ~= nil) ~= (B.Slot ~= nil) then
                return A.Slot ~= nil
            end

            if A.OriginDistance ~= B.OriginDistance then
                return A.OriginDistance < B.OriginDistance
            end

            return A.LastMoved < B.LastMoved
        end)

        local MoveLimit = math.min(TargetLimit, MAX_MOVES_PER_PASS)
        local Moved = 0
        local Processed = 0

        for _, Candidate in ipairs(Candidates) do
            if Processed >= MoveLimit then
                break
            end

            local Model = Candidate.Model
            local Root = GetRoot(Model)
            local Humanoid = GetHumanoid(Model)

            if Model.Parent == Enemies and Root and Humanoid and Humanoid.Health > 0 then
                Processed = Processed + 1
                local SpawnOrigin = Candidate.SpawnOrigin
                local SourceGround = GetCachedSpawnGround(Model, SpawnOrigin, Now)

                if not SourceGround
                    or SpawnOrigin.Y < SourceGround.Y + 0.5
                    or math.abs(SourceGround.Y - AttackGround.Y) > MAX_GROUND_HEIGHT_DIFFERENCE then
                    FailedUntil[Model] = Now + BRING_RETRY_COOLDOWN
                    ReleaseSlot(Model)
                else
                    local Slot, Destination = GetSlot(
                        Model,
                        Root,
                        Humanoid,
                        SpawnOrigin,
                        SourceGround,
                        AttackOrigin,
                        AttackRange,
                        AttackGround.Y,
                        SpawnSphereRadius
                    )

                    if Slot and Destination then
                        -- Move directly to the final validated slot in one PivotTo.
                        -- No intermediate 55-stud / 8-stud steps.
                        local MoveDelta = Destination - Root.Position
                        local MoveDistance = MoveDelta.Magnitude
                        if MoveDistance > DESTINATION_TOLERANCE then
                            local StartPosition = Root.Position

                            if IsAssemblyMovable(Root) then
                                -- Pending status excludes LOCK only, never hit submission.
                                PendingBringTargets[Model] = true

                                local Success = pcall(function()
                                    Model:PivotTo(Model:GetPivot() + MoveDelta)
                                end)

                                if not Success then
                                    Success = pcall(function()
                                        Root.CFrame = Root.CFrame + MoveDelta
                                    end)
                                end

                                if Success then
                                    local MovedAt = os.clock()
                                    PendingBringTargets[Model] = true
                                    PendingMoves[Model] = {
                                        At = MovedAt,
                                        SpawnOrigin = SpawnOrigin,
                                        StartTargetDistance = MoveDistance,
                                        Destination = Destination,
                                        StepDistance = MoveDistance,
                                    }
                                    LastMovedAt[Model] = MovedAt
                                    Moved = Moved + 1
                                else
                                    PendingBringTargets[Model] = nil
                                    FailedUntil[Model] = os.clock() + BRING_RETRY_COOLDOWN
                                    ReleaseSlot(Model)
                                end
                            else
                                FailedUntil[Model] = os.clock() + BRING_RETRY_COOLDOWN
                                ReleaseSlot(Model)
                            end
                        end
                    else
                        FailedUntil[Model] = Now + BRING_RETRY_COOLDOWN
                        ReleaseSlot(Model)
                    end
                end
            end
        end

        return Moved
    end

    return {
        Bring = Bring,
    }
end

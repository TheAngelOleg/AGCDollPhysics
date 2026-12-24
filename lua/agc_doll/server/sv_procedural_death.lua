local config = AGCDoll.Config
local activeDeaths = setmetatable({}, { __mode = "k" })
local npcStumbleEnabled = CreateConVar(
    "agc_doll_npc_stumble",
    "1",
    FCVAR_ARCHIVE,
    "Enable the procedural stumble when an NPC dies."
)
local npcStumbleDuration = CreateConVar(
    "agc_doll_npc_stumble_balance_duration",
    tostring(config.NPCDeathStumbleDuration),
    FCVAR_ARCHIVE,
    "Duration of the procedural NPC death stumble.",
    0.1,
    2
)
local npcLimbStumbleDurationScale = CreateConVar(
    "agc_doll_npc_limb_stumble_duration_scale",
    tostring(config.NPCDeathLimbStumbleDurationScale),
    FCVAR_ARCHIVE,
    "Active death duration multiplier for limb hits (arms/legs).",
    0.1,
    10
)
local npcLimbLegBucklingScale = CreateConVar(
    "agc_doll_npc_limb_leg_buckling_scale",
    tostring(config.NPCDeathLimbLegBucklingScale),
    FCVAR_ARCHIVE,
    "Leg buckling torque scale for leg hits.",
    0,
    5
)
local npcLimbDisableWoundReach = CreateConVar(
    "agc_doll_npc_limb_disable_wound_reach",
    tostring(config.NPCDeathLimbDisableWoundReach),
    FCVAR_ARCHIVE,
    "Disable wound-reach arm animation when NPC is hit in a limb."
)

local function computeAdaptiveDuration(baseDuration, damageAmount, ragdollEntIndex)
    local damageThreshold = math.max(tonumber(config.NPCBalanceHighDamageThreshold) or 1, 0.001)
    local damageScale = 1.0
    if damageAmount >= damageThreshold then
        damageScale = config.NPCBalanceHighDamageScale
    else
        local t = damageAmount / damageThreshold
        damageScale = Lerp(t, config.NPCBalanceLowDamageScale, config.NPCBalanceHighDamageScale)
    end
    
    local variationSeed = math.max(math.floor(tonumber(config.NPCBalanceVariationSeed) or 1), 1)
    local seed = (ragdollEntIndex or 0) % variationSeed
    local variationBase = (seed / variationSeed) * 2 - 1
    local variation = variationBase * config.NPCBalanceReactionVariation
    local variationScale = Lerp(math.abs(variation), 1.0, 
        variation > 0 and config.NPCBalanceDurationScaleMax or config.NPCBalanceDurationScaleMin)
    
    return baseDuration * damageScale * variationScale
end

local function findSpinePhysicsObject(ragdoll, hitObject, coreObject)
    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject)
            and physicsObject ~= hitObject
            and physicsObject ~= coreObject
            and physicsObject:IsMotionEnabled() then
            local boneIndex = ragdoll:TranslatePhysBoneToBone(index)
            if type(boneIndex) == "number" and boneIndex >= 0 then
                local boneName = string.lower(ragdoll:GetBoneName(boneIndex) or "")
                if string.find(boneName, "spine", 1, true)
                    or string.find(boneName, "chest", 1, true) then
                    return physicsObject
                end
            end
        end
    end
end

function AGCDoll.ApplyDeathSpineImpulse(ragdoll, hitObject, coreObject, impact, impulse)
    if impulse:LengthSqr() <= 0 then
        return
    end

    local spineObject = findSpinePhysicsObject(ragdoll, hitObject, coreObject)
    if not IsValid(spineObject) then
        return
    end

    local spineMass = spineObject:GetMass()
    if spineMass <= 0 then
        return
    end

    local spineImpulse = impulse * config.DeathSpineImpulseScale
    local maximum = math.min(
        config.MaxDeathSpineImpulse,
        spineMass * config.MaxImpactVelocityChange
    )
    local impulseLength = spineImpulse:Length()
    if impulseLength > maximum then
        spineImpulse = spineImpulse * (maximum / impulseLength)
    end

    local hitPosition = impact.position
    if hitPosition:DistToSqr(spineObject:GetPos()) > 6400 then
        hitPosition = spineObject:GetPos()
    end
    spineObject:ApplyForceOffset(spineImpulse, hitPosition)
end

local function getFallAxis(ragdoll, impact)
    if not IsValid(ragdoll) or type(impact) ~= "table" then
        return nil
    end

    local force = isvector(impact.force) and impact.force or Vector(0, 0, 0)
    local velocity = isvector(impact.velocity) and impact.velocity or Vector(0, 0, 0)
    local direction = Vector(force.x, force.y, 0)
    if direction:LengthSqr() <= 0.0001 then
        direction = Vector(velocity.x, velocity.y, 0)
    end
    if direction:LengthSqr() <= 0.0001 then
        local forward = ragdoll:GetForward()
        direction = Vector(forward.x, forward.y, 0)
    end
    if direction:LengthSqr() <= 0.0001 then
        return nil
    end

    direction:Normalize()
    local axis = Vector(-direction.y, direction.x, 0)
    axis:Normalize()
    return axis
end

local function getArmDropDirection(ragdoll, index, offset, right)
    local boneIndex = ragdoll:TranslatePhysBoneToBone(index)
    if type(boneIndex) ~= "number" or boneIndex < 0 then
        return 0, false
    end

    local boneName = string.lower(ragdoll:GetBoneName(boneIndex) or "")
    local isUpperArm = string.find(boneName, "upperarm", 1, true) ~= nil
    if not isUpperArm
        and not string.find(boneName, "forearm", 1, true)
        and not string.find(boneName, "hand", 1, true) then
        return 0, false
    end

    return offset:Dot(right) >= 0 and 1 or -1
end

local function steerAngularToTarget(physicsObject, targetAngle, delta)
    if delta <= 0 then return end

    local currentAngle = physicsObject:GetAngles()
    local angleError = (
        currentAngle:Forward():Cross(targetAngle:Forward())
        + currentAngle:Right():Cross(targetAngle:Right())
        + currentAngle:Up():Cross(targetAngle:Up())
    ) * 0.5
    local targetVelocity = physicsObject:WorldToLocalVector(
        angleError * (180 / math.pi) * config.ActiveDeathAngularResponse
    )
    local targetSpeed = targetVelocity:Length()
    if targetSpeed > config.ActiveDeathMaxAngular then
        targetVelocity = targetVelocity * (config.ActiveDeathMaxAngular / targetSpeed)
    end

    local velocityChange = (targetVelocity - physicsObject:GetAngleVelocity())
        * math.Clamp(delta * 8, 0, 1)
    local maxChange = config.ActiveDeathAngularAcceleration * delta
    local changeLength = velocityChange:Length()
    if changeLength > maxChange then
        velocityChange = velocityChange * (maxChange / changeLength)
    end

    physicsObject:AddAngleVelocity(velocityChange)
end

function AGCDoll.StartActiveDeathController(ragdoll, coreObject, impact)
    if not IsValid(ragdoll)
        or not IsValid(coreObject)
        or type(impact) ~= "table" then
        return
    end
    if not impact.isNPC
        or not npcStumbleEnabled:GetBool()
        or impact.hitRegion == "head" then
        return
    end

    AGCDoll.ApplyNPCDeathLegBuckling(ragdoll, impact)

    local balanceState
    local limbHit = (impact.hitRegion == "arm" or impact.hitRegion == "leg")
    local disableWoundReach = npcLimbDisableWoundReach:GetBool()

    if impact.isNPC then
        balanceState = AGCDoll.CreateNPCBalanceState(ragdoll, impact)
        if balanceState then
            balanceState.woundPosition = (disableWoundReach and limbHit) and nil or impact.position
        end
    end

    local axis = getFallAxis(ragdoll, impact)
    if not axis then
        return
    end

    local rootPosition = coreObject:GetPos()
    local right = ragdoll:GetRight()
    local forward = ragdoll:GetForward()
    right:Normalize()
    forward:Normalize()
    local objects = {}
    local woundHand
    local shouldReachWound = impact.isNPC
        and impact.hitRegion ~= "head"
        and not (disableWoundReach and limbHit)
    if shouldReachWound then
        woundHand = AGCDoll.FindNPCWoundHand(ragdoll, impact)
    end
    local woundAnchor = impact.hitObject
    if IsValid(woundAnchor) and IsValid(woundHand) and woundAnchor == woundHand then
        woundAnchor = coreObject
    end
    
    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject)
            and physicsObject:IsMotionEnabled()
            and type(physicsObject.AddAngleVelocity) == "function" then
            local offset = physicsObject:GetPos() - rootPosition
            local armDrop = getArmDropDirection(
                ragdoll,
                index,
                offset,
                right
            )

            if not impact.isNPC then
                objects[#objects + 1] = {
                    physicsObject = physicsObject,
                    angle = physicsObject:GetAngles(),
                    armDrop = armDrop
                }
            end
        end
    end
    
    if IsValid(woundHand) and IsValid(woundAnchor) then
        ragdoll.AGCDollWoundHand = woundHand
        ragdoll.AGCDollWoundArmSide = nil
        for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
            if ragdoll:GetPhysicsObjectNum(index) == woundHand then
                local boneName = AGCDoll.GetPhysicsBoneName
                    and AGCDoll.GetPhysicsBoneName(ragdoll, index)
                ragdoll.AGCDollWoundArmSide = AGCDoll.GetBoneSide
                    and AGCDoll.GetBoneSide(boneName)
                    or nil
                break
            end
        end
        local anchorPos = type(woundAnchor.GetPos) == "function" and woundAnchor:GetPos() or impact.position
        local localWoundOffset = type(woundAnchor.WorldToLocal) == "function"
            and woundAnchor:WorldToLocal(impact.position)
            or (impact.position - anchorPos)
        
        objects[#objects + 1] = {
            physicsObject = woundHand,
            angle = woundHand:GetAngles(),
            armDrop = 0,
            woundAnchor = woundAnchor,
            localWoundOffset = localWoundOffset,
            control = {}
        }
    end
    
    if #objects == 0 and not balanceState then
        return
    end

    local baseDuration = impact.isNPC and npcStumbleDuration:GetFloat() or config.ActiveDeathDuration
    local adaptiveDuration = baseDuration
    
    if impact.damage then
        adaptiveDuration = computeAdaptiveDuration(baseDuration, impact.damage, ragdoll:EntIndex())
    end

    if limbHit then
        local durationScale = impact.isNPC and npcLimbStumbleDurationScale:GetFloat() or 2.0
        adaptiveDuration = adaptiveDuration * durationScale
    end

    activeDeaths[ragdoll] = {
        started = CurTime(),
        duration = adaptiveDuration,
        root = coreObject,
        axis = axis,
        forward = forward,
        objects = objects,
        balanceState = balanceState,
    }
end

-- Cancel an active transition when another system needs control of the ragdoll.
function AGCDoll.CancelActiveDeath(ragdoll)
    if not IsValid(ragdoll) then return end
    ragdoll.AGCDollWoundHand = nil
    ragdoll.AGCDollWoundArmSide = nil
    activeDeaths[ragdoll] = nil
end

function AGCDoll.IsActiveDeath(ragdoll)
    return IsValid(ragdoll) and activeDeaths[ragdoll] ~= nil
end

hook.Add("Think", "AGCDoll.ActiveDeathController", function()
    local now = CurTime()
    local delta = math.min(FrameTime(), 0.05)
    for ragdoll, state in pairs(activeDeaths) do
        if not IsValid(ragdoll)
            or not IsValid(state.root)
            or now - state.started >= state.duration then
            if IsValid(ragdoll) then
                ragdoll.AGCDollWoundHand = nil
                ragdoll.AGCDollWoundArmSide = nil
            end
            activeDeaths[ragdoll] = nil
        elseif delta > 0 then
            local progress = math.Clamp(
                (now - state.started) / state.duration,
                0,
                1
            )
            local easedProgress = progress * progress * (3 - 2 * progress)
            local rotation = math.rad(config.ActiveDeathLeanAngle * easedProgress)
            local rootPosition = state.root:GetPos()

            if state.balanceState then
                AGCDoll.StepNPCBalance(ragdoll, state.balanceState, progress, delta)
            end

            for _, entry in ipairs(state.objects) do
                local physicsObject = entry.physicsObject
                if IsValid(physicsObject) and physicsObject:IsMotionEnabled() then
                    local targetAngle = Angle(entry.angle.p, entry.angle.y, entry.angle.r)
                    targetAngle:RotateAroundAxis(state.axis, math.deg(rotation))
                    if entry.armDrop ~= 0 then
                        targetAngle:RotateAroundAxis(
                            state.forward,
                            entry.armDrop * config.ActiveDeathArmDropAngle * easedProgress
                        )
                    end

                    local woundTarget
                    if entry.woundAnchor and IsValid(entry.woundAnchor) then
                        local handStrength = 0
                        local woundFadeStart = math.Clamp(
                            tonumber(config.NPCBalanceWoundFadeStart) or 0.5,
                            0,
                            0.999
                        )
                        if progress < 0.12 then
                            handStrength = progress / 0.12
                        elseif progress < woundFadeStart then
                            handStrength = 1
                        elseif progress < 1 then
                            handStrength = 1 - (progress - woundFadeStart) / (1 - woundFadeStart)
                        end
                        
                        if handStrength > 0.05 then
                            local anchorPos = type(entry.woundAnchor.GetPos) == "function"
                                and entry.woundAnchor:GetPos()
                                or rootPosition
                            woundTarget = type(entry.woundAnchor.LocalToWorld) == "function"
                                and entry.woundAnchor:LocalToWorld(entry.localWoundOffset)
                                or (anchorPos + entry.localWoundOffset)
                        end
                    end

                    if woundTarget then
                        local control = entry.control
                        control.secondstoarrive = math.max(config.ActiveDeathControlTime * 0.5, delta * 2)
                        control.delta = delta
                        control.pos = woundTarget
                        control.angle = physicsObject:GetAngles()
                        control.maxspeed = config.ActiveDeathWoundHandSpeed
                        control.maxspeeddamp = control.maxspeed * 1.5
                        control.maxangular = config.ActiveDeathMaxAngular * 0.3
                        control.maxangulardamp = control.maxangular * 1.5
                        control.dampfactor = 0.7
                        control.teleportdistance = 0

                        physicsObject:Wake()
                        physicsObject:ComputeShadowControl(control)
                    elseif not entry.woundAnchor then
                        physicsObject:Wake()
                        steerAngularToTarget(physicsObject, targetAngle, delta)
                    end
                end
            end
        end
    end
end
)

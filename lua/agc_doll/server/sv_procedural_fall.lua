local config = AGCDoll.Config
local recentImpacts = {}
local impactCleanupQueue = {}
local tunedRagdolls = setmetatable({}, { __mode = "k" })

local enabled = CreateConVar(
    "agc_doll_enabled",
    "1",
    FCVAR_ARCHIVE,
    "Enable AGC Doll procedural ragdoll impacts."
)
local forceScale = CreateConVar(
    "agc_doll_force_scale",
    tostring(config.ImpactForceScale),
    FCVAR_ARCHIVE,
    "Scale applied to the final damage impulse.",
    0,
    2
)
local maxImpulse = CreateConVar(
    "agc_doll_max_impulse",
    tostring(config.MaxImpactImpulse),
    FCVAR_ARCHIVE,
    "Maximum impulse applied to the hit body part.",
    0,
    50000
)
local coreImpulseScale = CreateConVar(
    "agc_doll_core_impulse_scale",
    tostring(config.CoreImpulseScale),
    FCVAR_ARCHIVE,
    "Scale for the secondary torso impulse.",
    0,
    1
)
local maxCoreImpulse = CreateConVar(
    "agc_doll_max_core_impulse",
    tostring(config.MaxCoreImpulse),
    FCVAR_ARCHIVE,
    "Maximum secondary impulse applied to the torso.",
    0,
    10000
)
local movementMomentumScale = CreateConVar(
    "agc_doll_momentum_scale",
    tostring(config.MovementMomentumScale),
    FCVAR_ARCHIVE,
    "Scale for momentum carried into the ragdoll.",
    0,
    10
)

local function copyVector(value)
    return Vector(value.x, value.y, value.z)
end

local function rememberImpact(target, damageInfo)
    if not IsValid(target) or (not target:IsNPC() and not target:IsPlayer()) then
        return
    end

    local damage = damageInfo:GetDamage()
    if damage <= 0 then
        return
    end

    local previous = recentImpacts[target]

    local force = damageInfo:GetDamageForce()
    if not isvector(force) or force:LengthSqr() <= 0 then
        force = previous and previous.force or nil
    end
    if not isvector(force) then
        force = Vector(0, 0, 0)
    end

    local velocity = target:GetVelocity()
    if not isvector(velocity) then
        velocity = Vector(0, 0, 0)
    end
    local position = damageInfo:GetDamagePosition()
    if not isvector(position) or position:LengthSqr() <= 0 then
        position = target:WorldSpaceCenter()
    end

    local isNPC = target:IsNPC()
    local attacker = damageInfo:GetAttacker()
    local inflictor = damageInfo:GetInflictor()
    local weaponClass = ""
    if IsValid(attacker) and attacker:IsPlayer() and IsValid(attacker:GetActiveWeapon()) then
        weaponClass = string.lower(attacker:GetActiveWeapon():GetClass() or "")
    elseif IsValid(inflictor) then
        weaponClass = string.lower(inflictor:GetClass() or "")
    end
    local isBlast = damageInfo:IsExplosionDamage()
        or bit.band(damageInfo:GetDamageType(), DMG_BLAST) ~= 0

    recentImpacts[target] = {
        force = copyVector(force),
        velocity = copyVector(velocity),
        position = copyVector(position),
        damage = damage,
        isNPC = isNPC,
        isBlast = isBlast,
        isARC9 = string.StartWith(weaponClass, "arc9_"),
        hitRegion = AGCDoll.ClassifyEntityImpact(target, position),
        expires = CurTime() + config.ImpactMemorySeconds
    }
end

local function findClosestPhysicsObject(ragdoll, position)
    local closest
    local closestDistance = math.huge

    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject) and physicsObject:IsMotionEnabled() then
            local distance = physicsObject:GetPos():DistToSqr(position)
            if distance < closestDistance then
                closest = physicsObject
                closestDistance = distance
            end
        end
    end

    return closest
end

local function limitImpulse(impulse, maximum)
    local length = impulse:Length()
    if length <= maximum then
        return impulse
    end

    return impulse * (maximum / length)
end

local function limitMassScaledImpulse(impulse, physicsObject, maximum)
    local mass = physicsObject:GetMass()
    if mass > 0 then
        maximum = math.min(maximum, mass * config.MaxImpactVelocityChange)
    end
    return limitImpulse(impulse, maximum)
end

local function tuneRagdollDamping(ragdoll)
    if tunedRagdolls[ragdoll] then
        return
    end

    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject) then
            local linearDamping, angularDamping = physicsObject:GetDamping()
            physicsObject:SetDamping(
                linearDamping * config.LinearDampingMultiplier,
                angularDamping * config.AngularDampingMultiplier
            )
            local mass = physicsObject:GetMass()
            if mass > 0 then
                physicsObject:SetMass(mass * config.RagdollMassMultiplier)
            end
        end
    end
    tunedRagdolls[ragdoll] = true
end

local function findCorePhysicsObject(ragdoll)
    local spineObject

    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject) and physicsObject:IsMotionEnabled() then
            local boneName = AGCDoll.GetPhysicsBoneName(ragdoll, index)
            if string.find(boneName, "pelvis", 1, true)
                or string.find(boneName, "hip", 1, true) then
                return physicsObject
            end
            if not spineObject and string.find(boneName, "spine", 1, true) then
                spineObject = physicsObject
            end
        end
    end

    return spineObject or findClosestPhysicsObject(ragdoll, ragdoll:WorldSpaceCenter())
end

local function stabilizeLegMotion(ragdoll)
    if not enabled:GetBool()
        or not IsValid(ragdoll)
        or (AGCDoll.IsActiveDeath and AGCDoll.IsActiveDeath(ragdoll))
        or (AGCDoll.IsActiveBody and AGCDoll.IsActiveBody(ragdoll)) then
        return
    end

    local coreObject = findCorePhysicsObject(ragdoll)
    if not IsValid(coreObject) then
        return
    end

    local coreMass = coreObject:GetMass()
    if coreMass <= 0 then
        return
    end

    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local legObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(legObject)
            and legObject ~= coreObject
            and legObject:IsMotionEnabled() then
            local region = AGCDoll.ClassifyBoneName(AGCDoll.GetPhysicsBoneName(ragdoll, index))
            if region == "leg" then
                local legMass = legObject:GetMass()
                if legMass > 0 then
                    local relativeVelocity = legObject:GetVelocity() - coreObject:GetVelocity()
                    local relativeSpeed = relativeVelocity:Length()
                    if relativeSpeed > config.LegRelativeSpeedLimit then
                        local excessVelocity = relativeVelocity
                            - relativeVelocity:GetNormalized() * config.LegRelativeSpeedLimit
                        local inverseMassSum = 1 / legMass + 1 / coreMass
                        local correctionImpulse = excessVelocity * (1 / inverseMassSum)
                        correctionImpulse = limitImpulse(
                            correctionImpulse,
                            config.MaxLegCorrectionImpulse
                        )

                        legObject:ApplyForceCenter(-correctionImpulse)
                        coreObject:ApplyForceCenter(correctionImpulse)
                    end
                end
            end
        end
    end
end

local function initializeRagdollVelocity(ragdoll, velocity, maxSpeed)
    local speed = velocity:Length()
    if maxSpeed > 0 and speed > maxSpeed then
        velocity = velocity * (maxSpeed / speed)
    end
    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject) and physicsObject:IsMotionEnabled() then
            physicsObject:SetVelocity(velocity)
            local angularVelocity = physicsObject:GetAngleVelocity()
            local retained = angularVelocity * 0.25
            local angularSpeed = retained:Length()
            if angularSpeed > 90 then
                retained = retained * (90 / angularSpeed)
            end
            physicsObject:AddAngleVelocity(retained - angularVelocity)
        end
    end
end

local function applyProceduralImpact(ragdoll, impact)
    if not IsValid(ragdoll)
        or type(impact) ~= "table"
        or not isvector(impact.position)
        or not isvector(impact.force)
        or ragdoll:GetPhysicsObjectCount() <= 0 then
        return
    end
    
    if AGCDoll.API and not AGCDoll.API.CallEvent("PreRagdollImpact", ragdoll, impact) then
        return
    end

    tuneRagdollDamping(ragdoll)
    local velocity = isvector(impact.velocity) and impact.velocity or Vector(0, 0, 0)
    initializeRagdollVelocity(ragdoll, velocity * movementMomentumScale:GetFloat(), config.RagdollSpawnMaxSpeed)

    local coreObject = findCorePhysicsObject(ragdoll)
    local hitObject = findClosestPhysicsObject(ragdoll, impact.position)
    
    impact.hitObject = hitObject
    
    if IsValid(hitObject) then
        impact.hitRegion, impact.hitSide, impact.hitZone = AGCDoll.ClassifyPhysicsHit(
            ragdoll,
            hitObject,
            impact.hitRegion
        )
    end
    
    local impactApplied = enabled:GetBool() and IsValid(hitObject)
    local impulse = Vector(0, 0, 0)
    if impactApplied then
        local direction = impact.force:LengthSqr() > 0 and impact.force:GetNormalized() or -ragdoll:GetForward()
        impulse = direction * maxImpulse:GetFloat() * forceScale:GetFloat()
        local mass = hitObject:GetMass()
        local bodyImpulseLimit = maxImpulse:GetFloat()

        if impact.isNPC and (impact.hitRegion == "arm" or impact.hitRegion == "leg") then
            impulse = impulse * config.NPCLimbImpulseScale
            if mass > 0 then
                bodyImpulseLimit = math.min(
                    bodyImpulseLimit,
                    mass * config.NPCLimbMaxVelocityChange
                )
            end
        elseif mass > 0 then
            bodyImpulseLimit = math.min(
                bodyImpulseLimit,
                mass * config.MaxImpactVelocityChange
            )
        end

        impulse = limitImpulse(impulse, bodyImpulseLimit)
        local hitPosition = impact.position
        if hitPosition:DistToSqr(hitObject:GetPos()) > 6400 then
            hitPosition = hitObject:GetPos()
        end
        if impulse:LengthSqr() > 0 then
            hitObject:ApplyForceOffset(impulse, hitPosition)
        end

        if IsValid(coreObject) then
            if not impact.isNPC then
                AGCDoll.ApplyDeathSpineImpulse(ragdoll, hitObject, coreObject, impact, impulse)

                local coreImpulse = Vector(0, 0, 0)
                if coreObject ~= hitObject then
                    coreImpulse = impulse * coreImpulseScale:GetFloat()
                end
                coreImpulse = limitMassScaledImpulse(coreImpulse, coreObject, maxCoreImpulse:GetFloat())
                if coreImpulse:LengthSqr() > 0 then
                    coreObject:ApplyForceCenter(coreImpulse)
                end
            end
        end
    end

    if IsValid(coreObject) then
        AGCDoll.StartActiveDeathController(ragdoll, coreObject, impact)
    end

    if not impactApplied then
        return
    end

    if AGCDoll.API then
        AGCDoll.API.CallEvent("PostRagdollImpact", ragdoll, impact)
    end
end

AGCDoll.ApplyProceduralImpactInternal = applyProceduralImpact

local pendingRagdolls = setmetatable({}, { __mode = "k" })

function AGCDoll.IsRagdollImpactPending(ragdoll)
    return IsValid(ragdoll) and pendingRagdolls[ragdoll] ~= nil
end

local function processPendingRagdolls()
    for ragdoll, data in pairs(pendingRagdolls) do
        if IsValid(ragdoll) then
            applyProceduralImpact(ragdoll, data.impact)
            pendingRagdolls[ragdoll] = nil
            
            if data.needsLegStabilization then
                timer.Simple(config.LegCorrectionDelay, function()
                    if IsValid(ragdoll) then
                        stabilizeLegMotion(ragdoll)
                    end
                end)
            end
        end
        
        pendingRagdolls[ragdoll] = nil
    end
end

hook.Add("EntityTakeDamage", "AGCDoll.RememberImpact", rememberImpact)

hook.Add("CreateEntityRagdoll", "AGCDoll.ProceduralFall", function(owner, ragdoll)
    if not IsValid(ragdoll) then return end

    tuneRagdollDamping(ragdoll)
    
    local impact = IsValid(owner) and recentImpacts[owner] or nil
    if IsValid(owner) then
        recentImpacts[owner] = nil
    end
    
    if not impact or impact.expires < CurTime() then
        return
    end

    impact.position = copyVector(impact.position)
    
    pendingRagdolls[ragdoll] = {
        impact = impact,
        needsLegStabilization = true
    }
    
    timer.Simple(0, processPendingRagdolls)
end)

local function cleanupExpiredImpacts()
    local currentTime = CurTime()
    local toRemove = {}
    
    for entity, impact in pairs(recentImpacts) do
        if not IsValid(entity) or (impact.expires and impact.expires < currentTime) then
            table.insert(toRemove, entity)
        end
    end
    
    for _, entity in ipairs(toRemove) do
        recentImpacts[entity] = nil
    end
    
    -- Cleanup pending ragdolls with invalid entities
    for ragdoll, _ in pairs(pendingRagdolls) do
        if not IsValid(ragdoll) then
            pendingRagdolls[ragdoll] = nil
        end
    end
    
    -- Memory limit check: if too many impacts stored, remove oldest
    local impactCount = table.Count(recentImpacts)
    if impactCount > 50 then
        local oldest = nil
        local oldestTime = math.huge
        
        for entity, impact in pairs(recentImpacts) do
            if impact.expires and impact.expires < oldestTime then
                oldest = entity
                oldestTime = impact.expires
            end
        end
        
        if oldest then
            recentImpacts[oldest] = nil
        end
    end
end

timer.Create("AGCDoll.CleanupImpacts", 5, 0, cleanupExpiredImpacts)

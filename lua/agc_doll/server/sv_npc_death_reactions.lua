local config = AGCDoll.Config

local function applySpeedVariation(baseSpeed, ragdollEntIndex, hitBoneName)
    local variationSeed = math.max(math.floor(tonumber(config.NPCBalanceVariationSeed) or 1), 1)
    local seed = (ragdollEntIndex or 0) % variationSeed
    local boneSeed = 0
    if hitBoneName then
        for i = 1, #hitBoneName do
            boneSeed = boneSeed + string.byte(hitBoneName, i)
        end
    end
    local combinedSeed = (seed + boneSeed) % variationSeed
    local variationBase = (combinedSeed / variationSeed) * 2 - 1
    local variation = variationBase * config.NPCBalanceReactionVariation
    return baseSpeed * (1 + variation)
end

local function findRagdollBone(ragdoll, keywords)
    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject) and physicsObject:IsMotionEnabled() then
            local boneName = AGCDoll.GetPhysicsBoneName(ragdoll, index)
            for _, keyword in ipairs(keywords) do
                if string.find(boneName, keyword, 1, true) then
                    return physicsObject, boneName
                end
            end
        end
    end
end

local function computeLiveAnatomicalBasis(ragdoll)
    if not IsValid(ragdoll) then
        return Vector(0, 0, 1), Vector(1, 0, 0), Vector(0, 1, 0)
    end

    local pelvisObject = findRagdollBone(ragdoll, {"pelvis", "hip"})
    local spineObject = findRagdollBone(ragdoll, {"spine", "chest"})
    
    local bodyUp = Vector(0, 0, 1)
    if IsValid(pelvisObject) and IsValid(spineObject) then
        local upOffset = spineObject:GetPos() - pelvisObject:GetPos()
        if upOffset:LengthSqr() > 0.01 then
            bodyUp = upOffset:GetNormalized()
        end
    end
    
    local bodyRight = ragdoll:GetRight()
    bodyRight = bodyRight - bodyUp * bodyRight:Dot(bodyUp)
    if bodyRight:LengthSqr() < 0.01 then
        bodyRight = ragdoll:GetForward()
        bodyRight = bodyRight - bodyUp * bodyRight:Dot(bodyUp)
    end
    if bodyRight:LengthSqr() < 0.01 then
        local fallback = math.abs(bodyUp.z) < 0.9 and Vector(0, 0, 1) or Vector(1, 0, 0)
        bodyRight = fallback - bodyUp * fallback:Dot(bodyUp)
    end

    local leftLimb
    local rightLimb
    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local phys = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(phys) and phys:IsMotionEnabled() then
            local boneName = AGCDoll.GetPhysicsBoneName(ragdoll, index)
            local isLimb = string.find(boneName, "upperarm", 1, true)
                or string.find(boneName, "thigh", 1, true)
            if isLimb then
                local side = AGCDoll.GetBoneSide(boneName)
                if side == "left" then
                    leftLimb = phys
                elseif side == "right" then
                    rightLimb = phys
                end
            end
        end
    end
    if IsValid(leftLimb) and IsValid(rightLimb) then
        local lateral = rightLimb:GetPos() - leftLimb:GetPos()
        lateral = lateral - bodyUp * bodyUp:Dot(lateral)
        if lateral:LengthSqr() > 0.01 then
            bodyRight = lateral:GetNormalized()
        end
    end

    bodyRight:Normalize()
    local bodyForward = bodyUp:Cross(bodyRight):GetNormalized()
    if bodyForward:LengthSqr() < 0.01 then
        bodyForward = Vector(0, 1, 0)
    end
    bodyRight = bodyForward:Cross(bodyUp):GetNormalized()
    return bodyUp, bodyRight, bodyForward
end

local function steerAngularVelocity(phys, worldAxis, targetSpeed, maxAccel, delta)
    if not IsValid(phys)
        or type(phys.WorldToLocalVector) ~= "function"
        or type(phys.GetAngleVelocity) ~= "function"
        or type(phys.AddAngleVelocity) ~= "function"
        or not isvector(worldAxis)
        or delta <= 0
        or worldAxis:LengthSqr() <= 0.0001 then
        return
    end

    local localAxis = phys:WorldToLocalVector(worldAxis)
    if localAxis:LengthSqr() <= 0.0001 then
        return
    end
    local currentVel = phys:GetAngleVelocity()
    local axisSpeed = localAxis:Dot(currentVel)
    local error = targetSpeed - axisSpeed
    local change = math.Clamp(error, -maxAccel * delta, maxAccel * delta)
    phys:AddAngleVelocity(localAxis * change)
end

local function findNPCReactionLeg(ragdoll, impact)
    if not impact.isNPC or impact.hitRegion ~= "leg" then
        return
    end

    local preferred
    local preferredDistance = math.huge
    local fallback
    local fallbackDistance = math.huge

    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject) and physicsObject:IsMotionEnabled() then
            local boneName = AGCDoll.GetPhysicsBoneName(ragdoll, index)
            local isLeg = string.find(boneName, "thigh", 1, true)
                or string.find(boneName, "calf", 1, true)
                or string.find(boneName, "shin", 1, true)
                or string.find(boneName, "leg", 1, true)
                or string.find(boneName, "foot", 1, true)
            if isLeg then
                local distance = physicsObject:GetPos():DistToSqr(impact.position)
                local side = AGCDoll.GetBoneSide(boneName)
                if distance < fallbackDistance then
                    fallback = physicsObject
                    fallbackDistance = distance
                end
                if (not impact.hitSide or not side or side == impact.hitSide)
                    and distance < preferredDistance then
                    preferred = physicsObject
                    preferredDistance = distance
                end
            end
        end
    end

    return preferred or fallback
end

function AGCDoll.ApplyNPCDeathLegBuckling(ragdoll, impact)
    if not IsValid(ragdoll)
        or not impact
        or not impact.isNPC
        or impact.hitRegion ~= "leg"
        or not isvector(impact.force) then
        return
    end

    local legObject = findNPCReactionLeg(ragdoll, impact)
    if not IsValid(legObject)
        or type(legObject.ApplyTorqueCenter) ~= "function" then
        return
    end

    local torque = ragdoll:GetRight()
        * (config.NPCDeathLegBucklingTorque * config.NPCDeathLimbLegBucklingScale)
    if impact.force:Dot(ragdoll:GetForward()) < 0 then
        torque = -torque
    end
    legObject:Wake()
    legObject:ApplyTorqueCenter(torque)
end

function AGCDoll.FindNPCWoundHand(ragdoll, impact)
    if not IsValid(ragdoll)
        or not impact
        or not impact.isNPC
        or not isvector(impact.position) then
        return
    end

    local preferredSide
    if impact.hitSide and impact.hitRegion == "arm" then
        preferredSide = impact.hitSide == "left" and "right" or "left"
    elseif impact.hitSide and impact.hitRegion == "leg" then
        preferredSide = impact.hitSide
    end

    local preferred
    local preferredDistance = math.huge
    local fallback
    local fallbackDistance = math.huge
    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject)
            and physicsObject:IsMotionEnabled()
            and type(physicsObject.ComputeShadowControl) == "function" then
            local boneName = AGCDoll.GetPhysicsBoneName(ragdoll, index)
            local handSide = AGCDoll.GetBoneSide(boneName)
            if string.find(boneName, "hand", 1, true)
                and not (impact.hitRegion == "arm"
                    and impact.hitSide
                    and handSide == impact.hitSide) then
                local distance = physicsObject:GetPos():DistToSqr(impact.position)
                if preferredSide and handSide == preferredSide then
                    if distance < preferredDistance then
                        preferred = physicsObject
                        preferredDistance = distance
                    end
                elseif distance < fallbackDistance then
                    fallback = physicsObject
                    fallbackDistance = distance
                end
            end
        end
    end

    return preferred or fallback
end

function AGCDoll.CreateNPCBalanceState(ragdoll, impact)
    if not IsValid(ragdoll) or not impact then
        return nil
    end

    if impact.hitRegion == "head" then
        return nil
    end
    
    local pelvisObject = findRagdollBone(ragdoll, {"pelvis", "hip"})
    local spineObject = findRagdollBone(ragdoll, {"spine", "chest"})
    if not IsValid(pelvisObject) or not IsValid(spineObject) then
        return nil
    end
    
    local leftThigh
    local rightThigh
    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local phys = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(phys) and phys:IsMotionEnabled() then
            local boneName = AGCDoll.GetPhysicsBoneName(ragdoll, index)
            if string.find(boneName, "thigh", 1, true) then
                local side = AGCDoll.GetBoneSide(boneName)
                if side == "left" then
                    leftThigh = phys
                elseif side == "right" then
                    rightThigh = phys
                end
            end
        end
    end
    
    local leftCalf, rightCalf
    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local phys = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(phys) and phys:IsMotionEnabled() then
            local boneName = AGCDoll.GetPhysicsBoneName(ragdoll, index)
            local region = AGCDoll.ClassifyBoneName(boneName)
            if region == "leg" and (string.find(boneName, "calf", 1, true) or string.find(boneName, "shin", 1, true)) then
                local side = AGCDoll.GetBoneSide(boneName)
                if side == "left" then
                    leftCalf = phys
                elseif side == "right" then
                    rightCalf = phys
                end
            end
        end
    end
    
    local supportFraction = config.NPCBalanceSupportFraction
    if impact.hitRegion == "leg" then
        supportFraction = config.NPCBalanceLegSupportFraction
    elseif impact.hitRegion == "arm" then
        supportFraction = config.NPCBalanceArmSupportFraction
    end
    
    local hitBoneName = ""
    if IsValid(impact.hitObject) then
        for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
            if ragdoll:GetPhysicsObjectNum(index) == impact.hitObject then
                hitBoneName = AGCDoll.GetPhysicsBoneName(ragdoll, index)
                break
            end
        end
    end
    
    return {
        pelvis = pelvisObject,
        spine = spineObject,
        leftThigh = leftThigh,
        rightThigh = rightThigh,
        leftCalf = leftCalf,
        rightCalf = rightCalf,
        supportFraction = supportFraction,
        hitRegion = impact.hitRegion,
        hitSide = impact.hitSide,
        hitZone = impact.hitZone,
        hitBoneName = hitBoneName
    }
end

function AGCDoll.StepNPCBalance(ragdoll, balanceState, progress, delta)
    if not IsValid(ragdoll)
        or not balanceState
        or not IsValid(balanceState.pelvis)
        or not IsValid(balanceState.spine)
        or delta <= 0
        or progress >= 1 then
        return
    end
    
    local bodyUp, bodyRight, bodyForward = computeLiveAnatomicalBasis(ragdoll)
    local pelvisVel = balanceState.pelvis:GetVelocity()
    local minUprightDot = math.Clamp(tonumber(config.NPCBalanceMinUprightDot) or 0, -0.99, 0.99)
    local uprightFactor = math.max(0, bodyUp.z - minUprightDot) / (1 - minUprightDot)
    local woundFadeStart = math.Clamp(tonumber(config.NPCBalanceWoundFadeStart) or 0.5, 0, 0.999)
    local supportCutoff = math.Clamp(tonumber(config.NPCBalanceSupportCutoff) or 0.75, 0.001, 1)
    
    local fadeOutFactor = 1
    if progress > woundFadeStart then
        local fadeProgress = (progress - woundFadeStart) / (1 - woundFadeStart)
        fadeOutFactor = 1 - math.pow(fadeProgress, config.NPCBalanceFadeOutPower)
    end
    
    if config.NPCBalanceSupportEnabled == 1
        and progress < supportCutoff
        and pelvisVel.z <= 0
        and uprightFactor > 0 then
        local remaining = 1 - progress / supportCutoff
        local supportMagnitude = balanceState.supportFraction * remaining * remaining
        local spineMass = balanceState.spine:GetMass()
        local pelvisMass = balanceState.pelvis:GetMass()
        local supportedMass = spineMass + pelvisMass
        if supportedMass > 0 then
            local supportAcceleration = config.NPCBalanceGravity
                * delta
                * supportMagnitude
                * uprightFactor
                * fadeOutFactor
            if spineMass > 0 and type(balanceState.spine.ApplyForceCenter) == "function" then
                balanceState.spine:ApplyForceCenter(Vector(0, 0, supportAcceleration * spineMass))
            end
            if pelvisMass > 0 and type(balanceState.pelvis.ApplyForceCenter) == "function" then
                balanceState.pelvis:ApplyForceCenter(Vector(0, 0, supportAcceleration * pelvisMass))
            end
        end
    end
    
    local maxAccel = config.NPCBalanceAngularAccel
    local ragdollEntIndex = ragdoll:EntIndex()
    local hitBoneName = balanceState.hitBoneName
    
    if balanceState.hitRegion == "leg" and balanceState.hitSide then
        local injuredThigh = balanceState.hitSide == "left" and balanceState.leftThigh or balanceState.rightThigh
        local injuredCalf = balanceState.hitSide == "left" and balanceState.leftCalf or balanceState.rightCalf
        
        if progress < 0.3 then
            local intensity = (1 - progress / 0.3) * fadeOutFactor
            if IsValid(injuredThigh) then
                local thighSpeed = applySpeedVariation(config.NPCBalanceKneeBuckleThighSpeed, ragdollEntIndex, hitBoneName)
                steerAngularVelocity(injuredThigh, bodyRight, thighSpeed * intensity, maxAccel, delta)
            end
            if IsValid(injuredCalf) then
                local calfSpeed = applySpeedVariation(config.NPCBalanceKneeBuckleCalfSpeed, ragdollEntIndex, hitBoneName)
                steerAngularVelocity(injuredCalf, -bodyRight, calfSpeed * intensity, maxAccel, delta)
            end
        end
        
        local pelvisSpeed = applySpeedVariation(config.NPCBalancePelvisDropRollSpeed, ragdollEntIndex, hitBoneName)
        steerAngularVelocity(balanceState.pelvis, bodyForward, (balanceState.hitSide == "left" and 1 or -1) * pelvisSpeed * fadeOutFactor, maxAccel, delta)
        
        local hunchSpeed = applySpeedVariation(config.NPCBalanceTorsoHunchSpeed, ragdollEntIndex, hitBoneName)
        steerAngularVelocity(balanceState.spine, -bodyRight, hunchSpeed * 0.5 * fadeOutFactor, maxAccel, delta)
        
    elseif balanceState.hitRegion == "torso" then
        local softKneeSpeed = applySpeedVariation(config.NPCBalanceSoftKneeSpeed, ragdollEntIndex, hitBoneName)
        
        if IsValid(balanceState.leftThigh) then
            steerAngularVelocity(balanceState.leftThigh, bodyRight, softKneeSpeed * fadeOutFactor, maxAccel, delta)
        end
        if IsValid(balanceState.rightThigh) then
            steerAngularVelocity(balanceState.rightThigh, bodyRight, softKneeSpeed * fadeOutFactor, maxAccel, delta)
        end
        if IsValid(balanceState.leftCalf) then
            steerAngularVelocity(balanceState.leftCalf, -bodyRight, softKneeSpeed * fadeOutFactor, maxAccel, delta)
        end
        if IsValid(balanceState.rightCalf) then
            steerAngularVelocity(balanceState.rightCalf, -bodyRight, softKneeSpeed * fadeOutFactor, maxAccel, delta)
        end
        
        if balanceState.hitZone == "abdomen" then
            local hunchSpeed = applySpeedVariation(config.NPCBalanceTorsoHunchSpeed, ragdollEntIndex, hitBoneName)
            steerAngularVelocity(balanceState.spine, -bodyRight, hunchSpeed * fadeOutFactor, maxAccel, delta)
        elseif balanceState.hitZone and string.find(balanceState.hitZone, "chest", 1, true) then
            local spinePos = balanceState.spine:GetPos()
            local woundOffset = Vector(0, 0, 0)
            if isvector(balanceState.woundPosition) then
                woundOffset = balanceState.woundPosition - spinePos
            end
            local twistDirection = woundOffset:Cross(bodyForward):Dot(bodyUp)
            local twistSpeed = applySpeedVariation(config.NPCBalanceTorsoTwistSpeed, ragdollEntIndex, hitBoneName)
            steerAngularVelocity(balanceState.spine, bodyUp, math.Clamp(twistDirection * 0.5, -1, 1) * twistSpeed * fadeOutFactor, maxAccel, delta)
            
            local pitchDirection = woundOffset:Dot(bodyForward) > 0 and 1 or -1
            local pitchSpeed = applySpeedVariation(config.NPCBalanceTorsoPitchSpeed, ragdollEntIndex, hitBoneName)
            steerAngularVelocity(balanceState.spine, bodyRight, pitchDirection * pitchSpeed * 0.6 * fadeOutFactor, maxAccel, delta)
        end
        
    elseif balanceState.hitRegion == "arm" and balanceState.hitSide then
        local tiltDirection = balanceState.hitSide == "left" and 1 or -1
        local tiltSpeed = applySpeedVariation(config.NPCBalanceArmTiltSpeed, ragdollEntIndex, hitBoneName)
        steerAngularVelocity(balanceState.spine, bodyForward, tiltDirection * tiltSpeed * fadeOutFactor, maxAccel, delta)
        
        local twistSpeed = applySpeedVariation(config.NPCBalanceTorsoTwistSpeed, ragdollEntIndex, hitBoneName)
        steerAngularVelocity(balanceState.spine, bodyUp, tiltDirection * twistSpeed * 0.7 * fadeOutFactor, maxAccel, delta)
        
        local hunchSpeed = applySpeedVariation(config.NPCBalanceTorsoHunchSpeed, ragdollEntIndex, hitBoneName)
        steerAngularVelocity(balanceState.spine, -bodyRight, hunchSpeed * 0.4 * fadeOutFactor, maxAccel, delta)
    end
end

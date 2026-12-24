if SERVER then
    AddCSLuaFile()
end

local config = AGCDoll.Config
local RAD_TO_DEG = 180 / math.pi

local function setupBonesIfAvailable(entity)
    if type(entity.SetupBones) == "function" then
        entity:SetupBones()
    end
end

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.AutomaticFrameAdvance = true

local function getPhysicsObjectIndex(ragdoll, physicsObject)
    if type(physicsObject.GetIndex) == "function" then
        local index = physicsObject:GetIndex()
        if type(index) == "number" and index >= 0 then
            return index
        end
    end

    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        if ragdoll:GetPhysicsObjectNum(index) == physicsObject then
            return index
        end
    end
end

function ENT:Initialize()
    local ragdoll = self.TargetRagdoll
    if not IsValid(ragdoll) then
        self:Remove()
        return
    end

    local model = ragdoll:GetModel()
    if type(model) ~= "string" or model == "" then
        self:Remove()
        return
    end
    self:SetModel(model)
    self:SetNoDraw(true)
    self:SetNotSolid(true)
    self:SetMoveType(MOVETYPE_NONE)

    local sequence = tonumber(self.TargetSequence)
    local sequenceCount = self:GetSequenceCount()
    if not sequence or sequence < 0 or sequence >= sequenceCount then
        sequence = self:LookupSequence("idle_all")
        if not sequence or sequence < 0 or sequence >= sequenceCount then
            sequence = (sequenceCount and sequenceCount > 0) and 0 or nil
        end
    end
    if sequence then
        self:ResetSequence(sequence)
    else
        self:ResetSequence(0)
    end
    self:SetCycle(math.Clamp(tonumber(self.TargetCycle) or 0, 0, 1))

    local playbackRate = tonumber(self.TargetPlaybackRate) or 1
    self:SetPlaybackRate(math.max(playbackRate, 0.01))

    self:StartMotionController()

    self.controlledBones = {}
    self.physToBone = {}
    self.physMeta = {}
    self.startedAt = CurTime()
    self.restDuration = 0
    self.lastThinkTime = self.startedAt

    setupBonesIfAvailable(ragdoll)

    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        local boneIndex = ragdoll:TranslatePhysBoneToBone(index)
        if IsValid(physicsObject) and boneIndex and boneIndex >= 0 then
            local boneName = ragdoll:GetBoneName(boneIndex)
            local region = AGCDoll.ClassifyBoneName and AGCDoll.ClassifyBoneName(boneName) or nil
            local side = AGCDoll.GetBoneSide and AGCDoll.GetBoneSide(boneName) or nil
            local isWoundArm = ragdoll.AGCDollWoundHand == physicsObject
                or (ragdoll.AGCDollWoundArmSide and region == "arm" and side == ragdoll.AGCDollWoundArmSide)
            local targetBone = not isWoundArm and self:LookupBone(boneName) or nil
            if targetBone and targetBone >= 0 then
                local _, ragdollBoneAngle = ragdoll:GetBonePosition(boneIndex)
                local physLocalOffset
                if ragdollBoneAngle then
                    local _, offsetAngle = WorldToLocal(
                        vector_origin,
                        physicsObject:GetAngles(),
                        vector_origin,
                        ragdollBoneAngle
                    )
                    physLocalOffset = offsetAngle
                end

                self:AddToMotionController(physicsObject)
                physicsObject:Wake()
                physicsObject:EnableMotion(true)
                self.controlledBones[index] = targetBone
                self.physToBone[physicsObject] = targetBone
                local lowerName = string.lower(boneName or "")
                self.physMeta[physicsObject] = {
                    index = index,
                    region = region,
                    side = side,
                    localOffset = physLocalOffset,
                    isPelvis = string.find(lowerName, "pelvis", 1, true) ~= nil
                        or string.find(lowerName, "hip", 1, true) ~= nil
                }
            end
        end
    end

    if not next(self.controlledBones) then
        self:Remove()
        return
    end

    ragdoll:DeleteOnRemove(self)
end

function ENT:Think()
    local ragdoll = self.TargetRagdoll
    if not IsValid(ragdoll) then
        self:Remove()
        return
    end

    local now = CurTime()
    local delta = math.Clamp(now - (self.lastThinkTime or now), 0, 0.1)
    self.lastThinkTime = now
    setupBonesIfAvailable(self)

    local isResting = true
    for index in pairs(self.controlledBones) do
        local physicsObject = ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject)
            and (physicsObject:GetVelocity():Length() > config.ActiveBodyLinearRestSpeed
                or physicsObject:GetAngleVelocity():Length() > config.ActiveBodyAngularRestSpeed) then
            isResting = false
            break
        end
    end

    if isResting then
        self.restDuration = self.restDuration + delta
    else
        self.restDuration = 0
    end

    if now - self.startedAt >= config.ActiveBodyDuration
        or self.restDuration >= config.ActiveBodyRestTime then
        self:Remove()
        return
    end

    self:NextThink(now)
    return true
end

function ENT:PhysicsSimulate(physicsObject, delta)
    local ragdoll = self.TargetRagdoll
    if CLIENT
        or not self.startedAt
        or not IsValid(ragdoll)
        or (type(ragdoll.IsPlayerHolding) == "function" and ragdoll:IsPlayerHolding()) then
        return SIM_NOTHING
    end

    local meta = self.physMeta and self.physMeta[physicsObject]
    if not IsValid(physicsObject) or not physicsObject:IsMotionEnabled() then
        return SIM_NOTHING
    end
    if ragdoll.AGCDollWoundHand == physicsObject
        or (ragdoll.AGCDollWoundArmSide
            and meta
            and meta.region == "arm"
            and meta.side == ragdoll.AGCDollWoundArmSide) then
        self:RemoveFromMotionController(physicsObject)
        if meta and meta.index then
            self.controlledBones[meta.index] = nil
        end
        self.physToBone[physicsObject] = nil
        return SIM_NOTHING
    end

    if (AGCDoll.IsActiveDeath and AGCDoll.IsActiveDeath(ragdoll))
        and meta
        and (meta.region == "leg" or meta.isPelvis) then
        return SIM_NOTHING
    end

    local boneIndex = self.physToBone and self.physToBone[physicsObject]
    if not boneIndex then
        local physicsIndex = getPhysicsObjectIndex(ragdoll, physicsObject)
        boneIndex = physicsIndex and self.controlledBones[physicsIndex]
    end
    if not boneIndex then
        return SIM_NOTHING
    end

    local _, targetBoneAngle = self:GetBonePosition(boneIndex)
    if not targetBoneAngle then
        return SIM_NOTHING
    end

    local targetAngle = targetBoneAngle
    if meta and meta.localOffset then
        local _, adjustedAngle = LocalToWorld(
            vector_origin,
            meta.localOffset,
            vector_origin,
            targetBoneAngle
        )
        targetAngle = adjustedAngle
    end

    delta = math.Clamp(delta, 0, 0.05)
    if delta <= 0 then
        return SIM_NOTHING
    end

    local duration = math.max(config.ActiveBodyDuration, 0.05)
    local progress = math.Clamp((CurTime() - self.startedAt) / duration, 0, 1)
    -- Smoothly hand control over to gravity and inertia as the body falls.
    local strength = 1 - progress ^ 1.5
    if strength <= 0.02 then
        return SIM_NOTHING
    end

    local currentAngle = physicsObject:GetAngles()
    local angleError = (
        currentAngle:Forward():Cross(targetAngle:Forward())
        + currentAngle:Right():Cross(targetAngle:Right())
        + currentAngle:Up():Cross(targetAngle:Up())
    ) * 0.5
    local targetVelocity = physicsObject:WorldToLocalVector(
        angleError * RAD_TO_DEG * config.ActiveBodyAngularResponse * strength
    )
    local maxAngular = config.ActiveBodyMaxAngular * strength
    local targetSpeed = targetVelocity:Length()
    if targetSpeed > maxAngular then
        targetVelocity = targetVelocity * (maxAngular / targetSpeed)
    end

    local velocityChange = (targetVelocity - physicsObject:GetAngleVelocity())
        * math.Clamp(delta * config.ActiveBodyAngularResponse * strength, 0, 1)
    local maxChange = config.ActiveBodyAngularAcceleration * strength * delta
    local changeLength = velocityChange:Length()
    if changeLength > maxChange then
        velocityChange = velocityChange * (maxChange / changeLength)
    end

    physicsObject:AddAngleVelocity(velocityChange)
    return SIM_NOTHING
end

function ENT:OnRemove()
    local ragdoll = self.TargetRagdoll
    if IsValid(ragdoll) and ragdoll.AGCDollActiveBodyController == self then
        ragdoll.AGCDollActiveBodyController = nil
    end

    for index in pairs(self.controlledBones or {}) do
        local physicsObject = IsValid(ragdoll) and ragdoll:GetPhysicsObjectNum(index)
        if IsValid(physicsObject) then
            self:RemoveFromMotionController(physicsObject)
        end
    end
end

function ENT:UpdateTransmitState()
    return TRANSMIT_NEVER
end

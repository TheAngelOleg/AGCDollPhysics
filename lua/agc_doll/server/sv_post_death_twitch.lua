-- Twitch module: NPC and player ragdolls twitch briefly after death,
-- before handing over to vanilla Source physics.
local config = AGCDoll.Config
local twitchRagdolls = setmetatable({}, { __mode = "k" })
local pendingTwitches = setmetatable({}, { __mode = "k" })

local enabled = CreateConVar(
    "agc_doll_post_death_twitch",
    tostring(config.PostDeathTwitchEnabled),
    FCVAR_ARCHIVE,
    "Enable post-death ragdoll twitching."
)
local twitchDuration = CreateConVar(
    "agc_doll_post_death_twitch_duration",
    tostring(config.PostDeathTwitchDuration),
    FCVAR_ARCHIVE,
    "Seconds the ragdoll keeps twitching after death.",
    0.5,
    10
)
local twitchInterval = CreateConVar(
    "agc_doll_post_death_twitch_interval",
    tostring(config.PostDeathTwitchInterval),
    FCVAR_ARCHIVE,
    "Seconds between individual twitch impulses.",
    0.05,
    1
)
local twitchImpulseScale = CreateConVar(
    "agc_doll_post_death_twitch_impulse_scale",
    tostring(config.PostDeathTwitchImpulseScale),
    FCVAR_ARCHIVE,
    "Base scale of limb twitch impulse (multiplied by kill damage).",
    0,
    3
)
local twitchMaxImpulse = CreateConVar(
    "agc_doll_post_death_twitch_max_impulse",
    tostring(config.PostDeathTwitchMaxImpulse),
    FCVAR_ARCHIVE,
    "Maximum single twitch impulse magnitude.",
    0,
    20000
)
local twitchTorqueScale = CreateConVar(
    "agc_doll_post_death_twitch_torque_scale",
    tostring(config.PostDeathTwitchTorqueScale),
    FCVAR_ARCHIVE,
    "Strength of angular twitch per limb.",
    0,
    100
)
local twitchLimbBoost = CreateConVar(
    "agc_doll_post_death_twitch_limb_boost",
    tostring(config.PostDeathTwitchLimbBoost),
    FCVAR_ARCHIVE,
    "Extra impulse multiplier for arm and leg twitch hits.",
    0.1,
    10
)
local twitchDamageScale = CreateConVar(
    "agc_doll_post_death_twitch_damage_scale",
    tostring(config.PostDeathTwitchDamageScale),
    FCVAR_ARCHIVE,
    "Per-damage multiplier for twitch impulse strength (0 = ignore damage).",
    0,
    5
)
local twitchDamageMax = CreateConVar(
    "agc_doll_post_death_twitch_damage_max",
    tostring(config.PostDeathTwitchDamageMax),
    FCVAR_ARCHIVE,
    "Maximum damage-based impulse multiplier.",
    1,
    100
)

local function twitchVector(dir, scale)
    -- Keep direction mostly intact so twitch reacts toward the point of impact,
    -- with only a small random jitter per limb.
    local jitter = Vector(math.Rand(-1, 1), math.Rand(-1, 1), math.Rand(-1, 1)) * 0.3
    local v = dir + jitter
    if v:LengthSqr() <= 0 then
        v = Vector(0, 0, 1)
    end
    v:Normalize()
    return v * scale
end

-- Returns true when the bone belongs to an arm or leg, so limb hits can be
-- twitched harder than torso or head hits.
local function isLimbBone(boneName)
    if not boneName then return false end
    local name = string.lower(boneName)
    if string.find(name, "upperarm", 1, true)
        or string.find(name, "forearm", 1, true)
        or string.find(name, "hand", 1, true)
        or string.find(name, "finger", 1, true)
        or string.find(name, "clavicle", 1, true)
        or string.find(name, "shoulder", 1, true) then
        return true
    end
    if string.find(name, "thigh", 1, true)
        or string.find(name, "calf", 1, true)
        or string.find(name, "shin", 1, true)
        or string.find(name, "leg", 1, true)
        or string.find(name, "foot", 1, true)
        or string.find(name, "toe", 1, true) then
        return true
    end
    return false
end

local function classifyBoneWeight(boneName)
    if not boneName then return 0 end
    local name = string.lower(boneName)
    if string.find(name, "spine", 1, true)
        or string.find(name, "chest", 1, true)
        or string.find(name, "pelvis", 1, true)
        or string.find(name, "hip", 1, true) then
        return config.PostDeathTwitchTorsoWeight
    end
    if string.find(name, "head", 1, true) then
        return config.PostDeathTwitchHeadWeight
    end
    if string.find(name, "upperarm", 1, true)
        or string.find(name, "forearm", 1, true)
        or string.find(name, "hand", 1, true)
        or string.find(name, "finger", 1, true)
        or string.find(name, "clavicle", 1, true)
        or string.find(name, "shoulder", 1, true) then
        return config.PostDeathTwitchLimbWeight
    end
    if string.find(name, "thigh", 1, true)
        or string.find(name, "calf", 1, true)
        or string.find(name, "shin", 1, true)
        or string.find(name, "leg", 1, true)
        or string.find(name, "foot", 1, true)
        or string.find(name, "toe", 1, true) then
        return config.PostDeathTwitchLimbWeight
    end
    return config.PostDeathTwitchLimbWeight * 0.5
end

local function applyTwitch(ragdoll, entry)
    if not IsValid(ragdoll) then return false end
    local now = CurTime()
    local progress = math.Clamp((now - entry.startTime) / entry.totalDuration, 0, 1)
    if progress >= 1 then
        twitchRagdolls[ragdoll] = nil
        return false
    end

    local fade = 1 - progress ^ config.PostDeathTwitchFadeOutPower

    -- entry.impulseScale is already the ConVar scale: do not multiply again.
    local strength = entry.impulseScale
    local maxImpulse = entry.maxImpulse
    local torqueScale = entry.torqueScale

    -- Stronger killing blows produce stronger twitch. Damage-based scaling only
    -- engages when entry.damage > 0; otherwise strength stays at the ConVar value.
    local damageMult = 1
    local entryDamage = entry.damage or 0
    if entryDamage > 0 then
        damageMult = math.Clamp(1 + entryDamage * config.PostDeathTwitchDamageScale, 1,
            config.PostDeathTwitchDamageMax)
    end

    local twitchDir = entry.twitchDir or Vector(0, 0, 1)

    local candidates = {}
    local objCount = ragdoll:GetPhysicsObjectCount()
    for index = 0, objCount - 1 do
        local phys = ragdoll:GetPhysicsObjectNum(index)
        if not (IsValid(phys) and phys:IsMotionEnabled()) then goto next_phys end

        local boneIndex = ragdoll:TranslatePhysBoneToBone(index)
        local boneName = ""
        if type(boneIndex) == "number" and boneIndex >= 0 then
            boneName = ragdoll:GetBoneName(boneIndex) or ""
        end
        local weight = classifyBoneWeight(boneName)
        if weight <= 0 then goto next_phys end

        local limbScale = weight
        if isLimbBone(boneName) then
            limbScale = limbScale * twitchLimbBoost:GetFloat()
        end

        candidates[#candidates + 1] = {
            physicsObject = phys,
            weight = weight,
            limbScale = limbScale
        }
        ::next_phys::
    end

    if #candidates == 0 then
        return true
    end

    local candidate = candidates[math.random(#candidates)]
    candidate.physicsObject:Wake()
    local limbImpulse = twitchVector(
        twitchDir,
        strength * damageMult * candidate.limbScale * maxImpulse * fade
    )
    if limbImpulse:LengthSqr() > 0 then
        candidate.physicsObject:ApplyForceCenter(limbImpulse)
    end

    if torqueScale > 0 then
        local torque = twitchVector(twitchDir, torqueScale * candidate.weight * 50 * fade)
        candidate.physicsObject:ApplyTorqueCenter(torque)
    end

    return true
end

local function beginTwitch(ragdoll, damageAmount, twitchDir)
    local damage = damageAmount or 0
    local duration = twitchDuration:GetFloat()

    local now = CurTime()
    twitchRagdolls[ragdoll] = {
        startTime = now,
        totalDuration = duration,
        damage = damage,
        impulseScale = twitchImpulseScale:GetFloat(),
        maxImpulse = twitchMaxImpulse:GetFloat(),
        torqueScale = twitchTorqueScale:GetFloat(),
        twitchDir = twitchDir,
        nextTwitch = now + twitchInterval:GetFloat(),
    }


    local thinkName = "AGCDoll.PostDeathTwitch_" .. ragdoll:EntIndex()

    hook.Add("Think", thinkName, function()
        local entry = twitchRagdolls[ragdoll]
        if not entry then
            hook.Remove("Think", thinkName)
            return
        end

        if CurTime() >= entry.nextTwitch then
            applyTwitch(ragdoll, entry)
            entry.nextTwitch = CurTime() + twitchInterval:GetFloat()
        end

        if not twitchRagdolls[ragdoll] then
            hook.Remove("Think", thinkName)
        end
    end)
end

local function startTwitch(ragdoll, damageAmount, twitchDir)
    if not enabled:GetBool()
        or not IsValid(ragdoll)
        or ragdoll:GetClass() ~= "prop_ragdoll"
        or twitchRagdolls[ragdoll]
        or pendingTwitches[ragdoll] then
        return
    end

    local function hasActiveController()
        return (AGCDoll.IsActiveDeath and AGCDoll.IsActiveDeath(ragdoll))
            or (AGCDoll.IsActiveBody and AGCDoll.IsActiveBody(ragdoll))
            or (AGCDoll.IsRagdollImpactPending and AGCDoll.IsRagdollImpactPending(ragdoll))
    end

    if hasActiveController() then
        pendingTwitches[ragdoll] = true
        local timerName = "AGCDoll.PostDeathTwitchWait_" .. ragdoll:EntIndex()
        timer.Create(timerName, 0.05, 0, function()
            if not IsValid(ragdoll) or not enabled:GetBool() then
                timer.Remove(timerName)
                pendingTwitches[ragdoll] = nil
                return
            end

            if not hasActiveController() then
                timer.Remove(timerName)
                pendingTwitches[ragdoll] = nil
                beginTwitch(ragdoll, damageAmount, twitchDir)
            end
        end)
        return
    end

    beginTwitch(ragdoll, damageAmount, twitchDir)
end

hook.Add("CreateEntityRagdoll", "AGCDoll.PostDeathTwitch", function(owner, ragdoll)
    if not IsValid(ragdoll) then return end

    local damage = 0
    local dir = Vector(0, 0, 1)
    if IsValid(owner) and (owner:IsNPC() or owner:IsPlayer()) then
        local damageTime = owner.AGCDollLastDamageTime or 0
        if CurTime() - damageTime <= config.ImpactMemorySeconds then
            damage = owner.AGCDollLastDamage or 0
            dir = owner.AGCDollLastHitDir or dir
        end
        owner.AGCDollLastDamage = nil
        owner.AGCDollLastDamageTime = nil
        owner.AGCDollLastHitDir = nil
    end

    timer.Simple(0, function()
        if not IsValid(ragdoll) then return end
        startTwitch(ragdoll, damage, dir)
    end)
end)

-- Clean up the Think hook immediately when the ragdoll is removed so it does not
-- linger and the weak-key table entry does not keep the ragdoll alive.
hook.Add("EntityRemoved", "AGCDoll.PostDeathTwitchCleanup", function(ent)
    local entIdx = ent:EntIndex()
    if twitchRagdolls[ent] then
        twitchRagdolls[ent] = nil
    end
    pendingTwitches[ent] = nil
    hook.Remove("Think", "AGCDoll.PostDeathTwitch_" .. entIdx)
    timer.Remove("AGCDoll.PostDeathTwitchWait_" .. entIdx)
end)

-- Capture the lethal damage so the twitch knows how hard to react.
-- Store only the damage amount, not the CTakeDamageInfo object: it can become
-- NULL by the time the ragdoll is created.
hook.Add("EntityTakeDamage", "AGCDoll.RecordLastDamage", function(target, dmginfo)
    if not IsValid(target) or (not target:IsNPC() and not target:IsPlayer()) then return end
    local damage = math.max(tonumber(dmginfo:GetDamage()) or 0, 0)
    if damage <= 0 then return end

    local now = CurTime()
    local damageTime = target.AGCDollLastDamageTime or 0
    local previousDamage = now - damageTime <= config.ImpactMemorySeconds
        and (target.AGCDollLastDamage or 0)
        or 0
    local isStrongestHit = damage >= previousDamage
    if isStrongestHit then
        target.AGCDollLastDamage = damage
        target.AGCDollLastDamageTime = now
    end

    local force = dmginfo:GetDamageForce()
    if isStrongestHit and isvector(force) and force:LengthSqr() > 0 then
        target.AGCDollLastHitDir = force:GetNormalized()
    end
end)

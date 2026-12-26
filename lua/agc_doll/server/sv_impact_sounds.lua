local config = AGCDoll.Config
local nextSoundTime = {}
local attached = {}
local cleanupTime = 0
local soundProfiles = {
    default = {
        soft = {
            "physics/body/body_medium_impact_soft1.wav",
            "physics/body/body_medium_impact_soft2.wav",
            "physics/body/body_medium_impact_soft3.wav",
            "physics/body/body_medium_impact_soft4.wav",
            "physics/body/body_medium_impact_soft5.wav",
            "physics/body/body_medium_impact_soft6.wav",
            "physics/body/body_medium_impact_soft7.wav"
        },
        hard = {
            "physics/body/body_medium_impact_hard1.wav",
            "physics/body/body_medium_impact_hard2.wav",
            "physics/body/body_medium_impact_hard3.wav",
            "physics/body/body_medium_impact_hard4.wav",
            "physics/body/body_medium_impact_hard5.wav",
            "physics/body/body_medium_impact_hard6.wav"
        }
    },
    concrete = {
        soft = {
            "physics/concrete/concrete_impact_soft1.wav",
            "physics/concrete/concrete_impact_soft2.wav",
            "physics/concrete/concrete_impact_soft3.wav"
        },
        hard = {
            "physics/concrete/concrete_impact_hard1.wav",
            "physics/concrete/concrete_impact_hard2.wav",
            "physics/concrete/concrete_impact_hard3.wav"
        }
    },
    metal = {
        soft = {
            "physics/metal/metal_solid_impact_soft1.wav",
            "physics/metal/metal_solid_impact_soft2.wav",
            "physics/metal/metal_solid_impact_soft3.wav"
        },
        hard = {
            "physics/metal/metal_solid_impact_hard1.wav",
            "physics/metal/metal_solid_impact_hard4.wav",
            "physics/metal/metal_solid_impact_hard5.wav"
        }
    },
    wood = {
        soft = {
            "physics/wood/wood_box_impact_soft1.wav",
            "physics/wood/wood_box_impact_soft2.wav",
            "physics/wood/wood_box_impact_soft3.wav"
        },
        hard = {
            "physics/wood/wood_box_impact_hard1.wav",
            "physics/wood/wood_box_impact_hard2.wav",
            "physics/wood/wood_box_impact_hard3.wav",
            "physics/wood/wood_box_impact_hard4.wav",
            "physics/wood/wood_box_impact_hard5.wav",
            "physics/wood/wood_box_impact_hard6.wav"
        }
    }
}

local enabled = CreateConVar(
    "agc_doll_sounds",
    "1",
    FCVAR_ARCHIVE,
    "Enable AGC Doll ragdoll impact sounds."
)
local minimumSpeed = CreateConVar(
    "agc_doll_sound_min_speed",
    tostring(config.ImpactSoundMinSpeed),
    FCVAR_ARCHIVE,
    "Minimum relative speed required to play an impact sound.",
    20,
    1000
)
local hardImpactSpeed = CreateConVar(
    "agc_doll_sound_hard_speed",
    tostring(config.ImpactSoundHardSpeed),
    FCVAR_ARCHIVE,
    "Relative speed at which a hard impact sound is used.",
    100,
    2000
)
local maxVolumeSpeed = CreateConVar(
    "agc_doll_sound_max_volume_speed",
    tostring(config.ImpactSoundMaxVolumeSpeed),
    FCVAR_ARCHIVE,
    "Relative speed at which impact sound volume reaches maximum.",
    200,
    5000
)
local cooldown = CreateConVar(
    "agc_doll_sound_cooldown",
    tostring(config.ImpactSoundCooldown),
    FCVAR_ARCHIVE,
    "Minimum time between impact sounds from one ragdoll.",
    0.1,
    3
)

local function getRelativeSpeed(data)
    if not isvector(data.OurOldVelocity) then
        return 0
    end

    local relativeVelocity = data.OurOldVelocity
    if isvector(data.TheirOldVelocity) then
        relativeVelocity = relativeVelocity - data.TheirOldVelocity
    end

    return relativeVelocity:Length()
end

local function getSurfaceProfile(data)
    if type(data.TheirSurfaceProps) ~= "number" then
        return soundProfiles.default
    end

    local surfaceName = string.lower(util.GetSurfacePropName(data.TheirSurfaceProps) or "")
    if string.find(surfaceName, "concrete", 1, true)
        or string.find(surfaceName, "brick", 1, true)
        or string.find(surfaceName, "tile", 1, true) then
        return soundProfiles.concrete
    end
    if string.find(surfaceName, "metal", 1, true)
        or string.find(surfaceName, "steel", 1, true) then
        return soundProfiles.metal
    end
    if string.find(surfaceName, "wood", 1, true) then
        return soundProfiles.wood
    end

    return soundProfiles.default
end

local function getContactMassScale(ragdoll, data)
    if type(data.OurIndex) ~= "number" then
        return 1
    end

    local physicsObject = ragdoll:GetPhysicsObjectNum(data.OurIndex)
    if not IsValid(physicsObject) then
        return 1
    end

    local mass = physicsObject:GetMass()
    if mass <= 0 then
        return 1
    end

    return math.Clamp(math.sqrt(mass / config.ImpactSoundReferenceMass), 0.5, 1)
end

local function playImpactSound(ragdoll, data)
    if not enabled:GetBool() or not IsValid(ragdoll) then
        return
    end

    local speed = getRelativeSpeed(data)
    local minSpeed = minimumSpeed:GetFloat()
    if speed < minSpeed then
        return
    end

    local now = CurTime()
    if now < (nextSoundTime[ragdoll] or 0) then
        return
    end
    nextSoundTime[ragdoll] = now + cooldown:GetFloat()

    local volumeRange = math.max(maxVolumeSpeed:GetFloat() - minSpeed, 1)
    local volume = math.Clamp((speed - minSpeed) / volumeRange, 0.2, 1)
        * getContactMassScale(ragdoll, data)
    local impactType = speed >= hardImpactSpeed:GetFloat() and "hard" or "soft"
    local sounds = getSurfaceProfile(data)[impactType]
    local soundPath = sounds[math.random(#sounds)]

    ragdoll:EmitSound(soundPath, 70, math.random(95, 105), volume)
    if AGCDoll.Debug and AGCDoll.Debug.IncrementStat then
        AGCDoll.Debug.IncrementStat("soundsPlayed")
    end
end

local function attachImpactSound(ragdoll)
    if not IsValid(ragdoll) or ragdoll:GetClass() ~= "prop_ragdoll" or attached[ragdoll] then
        return
    end

    attached[ragdoll] = true
    ragdoll:AddCallback("PhysicsCollide", playImpactSound)
end

hook.Add("OnEntityCreated", "AGCDoll.AttachImpactSound", function(entity)
    if not IsValid(entity) or entity:GetClass() ~= "prop_ragdoll" then
        return
    end

    timer.Simple(0, function()
        attachImpactSound(entity)
    end)
end)

hook.Add("CreateEntityRagdoll", "AGCDoll.AttachCreatedRagdollSound", function(_, ragdoll)
    attachImpactSound(ragdoll)
end)

hook.Add("EntityRemoved", "AGCDoll.CleanupImpactSound", function(entity)
    if not entity then return end
    nextSoundTime[entity] = nil
    attached[entity] = nil
end)

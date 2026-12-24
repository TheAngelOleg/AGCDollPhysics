AGCDoll = AGCDoll or {}

local debugHitZones = CreateConVar(
    "agc_doll_debug_hit_zones",
    "0",
    FCVAR_ARCHIVE,
    "Print the resolved NPC ragdoll hit zone to the server console."
)

local hitZones = {
    {name = "head", region = "head", bones = {"head"}},
    {name = "neck", region = "head", bones = {"neck"}},
    {name = "chest", region = "torso", bones = {"spine", "chest", "thorax"}},
    {name = "abdomen", region = "torso", bones = {"pelvis", "hip", "stomach", "abdomen"}},
    {name = "upper_arm", region = "arm", bones = {"upperarm"}},
    {name = "forearm", region = "arm", bones = {"forearm"}},
    {name = "hand", region = "arm", bones = {"hand", "finger"}},
    {name = "thigh", region = "leg", bones = {"thigh"}},
    {name = "lower_leg", region = "leg", bones = {"calf", "shin", "leg"}},
    {name = "foot", region = "leg", bones = {"foot", "toe"}}
}

local function hasBonePart(boneName, part)
    return string.find(boneName, part, 1, true) ~= nil
end

local function classifyBoneName(boneName)
    local name = string.lower(boneName or "")
    for _, zone in ipairs(hitZones) do
        for _, part in ipairs(zone.bones) do
            if hasBonePart(name, part) then
                return zone.region, zone.name
            end
        end
    end
end

AGCDoll.ClassifyBoneName = classifyBoneName

local function makeZoneName(zone, side)
    return side and side .. "_" .. zone or zone
end

function AGCDoll.ClassifyEntityImpact(target, position)
    if not IsValid(target)
        or not isvector(position)
        or type(target.GetCollisionBounds) ~= "function" then
        return "torso"
    end

    local mins, maxs = target:GetCollisionBounds()
    local height = maxs.z - mins.z
    if height <= 0 then
        return "torso"
    end

    local heightRatio = (position.z - target:GetPos().z - mins.z) / height
    if heightRatio >= 0.78 then
        return "head"
    end
    if heightRatio <= 0.4 then
        return "leg"
    end

    return "torso"
end

AGCDoll.ClassifyNPCImpact = AGCDoll.ClassifyEntityImpact

function AGCDoll.GetBoneSide(boneName)
    if type(boneName) ~= "string" then
        return nil
    end

    local name = string.lower(boneName or "")
    local side
    for token in string.gmatch(name, "[%w]+") do
        local tokenSide
        if token == "left" or token == "l" then
            tokenSide = "left"
        elseif token == "right" or token == "r" then
            tokenSide = "right"
        end

        if tokenSide then
            if side and side ~= tokenSide then
                return nil
            end
            side = tokenSide
        end
    end
    return side
end

function AGCDoll.GetPhysicsBoneName(ragdoll, physicsIndex)
    if not IsValid(ragdoll)
        or type(physicsIndex) ~= "number"
        or physicsIndex < 0
        or physicsIndex >= ragdoll:GetPhysicsObjectCount() then
        return ""
    end

    local boneIndex = ragdoll:TranslatePhysBoneToBone(physicsIndex)
    if type(boneIndex) ~= "number" or boneIndex < 0 then
        return ""
    end

    return string.lower(ragdoll:GetBoneName(boneIndex) or "")
end

function AGCDoll.ClassifyPhysicsHit(ragdoll, hitObject, fallbackRegion)
    if not IsValid(ragdoll) then
        return fallbackRegion
    end
    if not IsValid(hitObject) then
        return fallbackRegion
    end

    for index = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        if ragdoll:GetPhysicsObjectNum(index) == hitObject then
            local boneName = AGCDoll.GetPhysicsBoneName(ragdoll, index)
            if boneName == "" then
                return fallbackRegion
            end
            local side = AGCDoll.GetBoneSide(boneName)
            local region, zone = classifyBoneName(boneName)
            zone = makeZoneName(zone or fallbackRegion, side)
            if debugHitZones:GetBool() then
                print("[AGC Doll] Ragdoll hit zone: " .. zone)
            end
            return region or fallbackRegion, side, zone
        end
    end

    local zone = makeZoneName(fallbackRegion, nil)
    if debugHitZones:GetBool() then
        print("[AGC Doll] Ragdoll hit zone: " .. zone)
    end
    return fallbackRegion, nil, zone
end

AGCDoll.ClassifyNPCPhysicsHit = AGCDoll.ClassifyPhysicsHit

local config = AGCDoll.Config
local lastReaction = {}
local reactionVersion = {}
local reactionCleanupTime = 0

local enabled = CreateConVar(
    "agc_doll_npc_reactions",
    "1",
    FCVAR_ARCHIVE,
    "Enable AGC Doll hit reactions for NPCs."
)
local minimumDamage = CreateConVar(
    "agc_doll_npc_reaction_min_damage",
    tostring(config.NPCReactionMinDamage),
    FCVAR_ARCHIVE,
    "Minimum damage required to trigger an NPC hit reaction.",
    0,
    1000
)
local cooldown = CreateConVar(
    "agc_doll_npc_reaction_cooldown",
    tostring(config.NPCReactionCooldown),
    FCVAR_ARCHIVE,
    "Minimum time between hit reactions from one NPC.",
    0.5,
    5
)
local function playPainSound(npc, damage)
    if not IsValid(npc) or npc:Health() <= 0 then
        return
    end
    
    local sounds = AGCDoll.GetNPCPainSounds and AGCDoll.GetNPCPainSounds(npc)
    
    if not sounds or #sounds == 0 then
        return
    end

    local sound = sounds[math.random(#sounds)]
    local volume = math.min(1, damage / 50)
    
    if AGCDoll.API and not AGCDoll.API.CallEvent("PreNPCReaction", npc, damage, sound, volume) then
        return
    end
    
    npc:EmitSound(sound, 75, 100, volume)
    
    if AGCDoll.API then
        AGCDoll.API.CallEvent("PostNPCReaction", npc, damage, sound, volume)
    end
end

local function reactToDamage(npc, damageInfo)
    if not enabled:GetBool()
        or not IsValid(npc)
        or not npc:IsNPC()
        or damageInfo:GetDamage() < minimumDamage:GetFloat()
        or damageInfo:GetDamage() >= npc:Health() then
        return
    end

    reactionVersion[npc] = (reactionVersion[npc] or 0) + 1
    local version = reactionVersion[npc]
    local damage = damageInfo:GetDamage()
    local now = CurTime()
    if now < (lastReaction[npc] or 0) then
        return
    end
    lastReaction[npc] = now + cooldown:GetFloat()
    
    timer.Simple(0, function()
        if not IsValid(npc)
            or not npc:IsNPC()
            or npc:Health() <= 0
            or reactionVersion[npc] ~= version then
            return
        end

        playPainSound(npc, damage)
    end)
    
    if now > reactionCleanupTime then
        reactionCleanupTime = now + 10
        
        for entity, _ in pairs(lastReaction) do
            if not IsValid(entity) then
                lastReaction[entity] = nil
                reactionVersion[entity] = nil
            end
        end
    end
end

hook.Add("EntityTakeDamage", "AGCDoll.NPCReactions", reactToDamage)

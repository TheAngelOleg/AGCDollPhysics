util.AddNetworkString("AGCDoll.SyncSettings")
util.AddNetworkString("AGCDoll.SetSetting")
util.AddNetworkString("AGCDoll.ResetSettings")

local config = AGCDoll.Config
local SETTING_COUNT_BITS = 6
local MAX_SETTING_COUNT = 2 ^ SETTING_COUNT_BITS - 1
local settings = {
    agc_doll_active_body = { kind = "bool", default = tostring(config.ActiveBodyEnabled) },
    agc_doll_npc_reactions = { kind = "bool", default = "1" },
    agc_doll_sounds = { kind = "bool", default = "1" },
    agc_doll_debug_hit_zones = { kind = "bool", default = "0" },
    agc_doll_force_scale = { kind = "number", default = config.ImpactForceScale, min = 0, max = 2 },
    agc_doll_max_impulse = { kind = "number", default = config.MaxImpactImpulse, min = 0, max = 50000 },
    agc_doll_core_impulse_scale = { kind = "number", default = config.CoreImpulseScale, min = 0, max = 1 },
    agc_doll_max_core_impulse = { kind = "number", default = config.MaxCoreImpulse, min = 0, max = 10000 },
    agc_doll_momentum_scale = { kind = "number", default = config.MovementMomentumScale, min = 0, max = 10 },
    agc_doll_max_momentum_impulse = { kind = "number", default = config.MaxMovementImpulse, min = 0, max = 10000 },
    agc_doll_npc_stumble_balance_duration = { kind = "number", default = config.NPCDeathStumbleDuration, min = 0.1, max = 5 },
    agc_doll_npc_limb_stumble_duration_scale = { kind = "number", default = config.NPCDeathLimbStumbleDurationScale, min = 0.1, max = 20 },
    agc_doll_npc_limb_leg_buckling_scale = { kind = "number", default = config.NPCDeathLimbLegBucklingScale, min = 0, max = 5 },
    agc_doll_npc_limb_disable_wound_reach = { kind = "bool", default = tostring(config.NPCDeathLimbDisableWoundReach) },
    agc_doll_npc_reaction_min_damage = { kind = "number", default = config.NPCReactionMinDamage, min = 0, max = 1000 },
    agc_doll_npc_reaction_cooldown = { kind = "number", default = config.NPCReactionCooldown, min = 0.5, max = 5 },
    agc_doll_sound_min_speed = { kind = "number", default = config.ImpactSoundMinSpeed, min = 20, max = 1000 },
    agc_doll_sound_hard_speed = { kind = "number", default = config.ImpactSoundHardSpeed, min = 100, max = 2000 },
    agc_doll_sound_max_volume_speed = { kind = "number", default = config.ImpactSoundMaxVolumeSpeed, min = 200, max = 5000 },
    agc_doll_sound_cooldown = { kind = "number", default = config.ImpactSoundCooldown, min = 0.1, max = 3 },
    agc_doll_post_death_twitch = { kind = "bool", default = tostring(config.PostDeathTwitchEnabled) },
    agc_doll_post_death_twitch_duration = { kind = "number", default = config.PostDeathTwitchDuration, min = 0.5, max = 10 },
    agc_doll_post_death_twitch_interval = { kind = "number", default = config.PostDeathTwitchInterval, min = 0.05, max = 1 },
    agc_doll_post_death_twitch_impulse_scale = { kind = "number", default = config.PostDeathTwitchImpulseScale, min = 0, max = 3 },
    agc_doll_post_death_twitch_max_impulse = { kind = "number", default = config.PostDeathTwitchMaxImpulse, min = 0, max = 10000 },
    agc_doll_post_death_twitch_torque_scale = { kind = "number", default = config.PostDeathTwitchTorqueScale, min = 0, max = 50 },
    agc_doll_post_death_twitch_damage_scale = { kind = "number", default = config.PostDeathTwitchDamageScale, min = 0, max = 0.5 },
    agc_doll_post_death_twitch_damage_max = { kind = "number", default = config.PostDeathTwitchDamageMax, min = 1, max = 50 },
    agc_doll_post_death_twitch_limb_boost = { kind = "number", default = config.PostDeathTwitchLimbBoost, min = 1, max = 5 },
}

local function canChangeSettings(ply)
    if not IsValid(ply) then
        return false
    end

    return game.SinglePlayer()
        or ply:IsListenServerHost()
        or ply:IsSuperAdmin()
end

local function sendSettings(ply)
    local settingCount = table.Count(settings)
    if settingCount > MAX_SETTING_COUNT then
        ErrorNoHalt("[AGC Doll] Too many settings for the settings network message.\n")
        return
    end

    net.Start("AGCDoll.SyncSettings")
    net.WriteUInt(settingCount, SETTING_COUNT_BITS)

    for name, definition in pairs(settings) do
        local convar = GetConVar(name)
        local value = tostring(definition.default)
        if convar then
            value = definition.kind == "bool"
                and (convar:GetBool() and "1" or "0")
                or convar:GetString()
        end
        net.WriteString(name)
        net.WriteString(value)
    end

    net.Send(ply)
end

net.Receive("AGCDoll.SyncSettings", function(_, ply)
    if not canChangeSettings(ply) then
        return
    end
    sendSettings(ply)
end)

net.Receive("AGCDoll.SetSetting", function(_, ply)
    if not canChangeSettings(ply) then
        return
    end

    local name = net.ReadString()
    local value = net.ReadString()
    local definition = settings[name]
    if not definition then
        return
    end

    local convar = GetConVar(name)
    if not convar then
        return
    end

    if definition.kind == "bool" then
        convar:SetString(tostring(value) == "1" and "1" or "0")
    else
        local number = tonumber(value)
        if number then
            convar:SetFloat(math.Clamp(number, definition.min, definition.max))
        end
    end

    sendSettings(ply)
end)

local function syncUnifiedActiveBodyConVars(value)
    local normalized = tostring(value) == "1" and "1" or "0"
    for _, name in ipairs({ "agc_doll_enabled", "agc_doll_npc_stumble" }) do
        local convar = GetConVar(name)
        if convar and convar:GetString() ~= normalized then
            convar:SetString(normalized)
        end
    end
end

cvars.AddChangeCallback("agc_doll_active_body", function(_, _, newValue)
    syncUnifiedActiveBodyConVars(newValue)
end, "AGCDoll.SyncUnifiedActiveBody")

local activeBodyConVar = GetConVar("agc_doll_active_body")
if activeBodyConVar then
    syncUnifiedActiveBodyConVars(activeBodyConVar:GetBool() and "1" or "0")
end

net.Receive("AGCDoll.ResetSettings", function(_, ply)
    if not canChangeSettings(ply) then
        return
    end

    for name, definition in pairs(settings) do
        local convar = GetConVar(name)
        if convar then
            if definition.kind == "bool" then
                convar:SetString(tostring(definition.default) == "1" and "1" or "0")
            else
                convar:SetString(tostring(definition.default))
            end
        end
    end

    sendSettings(ply)
end)

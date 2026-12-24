if SERVER then
    AddCSLuaFile("agc_doll/shared/sh_config.lua")
    AddCSLuaFile("agc_doll/shared/sh_constants.lua")
    AddCSLuaFile("agc_doll/shared/sh_api.lua")
    AddCSLuaFile("agc_doll/client/cl_settings.lua")
end

include("agc_doll/shared/sh_config.lua")
include("agc_doll/shared/sh_constants.lua")
include("agc_doll/shared/sh_api.lua")

if SERVER then
    include("agc_doll/server/sv_npc_sounds.lua")
    include("agc_doll/server/sv_debug.lua")
    include("agc_doll/server/sv_npc_hit_regions.lua")
    include("agc_doll/server/sv_npc_death_reactions.lua")
    include("agc_doll/server/sv_procedural_death.lua")
    include("agc_doll/server/sv_active_body.lua")
    include("agc_doll/server/sv_procedural_fall.lua")
    include("agc_doll/server/sv_impact_sounds.lua")
    include("agc_doll/server/sv_npc_reactions.lua")
    include("agc_doll/server/sv_settings.lua")
    include("agc_doll/server/sv_post_death_twitch.lua")
    
    print("[AGC Doll] Version " .. (AGCDoll.API and AGCDoll.API.Version or "1.0.0") .. " loaded successfully!")
else
    include("agc_doll/client/cl_settings.lua")
end

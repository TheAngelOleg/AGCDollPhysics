-- Debug visualization and diagnostics for AGC Doll
AGCDoll.Debug = AGCDoll.Debug or {}

local debugEnabled = CreateConVar(
    "agc_doll_debug",
    "0",
    FCVAR_ARCHIVE,
    "Enable AGC Doll debug visualization."
)

local debugImpactVectors = CreateConVar(
    "agc_doll_debug_impact_vectors",
    "0",
    FCVAR_ARCHIVE,
    "Show impact force vectors."
)

local debugHitRegions = CreateConVar(
    "agc_doll_debug_hit_regions",
    "0",
    FCVAR_ARCHIVE,
    "Show NPC hit region classifications."
)

local debugPhysicsObjects = CreateConVar(
    "agc_doll_debug_physics",
    "0",
    FCVAR_ARCHIVE,
    "Show ragdoll physics object IDs."
)

local debugStats = CreateConVar(
    "agc_doll_debug_stats",
    "0",
    FCVAR_ARCHIVE,
    "Show performance statistics."
)

local stats = {
    ragdollsProcessed = 0,
    impactsApplied = 0,
    soundsPlayed = 0,
    activeControllers = 0,
    lastReset = CurTime()
}

function AGCDoll.Debug.IncrementStat(stat)
    if stats[stat] then
        stats[stat] = stats[stat] + 1
    end
end

function AGCDoll.Debug.SetStat(stat, value)
    if stats[stat] ~= nil then
        stats[stat] = value
    end
end

function AGCDoll.Debug.GetStats()
    local runtime = CurTime() - stats.lastReset
    return {
        ragdollsProcessed = stats.ragdollsProcessed,
        impactsApplied = stats.impactsApplied,
        soundsPlayed = stats.soundsPlayed,
        activeControllers = stats.activeControllers,
        runtime = runtime,
        ragdollsPerSecond = runtime > 0 and (stats.ragdollsProcessed / runtime) or 0,
        impactsPerSecond = runtime > 0 and (stats.impactsApplied / runtime) or 0
    }
end

function AGCDoll.Debug.ResetStats()
    stats.ragdollsProcessed = 0
    stats.impactsApplied = 0
    stats.soundsPlayed = 0
    stats.activeControllers = 0
    stats.lastReset = CurTime()
end

function AGCDoll.Debug.DrawImpactVector(position, force, duration)
    if not debugEnabled:GetBool() or not debugImpactVectors:GetBool() then
        return
    end
    
    duration = duration or 5
    local endPos = position + force * 0.01
    
    debugoverlay.Line(position, endPos, duration, Color(255, 0, 0), true)
    debugoverlay.Sphere(position, 2, duration, Color(255, 255, 0), true)
    debugoverlay.Text(position, string.format("Force: %.0f", force:Length()), duration)
end

function AGCDoll.Debug.DrawHitRegion(ragdoll, region, zone, side, duration)
    if not debugEnabled:GetBool() or not debugHitRegions:GetBool() then
        return
    end
    
    if not IsValid(ragdoll) then return end
    
    duration = duration or 5
    local pos = ragdoll:WorldSpaceCenter()
    local text = string.format("Region: %s\nZone: %s\nSide: %s", region or "unknown", zone or "unknown", side or "none")
    
    debugoverlay.Text(pos + Vector(0, 0, 20), text, duration)
end

function AGCDoll.Debug.DrawPhysicsObjects(ragdoll, duration)
    if not debugEnabled:GetBool() or not debugPhysicsObjects:GetBool() then
        return
    end
    
    if not IsValid(ragdoll) then return end
    
    duration = duration or 5
    
    for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local phys = ragdoll:GetPhysicsObjectNum(i)
        if IsValid(phys) then
            local pos = phys:GetPos()
            local mass = phys:GetMass()
            
            debugoverlay.Sphere(pos, 3, duration, Color(0, 255, 0), true)
            debugoverlay.Text(pos, string.format("#%d\nMass: %.1f", i, mass), duration)
        end
    end
end

function AGCDoll.Debug.PrintStats()
    local s = AGCDoll.Debug.GetStats()
    
    print("=== AGC Doll Statistics ===")
    print(string.format("Runtime: %.1f seconds", s.runtime))
    print(string.format("Ragdolls processed: %d (%.2f/s)", s.ragdollsProcessed, s.ragdollsPerSecond))
    print(string.format("Impacts applied: %d (%.2f/s)", s.impactsApplied, s.impactsPerSecond))
    print(string.format("Sounds played: %d", s.soundsPlayed))
    print(string.format("Active controllers: %d", s.activeControllers))
    print("===========================")
end

function AGCDoll.Debug.ShowHUD(ply)
    if not debugEnabled:GetBool() or not debugStats:GetBool() then
        return
    end
    
    local s = AGCDoll.Debug.GetStats()
    
    local text = string.format(
        "AGC Doll Debug\n" ..
        "Ragdolls: %d (%.1f/s)\n" ..
        "Impacts: %d (%.1f/s)\n" ..
        "Sounds: %d\n" ..
        "Controllers: %d",
        s.ragdollsProcessed, s.ragdollsPerSecond,
        s.impactsApplied, s.impactsPerSecond,
        s.soundsPlayed,
        s.activeControllers
    )
    
    debugoverlay.ScreenText(0.85, 0.1, text, 0, Color(255, 255, 255))
end

concommand.Add("agc_doll_debug_stats", function(ply, cmd, args)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:PrintMessage(HUD_PRINTCONSOLE, "You must be an admin to use this command.")
        return
    end
    
    AGCDoll.Debug.PrintStats()
end, nil, "Print AGC Doll performance statistics.")

concommand.Add("agc_doll_debug_reset", function(ply, cmd, args)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:PrintMessage(HUD_PRINTCONSOLE, "You must be an admin to use this command.")
        return
    end
    
    AGCDoll.Debug.ResetStats()
    print("[AGC Doll] Statistics reset.")
end, nil, "Reset AGC Doll performance statistics.")

concommand.Add("agc_doll_list_npc_sounds", function(ply, cmd, args)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:PrintMessage(HUD_PRINTCONSOLE, "You must be an admin to use this command.")
        return
    end
    
    local classes = AGCDoll.GetRegisteredNPCClasses()
    
    print("=== AGC Doll NPC Sound Profiles ===")
    for _, class in ipairs(classes) do
        local sounds = AGCDoll.GetNPCPainSounds(class)
        local count = sounds and #sounds or 0
        print(string.format("  %s: %d sound(s)", class, count))
    end
    print("===================================")
end, nil, "List all registered NPC pain sound profiles.")

local function updateDebugHUD()
    if debugEnabled:GetBool() and debugStats:GetBool() then
        hook.Add("Think", "AGCDoll.DebugHUD", function()
            AGCDoll.Debug.ShowHUD()
        end)
    else
        hook.Remove("Think", "AGCDoll.DebugHUD")
    end
end

cvars.AddChangeCallback("agc_doll_debug_stats", function(convar, oldValue, newValue)
    updateDebugHUD()
end, "AGCDoll.DebugHUDStats")

cvars.AddChangeCallback("agc_doll_debug", function()
    updateDebugHUD()
end, "AGCDoll.DebugHUDEnabled")

updateDebugHUD()

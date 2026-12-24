-- AGC Doll Public API
-- Provides hooks and functions for other addons to integrate with AGC Doll

AGCDoll.API = AGCDoll.API or {}
AGCDoll.API.Version = "1.2.0"

-- Registered callbacks for external addons
local callbacks = {
    PreRagdollImpact = {},
    PostRagdollImpact = {},
    PreNPCReaction = {},
    PostNPCReaction = {},
    PreDeathController = {},
    PostDeathController = {},
    PreImpactSound = {},
    PostImpactSound = {},
}

-- Register a callback for a specific event
-- @param eventName string: Name of the event (e.g., "PreRagdollImpact")
-- @param id string: Unique identifier for this callback
-- @param callback function: Function to call when the event fires
-- @return boolean: Success status
function AGCDoll.API.RegisterCallback(eventName, id, callback)
    if not callbacks[eventName] then
        ErrorNoHaltWithStack("[AGC Doll API] Unknown event: " .. tostring(eventName))
        return false
    end
    
    if type(callback) ~= "function" then
        ErrorNoHaltWithStack("[AGC Doll API] Callback must be a function")
        return false
    end
    
    callbacks[eventName][id] = callback
    return true
end

-- Unregister a callback
-- @param eventName string: Name of the event
-- @param id string: Unique identifier for the callback
function AGCDoll.API.UnregisterCallback(eventName, id)
    if callbacks[eventName] then
        callbacks[eventName][id] = nil
    end
end

-- Call all registered callbacks for an event
-- @param eventName string: Name of the event
-- @param ... any: Arguments to pass to callbacks
-- @return boolean: false if any callback returned false (cancels operation)
function AGCDoll.API.CallEvent(eventName, ...)
    if not callbacks[eventName] then return true end
    
    for id, callback in pairs(callbacks[eventName]) do
        local success, result = pcall(callback, ...)
        if not success then
            ErrorNoHaltWithStack("[AGC Doll API] Error in callback '" .. id .. "': " .. tostring(result))
        elseif result == false then
            return false
        end
    end
    
    return true
end

-- Get current configuration value
-- @param key string: Configuration key
-- @return any: Configuration value or nil
function AGCDoll.API.GetConfig(key)
    return AGCDoll.Config and AGCDoll.Config[key]
end

-- Override configuration value at runtime
-- @param key string: Configuration key
-- @param value any: New value
-- @return boolean: Success status
function AGCDoll.API.SetConfig(key, value)
    if not AGCDoll.Config then
        ErrorNoHaltWithStack("[AGC Doll API] Config table not initialized")
        return false
    end
    
    if AGCDoll.Config[key] == nil then
        ErrorNoHaltWithStack("[AGC Doll API] Unknown config key: " .. tostring(key))
        return false
    end
    
    AGCDoll.Config[key] = value
    return true
end

if SERVER then
    -- Register custom NPC pain sounds
    -- @param npcClass string: NPC class name (e.g., "npc_combine_s")
    -- @param gender string: "male", "female", or "none"
    -- @param sounds table: Array of sound file paths
    function AGCDoll.API.RegisterNPCPainSounds(npcClass, gender, sounds)
        AGCDoll.CustomNPCPainSounds = AGCDoll.CustomNPCPainSounds or {}
        AGCDoll.CustomNPCPainSounds[npcClass] = {
            gender = gender,
            sounds = sounds
        }
    end
    
    -- Get registered pain sounds for an NPC
    -- @param npc Entity: NPC entity
    -- @return table|nil: Sound configuration or nil
    function AGCDoll.API.GetNPCPainSounds(npc)
        if not IsValid(npc) then return nil end
        
        local class = npc:GetClass()
        return AGCDoll.CustomNPCPainSounds and AGCDoll.CustomNPCPainSounds[class]
    end
    
    -- Force apply procedural impact to a ragdoll
    -- @param ragdoll Entity: Ragdoll entity
    -- @param position Vector: Impact position
    -- @param force Vector: Impact force
    -- @param damage number: Damage amount
    function AGCDoll.API.ApplyProceduralImpact(ragdoll, position, force, damage)
        if not IsValid(ragdoll) then return end
        
        local impact = {
            position = Vector(position.x, position.y, position.z),
            force = Vector(force.x, force.y, force.z),
            damage = damage or 0,
            expires = CurTime() + (AGCDoll.Config.ImpactMemorySeconds or 1)
        }
        
        if AGCDoll.ApplyProceduralImpactInternal then
            AGCDoll.ApplyProceduralImpactInternal(ragdoll, impact)
        end
    end
end

-- Debug: Print all registered callbacks
function AGCDoll.API.DebugPrintCallbacks()
    print("[AGC Doll API] Registered callbacks:")
    for eventName, eventCallbacks in pairs(callbacks) do
        local count = table.Count(eventCallbacks)
        if count > 0 then
            print("  " .. eventName .. ": " .. count .. " callback(s)")
            for id, _ in pairs(eventCallbacks) do
                print("    - " .. id)
            end
        end
    end
end

-- Debug: Get API statistics
function AGCDoll.API.GetStats()
    local stats = {
        version = AGCDoll.API.Version,
        events = {},
        totalCallbacks = 0
    }
    
    for eventName, eventCallbacks in pairs(callbacks) do
        local count = table.Count(eventCallbacks)
        stats.events[eventName] = count
        stats.totalCallbacks = stats.totalCallbacks + count
    end
    
    return stats
end

-- Example usage for addon developers:
--[[
    -- Register a callback to modify impact force
    AGCDoll.API.RegisterCallback("PreRagdollImpact", "MyAddon", function(ragdoll, impact)
        -- Modify impact force
        impact.force = impact.force * 2
        -- Return false to cancel the impact
        -- return false
    end)
    
    -- Register custom NPC pain sounds
    AGCDoll.API.RegisterNPCPainSounds("npc_zombie", "none", {
        "npc/zombie/zombie_pain1.wav",
        "npc/zombie/zombie_pain2.wav",
    })
    
    -- Get current configuration
    local maxImpulse = AGCDoll.API.GetConfig("MaxImpactImpulse")
    
    -- Override configuration
    AGCDoll.API.SetConfig("MaxImpactImpulse", 10000)
]]

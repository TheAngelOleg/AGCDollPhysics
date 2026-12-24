-- AGC Doll Constants
-- Centralized constants to eliminate magic numbers

AGCDoll.Constants = {
    -- Physics limits
    MAX_PHYSICS_VELOCITY = 4000,
    MIN_PHYSICS_MASS = 0.1,
    PHYSICS_EPSILON = 0.001,
    
    -- Impact thresholds
    MIN_IMPACT_FORCE = 100,
    IMPACT_FORCE_EPSILON = 1,
    
    -- Cleanup intervals
    CLEANUP_INTERVAL = 5,
    MEMORY_CLEANUP_THRESHOLD = 50,
    
    -- Sound parameters
    DEFAULT_SOUND_LEVEL = 75,
    DEFAULT_SOUND_PITCH = 100,
    MAX_SOUND_VOLUME = 1.0,
    
    -- Timer precision
    NEXT_FRAME_DELAY = 0,
    PHYSICS_STEP_DELAY = 0.01,
    
    -- Ragdoll identification
    RAGDOLL_CLASS = "prop_ragdoll",
    
    -- Default durations
    DEFAULT_CONTROLLER_DURATION = 1.0,
    DEFAULT_TWITCH_DURATION = 2.5,
    
    -- Performance limits
    MAX_CONCURRENT_CONTROLLERS = 32,
    MAX_RAGDOLL_PARTS = 128,
    
    -- Debug colors
    DEBUG_COLOR_FORCE = Color(255, 0, 0),
    DEBUG_COLOR_POSITION = Color(255, 255, 0),
    DEBUG_COLOR_PHYSICS = Color(0, 255, 0),
    DEBUG_COLOR_TEXT = Color(255, 255, 255),
    
    -- Body regions
    REGION_HEAD = "head",
    REGION_TORSO = "torso",
    REGION_ARM = "arm",
    REGION_LEG = "leg",
    REGION_UNKNOWN = "unknown",
    
    -- NPC gender types
    GENDER_MALE = "male",
    GENDER_FEMALE = "female",
    GENDER_NONE = "none",
    
    -- ConVar flags
    CVAR_FLAGS_DEFAULT = FCVAR_ARCHIVE,
    
    -- Vector operations
    VECTOR_ZERO = Vector(0, 0, 0),
    VECTOR_UP = Vector(0, 0, 1),
}

-- Helper functions for constants
function AGCDoll.Constants.IsValidRegion(region)
    return region == AGCDoll.Constants.REGION_HEAD
        or region == AGCDoll.Constants.REGION_TORSO
        or region == AGCDoll.Constants.REGION_ARM
        or region == AGCDoll.Constants.REGION_LEG
end

function AGCDoll.Constants.IsValidGender(gender)
    return gender == AGCDoll.Constants.GENDER_MALE
        or gender == AGCDoll.Constants.GENDER_FEMALE
        or gender == AGCDoll.Constants.GENDER_NONE
end

-- Validation helpers
function AGCDoll.Constants.ClampVelocity(velocity)
    if velocity:Length() > AGCDoll.Constants.MAX_PHYSICS_VELOCITY then
        return velocity:GetNormalized() * AGCDoll.Constants.MAX_PHYSICS_VELOCITY
    end
    return velocity
end

function AGCDoll.Constants.IsValidMass(mass)
    return mass >= AGCDoll.Constants.MIN_PHYSICS_MASS
end

function AGCDoll.Constants.IsSignificantForce(force)
    return isvector(force) and force:LengthSqr() > (AGCDoll.Constants.IMPACT_FORCE_EPSILON * AGCDoll.Constants.IMPACT_FORCE_EPSILON)
end

-- Performance monitoring thresholds
AGCDoll.Constants.Performance = {
    WARNING_RAGDOLLS_PER_SECOND = 10,
    WARNING_ACTIVE_CONTROLLERS = 20,
    WARNING_MEMORY_USAGE_MB = 50,
}

-- Error messages
AGCDoll.Constants.Errors = {
    INVALID_ENTITY = "[AGC Doll] Invalid entity",
    INVALID_RAGDOLL = "[AGC Doll] Invalid ragdoll",
    INVALID_PHYSICS_OBJECT = "[AGC Doll] Invalid physics object",
    NO_CONFIG = "[AGC Doll] Configuration not initialized",
    API_ERROR = "[AGC Doll API] Error: %s",
}

function AGCDoll.Constants.LogError(errorType, ...)
    local message = string.format(errorType, ...)
    ErrorNoHaltWithStack(message)
end

-- Version compatibility
AGCDoll.Constants.Version = {
    MAJOR = 1,
    MINOR = 2,
    PATCH = 0,
    
    ToString = function()
        return string.format("%d.%d.%d", 
            AGCDoll.Constants.Version.MAJOR,
            AGCDoll.Constants.Version.MINOR,
            AGCDoll.Constants.Version.PATCH
        )
    end
}

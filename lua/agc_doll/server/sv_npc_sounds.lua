-- Enhanced NPC pain sound system with extensibility
AGCDoll.CustomNPCPainSounds = AGCDoll.CustomNPCPainSounds or {}

local defaultPainSounds = {
    male = {
        "vo/npc/male01/pain01.wav",
        "vo/npc/male01/pain02.wav",
        "vo/npc/male01/pain03.wav",
        "vo/npc/male01/pain04.wav",
        "vo/npc/male01/pain05.wav",
        "vo/npc/male01/pain06.wav",
        "vo/npc/male01/pain07.wav",
        "vo/npc/male01/pain08.wav",
        "vo/npc/male01/pain09.wav"
    },
    female = {
        "vo/npc/female01/pain01.wav",
        "vo/npc/female01/pain02.wav",
        "vo/npc/female01/pain03.wav",
        "vo/npc/female01/pain04.wav",
        "vo/npc/female01/pain05.wav",
        "vo/npc/female01/pain06.wav",
        "vo/npc/female01/pain07.wav",
        "vo/npc/female01/pain08.wav",
        "vo/npc/female01/pain09.wav"
    }
}

-- NPC class to sound profile mapping
local npcSoundProfiles = {
    -- Citizens
    ["npc_citizen"] = {type = "dynamic", model_gender = true},
    ["npc_alyx"] = {type = "static", gender = "female"},
    ["npc_barney"] = {type = "static", gender = "male"},
    ["npc_monk"] = {type = "static", gender = "male"},
    
    -- Combine
    ["npc_combine_s"] = {
        type = "custom",
        sounds = {
            "npc/combine_soldier/pain1.wav",
            "npc/combine_soldier/pain2.wav",
            "npc/combine_soldier/pain3.wav"
        }
    },
    ["npc_metropolice"] = {
        type = "custom",
        sounds = {
            "npc/metropolice/pain1.wav",
            "npc/metropolice/pain2.wav",
            "npc/metropolice/pain3.wav",
            "npc/metropolice/pain4.wav"
        }
    },
    
    -- Zombies
    ["npc_zombie"] = {
        type = "custom",
        sounds = {
            "npc/zombie/zombie_pain1.wav",
            "npc/zombie/zombie_pain2.wav",
            "npc/zombie/zombie_pain3.wav",
            "npc/zombie/zombie_pain4.wav",
            "npc/zombie/zombie_pain5.wav",
            "npc/zombie/zombie_pain6.wav"
        }
    },
    ["npc_fastzombie"] = {
        type = "custom",
        sounds = {
            "npc/fast_zombie/fz_scream1.wav"
        }
    },
    ["npc_poisonzombie"] = {
        type = "custom",
        sounds = {
            "npc/zombie_poison/pz_pain1.wav",
            "npc/zombie_poison/pz_pain2.wav",
            "npc/zombie_poison/pz_pain3.wav"
        }
    },
    
    -- Antlions
    ["npc_antlion"] = {
        type = "custom",
        sounds = {
            "npc/antlion/pain1.wav",
            "npc/antlion/pain2.wav"
        }
    },
    ["npc_antlionguard"] = {
        type = "custom",
        sounds = {
            "npc/antlion_guard/angry1.wav",
            "npc/antlion_guard/angry2.wav",
            "npc/antlion_guard/angry3.wav"
        }
    },
    
    -- Headcrabs
    ["npc_headcrab"] = {
        type = "custom",
        sounds = {
            "npc/headcrab/pain1.wav",
            "npc/headcrab/pain2.wav",
            "npc/headcrab/pain3.wav"
        }
    },
    ["npc_headcrab_fast"] = {
        type = "custom",
        sounds = {
            "npc/headcrab_fast/pain1.wav",
            "npc/headcrab_fast/pain2.wav",
            "npc/headcrab_fast/pain3.wav"
        }
    },
    ["npc_headcrab_black"] = {
        type = "custom",
        sounds = {
            "npc/headcrab_poison/ph_pain1.wav",
            "npc/headcrab_poison/ph_pain2.wav",
            "npc/headcrab_poison/ph_pain3.wav"
        }
    },
    
    -- Vortigaunts
    ["npc_vortigaunt"] = {
        type = "custom",
        sounds = {
            "npc/vortigaunt/vortigaunt_pain01.wav",
            "npc/vortigaunt/vortigaunt_pain02.wav",
            "npc/vortigaunt/vortigaunt_pain03.wav",
            "npc/vortigaunt/vortigaunt_pain04.wav"
        }
    }
}

local function getModelGender(model)
    if not model then return "male" end
    
    model = string.lower(model)
    
    if string.find(model, "female") or string.find(model, "alyx") then
        return "female"
    end
    
    return "male"
end

function AGCDoll.GetNPCPainSounds(npc)
    local class
    if type(npc) == "string" then
        class = npc
    elseif IsValid(npc) then
        class = npc:GetClass()
    else
        return nil
    end
    
    if AGCDoll.CustomNPCPainSounds[class] then
        return AGCDoll.CustomNPCPainSounds[class].sounds
    end
    
    local profile = npcSoundProfiles[class]
    
    if not profile then
        return nil
    end
    
    if profile.type == "custom" then
        return profile.sounds
    end
    
    if profile.type == "dynamic" and profile.model_gender then
        local model = IsValid(npc) and npc:GetModel() or nil
        local gender = getModelGender(model)
        return defaultPainSounds[gender]
    end
    
    if profile.type == "static" and profile.gender then
        return defaultPainSounds[profile.gender]
    end
    
    return nil
end

function AGCDoll.RegisterNPCPainSounds(npcClass, sounds)
    if type(npcClass) ~= "string" or type(sounds) ~= "table" then
        ErrorNoHaltWithStack("[AGC Doll] Invalid arguments to RegisterNPCPainSounds")
        return false
    end
    
    AGCDoll.CustomNPCPainSounds[npcClass] = {
        sounds = sounds
    }
    
    return true
end

function AGCDoll.UnregisterNPCPainSounds(npcClass)
    AGCDoll.CustomNPCPainSounds[npcClass] = nil
end

function AGCDoll.GetRegisteredNPCClasses()
    local classes = {}
    
    for class, _ in pairs(npcSoundProfiles) do
        table.insert(classes, class)
    end
    
    for class, _ in pairs(AGCDoll.CustomNPCPainSounds) do
        if not npcSoundProfiles[class] then
            table.insert(classes, class)
        end
    end
    
    table.sort(classes)
    return classes
end

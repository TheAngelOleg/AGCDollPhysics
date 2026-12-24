local config = AGCDoll.Config
local enabled = CreateConVar(
    "agc_doll_active_body",
    tostring(config.ActiveBodyEnabled),
    FCVAR_ARCHIVE,
    "Enable the animation-driven active body after death."
)
local pendingRagdolls = setmetatable({}, { __mode = "k" })

function AGCDoll.IsActiveBody(ragdoll)
    if not IsValid(ragdoll) then
        return false
    end

    return pendingRagdolls[ragdoll] == true
        or IsValid(ragdoll.AGCDollActiveBodyController)
end

local function createActiveBody(ragdoll, model, sequence, cycle, playbackRate)
    if not enabled:GetBool()
        or not IsValid(ragdoll)
        or model ~= ragdoll:GetModel()
        or not ragdoll:LookupBone("ValveBiped.Bip01_Pelvis")
        or not ragdoll:LookupBone("ValveBiped.Bip01_Spine2")
        or IsValid(ragdoll.AGCDollActiveBodyController) then
        pendingRagdolls[ragdoll] = nil
        return
    end

    local controller = ents.Create("agc_doll_active_body_controller")
    if not IsValid(controller) then
        pendingRagdolls[ragdoll] = nil
        ErrorNoHalt("[AGC Doll] Failed to create active-body controller\n")
        return
    end

    controller.TargetRagdoll = ragdoll
    controller.TargetSequence = tonumber(sequence)
    controller.TargetCycle = tonumber(cycle) or 0
    controller.TargetPlaybackRate = tonumber(playbackRate) or 1
    controller:SetModel(ragdoll:GetModel())
    controller:SetPos(ragdoll:GetPos())
    controller:SetAngles(ragdoll:GetAngles())
    controller:Spawn()
    controller:Activate()

    if IsValid(controller) then
        ragdoll.AGCDollActiveBodyController = controller
    end
    pendingRagdolls[ragdoll] = nil
end

hook.Add("CreateEntityRagdoll", "AGCDoll.ActiveBody", function(owner, ragdoll)
    if not enabled:GetBool()
        or not IsValid(owner)
        or (not owner:IsPlayer() and not owner:IsNPC())
        or not IsValid(ragdoll) then
        return
    end

    local model = ragdoll:GetModel()
    if owner:GetModel() ~= model then
        return
    end

    local sequence = owner:GetSequence()
    if type(sequence) ~= "number" or sequence < 0 then
        return
    end

    local cycle = owner:GetCycle()
    local playbackRate = type(owner.GetPlaybackRate) == "function"
        and owner:GetPlaybackRate()
        or 1

    pendingRagdolls[ragdoll] = true
    timer.Simple(0, function()
        createActiveBody(ragdoll, model, sequence, cycle, playbackRate)
    end)
end)

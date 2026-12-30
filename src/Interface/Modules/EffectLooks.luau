local EffectLooks = {}

-- Types
export type Look = {
    ClassName : string,
    Properties : {[string] : any},
    Attributes : {[string] : any},
    IsWorldSpace : boolean,
}

-- Constants
const EDITOR_ATTRIBUTE_PREFIX = "EffectDesigner" -- Curve handles and color points

const LOOK_CLASSES = {
    ParticleEmitter = true,
    Beam = true,
    Trail = true,
}

const SKIPPED_PROPERTIES = {
    Name = true,
    Enabled = true,
    VelocitySpread = true, -- An old version of SpreadAngle that would overwrite it
}

-- Imports
local Modules = script.Parent
local ChangeHistory = require(Modules.ChangeHistory)
local PropertyMaps = require(Modules.PropertyMaps)
local WorldSpaceAcceleration = require(Modules.WorldSpaceAcceleration)

local function ReadProperties(instance : any) : {[string] : any}
    local Properties = {}

    for _, property in PropertyMaps.GetInspectorProperties(instance) do
        -- Attachments belong to one effect, so they stay as they are
        if not SKIPPED_PROPERTIES[property] and PropertyMaps.GetInstancePropertyClass(instance, property) == nil then
            Properties[property] = instance[property]
        end
    end

    if instance:IsA("ParticleEmitter") then
        Properties.Acceleration = WorldSpaceAcceleration.GetAuthoredAcceleration(instance)
        Properties.DetailContent = instance.DetailContent -- The inspector doesn't list it
    end

    return Properties
end

local function ReadEditorAttributes(instance : Instance) : {[string] : any}
    local Attributes = {}

    for name, value in instance:GetAttributes() do
        if name:sub(1, #EDITOR_ATTRIBUTE_PREFIX) == EDITOR_ATTRIBUTE_PREFIX then
            Attributes[name] = value
        end
    end

    return Attributes
end

local function ApplyLook(look : Look, target : any)
    -- World space acceleration restores its own saved value, so it is off while the properties change
    if target:IsA("ParticleEmitter") then
        WorldSpaceAcceleration.SetEnabled(target, false)
    end

    for property, value in look.Properties do
        target[property] = value
    end

    for name in ReadEditorAttributes(target) do
        target:SetAttribute(name, nil)
    end

    for name, value in look.Attributes do
        target:SetAttribute(name, value)
    end

    if look.IsWorldSpace then
        WorldSpaceAcceleration.SetEnabled(target, true)
    end
end

function EffectLooks.CanCopy(instance : Instance?) : boolean
    return instance ~= nil and LOOK_CLASSES[instance.ClassName] == true
end

function EffectLooks.Read(instance : Instance) : Look
    return {
        ClassName = instance.ClassName,
        Properties = ReadProperties(instance),
        Attributes = ReadEditorAttributes(instance),
        IsWorldSpace = WorldSpaceAcceleration.IsEnabled(instance),
    }
end

function EffectLooks.Apply(look : Look, targets : {Instance})
    ChangeHistory.Record("Paste All Properties", function()
        for _, target in targets do
            ApplyLook(look, target)
        end
    end)
end

return EffectLooks

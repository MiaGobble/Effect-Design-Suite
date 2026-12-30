local EffectScaling = {}

-- Constants
const TIME_ATTRIBUTES = {"EmitDelay", "EmitDuration"}
const DEFAULT_PART_ANIMATION_DURATION = 1

-- How each property follows playback speed. Rates multiply by it, times divide by it, and acceleration is squared.
const SPEED_EXPONENTS = {
    ParticleEmitter = {
        Acceleration = 2,
        Drag = 1,
        FlipbookFramerate = 1,
        Lifetime = -1,
        Rate = 1,
        RotSpeed = 1,
        Speed = 1,
    },
    Beam = {
        TextureSpeed = 1,
    },
    Trail = {
        Lifetime = -1,
    },
}

-- Imports
local Modules = script.Parent
local ChangeHistory = require(Modules.ChangeHistory)
local EffectOps = require(Modules.EffectOps)
local PartAnimation = require(Modules.PartAnimation)
local WorldSpaceAcceleration = require(Modules.WorldSpaceAcceleration)

local function IsInside(instance : Instance?, roots : {Instance}) : boolean
    for _, root in roots do
        if instance and (instance == root or instance:IsDescendantOf(root)) then
            return true
        end
    end

    return false
end

-- Leaves out services, and instances inside another selected instance, which would be scaled twice
local function GetRoots(instances : {Instance}) : {Instance}
    local Roots = {}

    for _, instance in instances do
        if instance.Parent and instance.Parent ~= game and not IsInside(instance.Parent, instances) then
            table.insert(Roots, instance)
        end
    end

    return Roots
end

local function GetEffectInstances(roots : {Instance}) : {Instance}
    local Instances = {}

    for _, root in roots do
        table.insert(Instances, root)

        for _, descendant in root:GetDescendants() do
            table.insert(Instances, descendant)
        end
    end

    return Instances
end

local function MultiplyAttribute(instance : Instance, name : string, multiplier : number)
    local Value = instance:GetAttribute(name)

    if typeof(Value) == "number" or typeof(Value) == "Vector3" then
        instance:SetAttribute(name, Value * multiplier)
    end
end

-- Keeps the handles of a saved curve, which are lost once the curve doesn't match its property
local function MultiplySavedCurve(instance : Instance, property : string, multiplier : number)
    MultiplyAttribute(instance, `EffectDesignerCurve_{property}_MinRange`, multiplier)
    MultiplyAttribute(instance, `EffectDesignerCurve_{property}_MaxRange`, multiplier)
end

-- Only a Model can be scaled, so anything else is put in one while it scales
local function ScaleRoot(root : any, multiplier : number)
    if root:IsA("Model") then
        root:ScaleTo(root:GetScale() * multiplier)
        return
    end

    local Parent = root.Parent
    local Wrapper = Instance.new("Model")
    Wrapper.Parent = Parent
    root.Parent = Wrapper

    local Success, Error = pcall(Wrapper.ScaleTo, Wrapper, multiplier)

    root.Parent = Parent
    Wrapper:Destroy()

    if not Success then
        error(Error, 0)
    end
end

-- Covers what Model:ScaleTo leaves out
local function ScaleRemaining(instance : any, multiplier : number, roots : {Instance})
    if instance:IsA("ParticleEmitter") then
        MultiplyAttribute(instance, WorldSpaceAcceleration.ATTRIBUTE_VECTOR, multiplier)
        MultiplySavedCurve(instance, "Size", multiplier)
    elseif instance:IsA("Trail") and not IsInside(instance.Attachment0, roots) then
        -- The distance between the attachments sets the width, so it only needs scaling when they didn't move
        instance.WidthScale = EffectOps.ApplyToValue(instance.WidthScale, multiplier, "multiply")
        MultiplySavedCurve(instance, "WidthScale", multiplier)
    elseif instance:IsA("Light") then
        instance.Range *= multiplier
    elseif instance:IsA("BasePart") then
        MultiplyAttribute(instance, PartAnimation.ORIGINAL_SIZE, multiplier)
    end
end

local function ScaleSpeed(instance : any, multiplier : number)
    for property, exponent in SPEED_EXPONENTS[instance.ClassName] or {} do
        local Factor = multiplier ^ exponent
        local Value = instance[property]

        instance[property] = if typeof(Value) == "Vector3" then Value * Factor else EffectOps.ApplyToValue(Value, Factor, "multiply")
    end

    if instance:IsA("ParticleEmitter") then
        MultiplyAttribute(instance, WorldSpaceAcceleration.ATTRIBUTE_VECTOR, multiplier ^ 2)
    elseif instance:IsA("BasePart") and instance:FindFirstChild(PartAnimation.REFERENCE_NAME) and (instance:GetAttribute("EmitDuration") or 0) <= 0 then
        instance:SetAttribute("EmitDuration", DEFAULT_PART_ANIMATION_DURATION)
    elseif instance:IsA("NumberValue") and instance.Parent.Name == "AnimationIndicator" and (instance.Name == "Duration" or instance.Name == "DelayTime") then
        instance.Value /= multiplier
    end

    for _, name in TIME_ATTRIBUTES do
        MultiplyAttribute(instance, name, 1 / multiplier)
    end
end

function EffectScaling.ApplySize(multiplier : number, instances : {Instance})
    if multiplier <= 0 then
        return
    end

    ChangeHistory.Record("Resize Effect", function()
        local Roots = GetRoots(instances)

        for _, root in Roots do
            ScaleRoot(root, multiplier)
        end

        for _, instance in GetEffectInstances(Roots) do
            ScaleRemaining(instance, multiplier, Roots)
        end
    end)
end

function EffectScaling.ApplySpeed(multiplier : number, instances : {Instance})
    if multiplier <= 0 then
        return
    end

    ChangeHistory.Record("Change Effect Speed", function()
        for _, instance in GetEffectInstances(GetRoots(instances)) do
            ScaleSpeed(instance, multiplier)
        end
    end)
end

return EffectScaling

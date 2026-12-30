local SelectionQueries = {}

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local Objects = Bin:FindFirstChild("Objects")
local States = require(Objects:FindFirstChild("States"))
local PropertyMaps = require(script.Parent:FindFirstChild("PropertyMaps"))
local AnimationIndicators = require(script.Parent:FindFirstChild("AnimationIndicators"))

local PARTICLE_CLASSES = {
    ParticleEmitter = true,
}

local TEXTURE_CLASSES = {
    ParticleEmitter = true,
    Beam = true,
    Trail = true,
}

function SelectionQueries.GetInspectedInstance()
    local RawSelection = States.RawSelection:Get()
    if #RawSelection == 0 then
        return nil
    end

    local First = RawSelection[1]
    if PropertyMaps.IsConfigurableInstance(First) then
        return First
    end

    return nil
end

function SelectionQueries.GetPropertyEditTargets()
    local Inspected = SelectionQueries.GetInspectedInstance()
    if not Inspected then
        return {}
    end

    local Targets = {}
    for _, instance in States.RawSelection:Get() do
        if instance.ClassName == Inspected.ClassName or (Inspected:IsA("BasePart") and instance:IsA("BasePart")) then
            table.insert(Targets, instance)
        end
    end

    return Targets
end

function SelectionQueries.HasColorSequence(instance)
    local Success, Value = pcall(function()
        return instance.Color
    end)
    return Success and typeof(Value) == "ColorSequence"
end

function SelectionQueries.CanEditColorSequence(instance)
    return SelectionQueries.HasColorSequence(instance) or instance:IsA("BasePart")
end

function SelectionQueries.IsInside(instance : Instance?, roots : {Instance}) : boolean
    for _, root in roots do
        if instance and (instance == root or instance:IsDescendantOf(root)) then
            return true
        end
    end

    return false
end

-- Leaves out services, and instances inside another selected instance, which would count twice
function SelectionQueries.GetRoots(instances : {Instance}) : {Instance}
    local Roots = {}

    for _, instance in instances do
        if instance.Parent and instance.Parent ~= game and not SelectionQueries.IsInside(instance.Parent, instances) then
            table.insert(Roots, instance)
        end
    end

    return Roots
end

function SelectionQueries.GetInstancesInside(roots : {Instance}) : {Instance}
    local Instances = {}

    for _, root in roots do
        table.insert(Instances, root)

        for _, descendant in root:GetDescendants() do
            table.insert(Instances, descendant)
        end
    end

    return Instances
end

local function FormatCount(count : number, noun : string) : string
    return if count == 1 then `1 {noun}` else `{count} {noun}s`
end

local function CountSelected(scope : any, classes : {[string] : boolean}) : any
    return scope:Computed(function(use)
        local Count = 0

        for _, instance in use(States.CurrentlySelected) do
            if classes[instance.ClassName] then
                Count += 1
            end
        end

        return Count
    end)
end

local function IsPositive(scope : any, count : any) : any
    return scope:Computed(function(use)
        return use(count) > 0
    end)
end

local function GetSummary(rawSelection : {Instance}, emittableCount : number) : string
    local Inspected = rawSelection[1]

    if Inspected == nil then
        return "Select an effect, sound, or part to get started."
    end

    local Title = `{Inspected.ClassName} — {Inspected.Name}`

    if #rawSelection > 1 then
        Title ..= ` (+{#rawSelection - 1})`
    end

    if PropertyMaps.IsConfigurableInstance(Inspected) then
        return Title
    end

    if emittableCount > 0 then
        return `{Title}\nContains {FormatCount(emittableCount, "effect")}. Select one to edit its properties.`
    end

    return `{Title}\nThere are no effects in this selection.`
end

function SelectionQueries.Create(scope)
    local ParticleEmitterCount = CountSelected(scope, PARTICLE_CLASSES)
    local TexturedCount = CountSelected(scope, TEXTURE_CLASSES)

    local RawSelectionCount = scope:Computed(function(use)
        return #use(States.RawSelection)
    end)

    local HasEditableSelection = scope:Computed(function(use)
        return #use(States.CurrentlySelected) > 0
    end)

    local HasConfigurableSelection = scope:Computed(function(use)
        local Inspected = use(States.RawSelection)[1]

        -- The animation panel edits indicators
        return PropertyMaps.IsConfigurableInstance(Inspected) and not AnimationIndicators.IsIndicator(Inspected)
    end)

    local HasEmitAttributeSelection = scope:Computed(function(use)
        for _, instance in use(States.CurrentlySelected) do
            if not AnimationIndicators.IsIndicator(instance) then
                return true
            end
        end

        return false
    end)

    -- Every part counts as selected, but only what is inside of it can be emitted
    local HasEffectSelection = scope:Computed(function(use)
        for _, instance in use(States.CurrentlySelected) do
            if not instance:IsA("BasePart") then
                return true
            end
        end

        return false
    end)

    local HasRawSelection = scope:Computed(function(use)
        return #use(States.RawSelection) > 0
    end)

    local HasColorSequenceSelection = scope:Computed(function(use)
        local RawSelection = use(States.RawSelection)
        return #RawSelection >= 1 and PropertyMaps.IsColorSequenceProperty(RawSelection[1], "Color")
    end)

    local SelectionSummary = scope:Computed(function(use)
        return GetSummary(use(States.RawSelection), #use(States.CurrentlySelected))
    end)

    return {
        HasEditableSelection = HasEditableSelection,
        HasConfigurableSelection = HasConfigurableSelection,
        HasEmitAttributeSelection = HasEmitAttributeSelection,
        HasEffectSelection = HasEffectSelection,
        HasRawSelection = HasRawSelection,
        HasColorSequenceSelection = HasColorSequenceSelection,
        HasParticleEmitterSelection = IsPositive(scope, ParticleEmitterCount),
        HasTexturedSelection = IsPositive(scope, TexturedCount),
        ParticleEmitterCount = ParticleEmitterCount,
        RawSelectionCount = RawSelectionCount,
        SelectionSummary = SelectionSummary,
        FormatCount = FormatCount,
        GetInspectedInstance = SelectionQueries.GetInspectedInstance,
        GetPropertyEditTargets = SelectionQueries.GetPropertyEditTargets,
        HasColorSequence = SelectionQueries.HasColorSequence,
        CanEditColorSequence = SelectionQueries.CanEditColorSequence,
    }
end

return SelectionQueries

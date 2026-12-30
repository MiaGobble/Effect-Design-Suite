local AnimationSelection = {}

-- Types
export type AnimationPath = {
    Indicator : StringValue,
    Points : {any},
    IsEditable : boolean, -- False when the animation is only somewhere inside the selection
}

-- Imports
local Modules = script.Parent
local Bin = Modules.Parent.Parent
local States = require(Bin.Objects.States)
local Seam = require(Bin.Packages.Seam)
local AnimationIndicators = require(Modules.AnimationIndicators)

local function GetPaths(indicators : {StringValue}) : {AnimationPath}
    local Paths = {}
    local Instances = table.clone(indicators) :: {Instance}
    table.move(States.CurrentlySelected:Get(), 1, #States.CurrentlySelected:Get(), #Instances + 1, Instances)

    for _, indicator in AnimationIndicators.FindAll(Instances) do
        table.insert(Paths, {
            Indicator = indicator,
            Points = AnimationIndicators.GetPoints(indicator),
            IsEditable = table.find(indicators, indicator) ~= nil,
        })
    end

    return Paths
end

-- Undo and edits in the Explorer also change animations, so the instances are watched
local function Watch(animations : any, onChanged : () -> ())
    local WatchedHosts = table.clone(animations.Hosts:Get())

    for _, path in animations.Paths:Get() do
        animations.WatchScope:AddObject(path.Indicator.Changed:Connect(onChanged))

        if path.Indicator.Parent and not table.find(WatchedHosts, path.Indicator.Parent) then
            table.insert(WatchedHosts, path.Indicator.Parent)
        end
    end

    for _, host in WatchedHosts do
        animations.WatchScope:AddObject(host.ChildAdded:Connect(onChanged))
        animations.WatchScope:AddObject(host.ChildRemoved:Connect(onChanged))
    end
end

local function Update(animations : any)
    local Selected = States.RawSelection:Get()
    local Indicators = AnimationIndicators.FindAll(Selected)

    if animations.WatchScope then
        animations.WatchScope:Destroy()
    end

    local WatchScope = animations.Scope:InnerScope()
    animations.WatchScope = WatchScope

    -- Listeners of one state read the others, so they all have to change first
    Seam.Batch(function()
        animations.Hosts:Set(AnimationIndicators.GetHosts(Selected))
        animations.Indicators:Set(Indicators)
        animations.Paths:Set(GetPaths(Indicators))
    end)

    -- Creating an animation adds many instances, so they share one update
    Watch(animations, function()
        task.defer(function()
            if animations.WatchScope == WatchScope then
                Update(animations)
            end
        end)
    end)
end

-- Hosts can be animated, Indicators are the animations to edit, and Paths also has the ones inside the selection
function AnimationSelection.Create(scope : any) : any
    local Animations = {
        Scope = scope,
        WatchScope = nil,
        Hosts = scope:Value({}),
        Indicators = scope:Value({}),
        Paths = scope:Value({}),
    }

    scope:OnChanged(States.RawSelection, function()
        Update(Animations)
    end)

    scope:AddObject(function()
        Animations.WatchScope = nil
    end)

    return Animations
end

return AnimationSelection

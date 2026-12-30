local SavedEffects = {}

-- Constants
const INSERT_DISTANCE = 20

-- Services
const SelectionService = game:GetService("Selection")
const SerializationService = game:GetService("SerializationService")

-- Imports
local Modules = script.Parent
local Bin = Modules.Parent.Parent
local States = require(Bin.Objects.States)
local AnimationIndicators = require(Modules.AnimationIndicators)
local ChangeHistory = require(Modules.ChangeHistory)
local PartAnimation = require(Modules.PartAnimation)
local SelectionQueries = require(Modules.SelectionQueries)
local WorldSpaceAcceleration = require(Modules.WorldSpaceAcceleration)

-- Anything outside of the selection isn't saved, which would leave these broken
local function GetSaveProblem(roots : {Instance}) : string?
    if #roots == 0 then
        return "Select an effect to save."
    end

    for _, root in roots do
        if AnimationIndicators.IsIndicator(root) then
            return "Select what the animation is on, so its path is saved too."
        end
    end

    for _, instance in SelectionQueries.GetInstancesInside(roots) do
        if not (instance:IsA("Beam") or instance:IsA("Trail")) then
            continue
        end

        for _, attachment in {instance.Attachment0, instance.Attachment1} do
            if not SelectionQueries.IsInside(attachment, roots) then
                return `{instance.Name} uses attachments outside of the selection. Select those too.`
            end
        end
    end

    return nil
end

local function IsPlacedInWorkspace(root : Instance) : boolean
    return root:IsA("PVInstance") or root:IsA("Folder")
end

local function FindHost(root : Instance, selected : Instance?) : Instance?
    if selected == nil or selected:IsA("BasePart") or (selected:IsA("Attachment") and not root:IsA("Attachment")) then
        return selected
    end

    return FindHost(root, selected.Parent)
end

-- A temporary model moves everything together, including parts inside folders
local function PlaceInView(instances : {Instance})
    local Wrapper = Instance.new("Model")

    for _, instance in instances do
        instance.Parent = Wrapper
    end

    local Position = (workspace.CurrentCamera.CFrame * CFrame.new(0, 0, -INSERT_DISTANCE)).Position
    Wrapper:PivotTo(CFrame.new(Position) * Wrapper:GetPivot().Rotation)

    for _, instance in instances do
        instance.Parent = workspace
    end

    Wrapper:Destroy()
end

-- Some effects need scripts that this place might not have yet
local function AddRequirements(roots : {Instance})
    for _, instance in SelectionQueries.GetInstancesInside(roots) do
        if instance:IsA("BasePart") and instance:FindFirstChild(PartAnimation.REFERENCE_NAME) then
            PartAnimation.Ensure(instance, Bin)
        elseif WorldSpaceAcceleration.IsEnabled(instance) then
            WorldSpaceAcceleration.EnsureScript()
        end
    end
end

-- Returns what to save, or nil and the reason it can't be saved
function SavedEffects.Read() : (buffer?, string?)
    local Roots = SelectionQueries.GetRoots(States.RawSelection:Get())
    local Problem = GetSaveProblem(Roots)

    if Problem then
        return nil, Problem
    end

    local Success, Content = pcall(SerializationService.SerializeInstancesAsync, SerializationService, Roots)

    if not Success then
        return nil, `Could not save this selection. {Content}`
    end

    return Content
end

-- Returns the reason the effect can't be inserted, if there is one
function SavedEffects.Insert(content : buffer) : string?
    local Success, Roots = pcall(SerializationService.DeserializeInstancesAsync, SerializationService, content)

    if not Success then
        return `Could not insert this effect. {Roots}`
    end

    local Selected = States.RawSelection:Get()[1]
    local PlacedRoots = {}
    local Hosts = {}

    for _, root in Roots do
        if IsPlacedInWorkspace(root) then
            table.insert(PlacedRoots, root)
            continue
        end

        Hosts[root] = FindHost(root, Selected)

        if Hosts[root] == nil then
            return `Select a part to put {root.Name} in.`
        end
    end

    ChangeHistory.Record("Insert Saved Effect", function()
        PlaceInView(PlacedRoots)

        for root, host in Hosts do
            root.Parent = host
        end

        AddRequirements(Roots)
        SelectionService:Set(Roots)
    end)

    return nil
end

return SavedEffects

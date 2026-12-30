-- Constants
const ACCEPTABLE_INSTANCE_TYPES = {
    "ParticleEmitter",
    "Beam",
    "Sound",
    "ModuleScript",
    "StringValue",
    "Trail",
}

const TOOLBAR_NAME = "Effect Designer Suite"

const ACTION_ID_PREFIX = "EffectDesignerSuite"

const TOOLBAR_BUTTONS = {
    {
        Name = "Core",
        Image = "rbxassetid://140043496156959",
    },
    {
        Name = "Editing",
        Image = "rbxassetid://90017125667882",
    },
    {
        Name = "Advanced",
        Image = "rbxassetid://136044962311445",
    },
    {
        Name = "Presets",
        Image = "rbxassetid://102514759395148",
    },
}

-- Services
const SelectionService = game:GetService("Selection")
const RunService = game:GetService("RunService")

-- Imports
local Bin = script.Parent
local Packages = Bin.Packages
local Interface = require(Bin.Interface)
local EmitUtils = require(Bin.Interface.EmitUtils)
local StateOutput = require(Bin.StateOutput)
local States = require(Bin.Objects.States)
local Jian = require(Packages.Jian)
local Seam = require(Packages.Seam)

-- Variables
local Scope = Seam.Scope(Seam):InnerScope(Jian)

local ThisToolbar = Scope:Toolbar({
    Name = TOOLBAR_NAME,
})

local function GetValidInstances(selectedInstances : {Instance}) : {Instance}
    local ValidInstances = {}

    for _, selected in selectedInstances do
        if table.find(ACCEPTABLE_INSTANCE_TYPES, selected.ClassName) then
            table.insert(ValidInstances, selected)
            continue
        end

        if selected:IsA("BasePart") then
            table.insert(ValidInstances, selected)
        end

        for _, descendant in selected:GetDescendants() do
            if table.find(ACCEPTABLE_INSTANCE_TYPES, descendant.ClassName) then
                table.insert(ValidInstances, descendant)
            end
        end
    end

    return ValidInstances
end

local function UpdateSelection()
    task.wait()

    if States.IsPickingInstance:Get() then
        return
    end

    local SelectedInstances = SelectionService:Get()
    local ValidInstances = GetValidInstances(SelectedInstances)
    local PrimaryInstance = if #ValidInstances == 1 then ValidInstances[1] else nil

    -- Listeners of one state read the others, so they all have to change first
    Seam.Batch(function()
        States.IsEmittable:Set(#ValidInstances >= 1)
        States.IsEditable:Set(#ValidInstances == 1)
        States.CurrentlySelected:Set(ValidInstances)
        States.PrimarySelected:Set(PrimaryInstance)
        States.RawSelection:Set(SelectedInstances)
        States.IsEffectModule:Set(PrimaryInstance ~= nil and PrimaryInstance:IsA("ModuleScript"))
    end)
end

local function CreateToolbarButton(config : {[string] : string}, widget : DockWidgetPluginGui)
    local IsOpen = Scope:Value(widget.Enabled)

    Seam.New(widget, {
        [Seam.FollowProperty "Enabled"] = IsOpen,
    })

    Scope:ToolbarButton({
        Toolbar = ThisToolbar,
        Name = config.Name,
        ToolTip = `{TOOLBAR_NAME} — {config.Name}`,
        Image = config.Image,
        Active = IsOpen,
        ClickableWhenViewportHidden = true,

        [Seam.OnEvent "Click"] = function()
            widget.Enabled = not widget.Enabled
        end,
    })
end

local function ToggleRepeatEmit()
    States.RepeatEmit:Set(not States.RepeatEmit:Get())
end

-- Studio lists actions under File > Advanced > Customize Shortcuts, where a key can be set for them
local function CreateAction(name : string, statusTip : string, callback : () -> ())
    local Action = Scope:AddObject(plugin:CreatePluginAction(`{ACTION_ID_PREFIX}{name:gsub(" ", "")}`, `{TOOLBAR_NAME}: {name}`, statusTip, "", true))
    Scope:AddObject(Action.Triggered:Connect(callback))
end

local function Init()
    if RunService:IsRunning() or RunService:IsRunMode() then -- Don't init if running in studio
        return
    end

    StateOutput:Init()

    local Widgets = Interface:Init(Scope)

    for _, config in TOOLBAR_BUTTONS do
        CreateToolbarButton(config, Widgets[config.Name])
    end

    CreateAction("Emit", "Emits the selected effects", function()
        EmitUtils:EmitCurrent()
    end)

    CreateAction("Toggle Repeat Emit", "Starts or stops emitting the selected effects repeatedly", ToggleRepeatEmit)

    Scope:AddObject(SelectionService.SelectionChanged:Connect(UpdateSelection))
    UpdateSelection()
end

plugin.Unloading:Once(function()
    Scope:Destroy()
end)

Init()

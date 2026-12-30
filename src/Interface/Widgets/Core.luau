local Core = {}

-- Constants
const WARNING_COLOR = Color3.fromRGB(255, 196, 72)
const DRAG_HANDLE = "↔"
const TOOL_NAMES = {"Timeline", "Editing", "Advanced", "Presets"}

-- Defaults are what PlayEffect uses while an attribute isn't set
const EMIT_ATTRIBUTES = {
    {
        Name = "EmitCount",
        Title = "Count",
        Default = 1,
        Step = 1,
    },
    {
        Name = "EmitDelay",
        Title = "Delay",
        Default = 0,
    },
    {
        Name = "EmitDuration",
        Title = "Duration",
        Default = 0,
    },
}

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local Modules = Interface.Modules
local States = require(Bin.Objects.States)
local Seam = require(Bin.Packages.Seam)
local EmitUtils = require(Interface.EmitUtils)
local AnimationPanel = require(Modules.AnimationPanel)
local PerformancePanel = require(Modules.PerformancePanel)
local VersionCheck = require(Modules.VersionCheck)
local PropertyInspector = require(Modules.PropertyInspector)
local ChangeHistory = require(Modules.ChangeHistory)

local function ReadEmitAttribute(config : {[string] : any}) : number
    local Instance = States.CurrentlySelected:Get()[1]

    return if Instance then tonumber(Instance:GetAttribute(config.Name)) or config.Default else config.Default
end

local function BindEmitAttribute(scope : any, config : {[string] : any}) : any
    local Value = scope:Value(ReadEmitAttribute(config))
    local SelectionScope = nil

    scope:OnChanged(States.CurrentlySelected, function()
        local Instance = States.CurrentlySelected:Get()[1]

        if SelectionScope then
            SelectionScope:Destroy()
        end

        SelectionScope = scope:InnerScope()
        Value:Set(ReadEmitAttribute(config))

        if Instance then
            SelectionScope:AddObject(Instance:GetAttributeChangedSignal(config.Name):Connect(function()
                Value:Set(ReadEmitAttribute(config))
            end))
        end
    end)

    scope:OnChanged(Value, function()
        local NewValue = Value:Get()

        if NewValue == ReadEmitAttribute(config) then
            return
        end

        ChangeHistory.RecordEdit(`Set {config.Name}`, function()
            for _, instance in States.CurrentlySelected:Get() do
                instance:SetAttribute(config.Name, NewValue)
            end
        end)
    end)

    return Value
end

local function CreateNumberRow(scope : any, layoutOrder : number, title : string, active : any, properties : {[string] : any}) : Frame
    properties.Title = DRAG_HANDLE
    properties.Min = properties.Min or 0
    properties.Active = active

    return scope:PropertyRow({
        LayoutOrder = layoutOrder,
        Title = title,
        Active = active,

        [Seam.Children] = {
            scope:NumberInput(properties),
        },
    })
end

local function CreateEmitSection(scope : any, selection : any) : Frame
    local AttributeRows = {}

    for index, config in EMIT_ATTRIBUTES do
        table.insert(AttributeRows, CreateNumberRow(scope, index, config.Title, selection.HasEmitAttributeSelection, {
            Value = BindEmitAttribute(scope, config),
            Step = config.Step,
        }))
    end

    return scope:ListSection({
        LayoutOrder = 4,
        Text = "Emit",
        DefaultOpen = true,
        Visible = selection.HasEditableSelection,

        [Seam.Children] = {
            AttributeRows,

            scope:Checkbox({
                LayoutOrder = 4,
                Size = UDim2.new(1, 0, 0, 20),
                Title = "Repeat Emit",
                Value = States.RepeatEmit,
            }),

            CreateNumberRow(scope, 5, "Repeat Delay", States.RepeatEmit, {
                Value = States.RepeatEmitDelay,
                Min = EmitUtils.MIN_REPEAT_DELAY,
            }),

            scope:TextButton({
                LayoutOrder = 6,
                Size = UDim2.new(1, 0, 0, 35),
                Text = "Emit",
                Active = States.IsEmittable,

                [Seam.OnEvent "Activated"] = function()
                    EmitUtils:EmitCurrent()
                end,
            }),
        },
    })
end

local function CreateToolButtons(scope : any, tools : {[string] : DockWidgetPluginGui}) : Frame
    local Buttons = {}

    for index, name in TOOL_NAMES do
        table.insert(Buttons, scope:TextButton({
            LayoutOrder = index,
            Size = UDim2.new(1 / #TOOL_NAMES, -6, 1, 0),
            Text = name,

            [Seam.OnEvent "Activated"] = function()
                tools[name].Enabled = not tools[name].Enabled
            end,
        }))
    end

    return scope:Row({
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 28),
        [Seam.Children] = Buttons,
    })
end

function Core.Create(scope : any, session : any, selection : any, tools : {[string] : DockWidgetPluginGui}) : DockWidgetPluginGui
    local UpdateWarning = scope:Value("")

    local Widget = scope:ListWidget({
        WidgetId = "EffectDesignerSuite",
        Title = "Effect Designer Suite — Core",
        InitialDockState = Enum.InitialDockState.Left,
        InitialEnabled = true,
        DefaultWidth = 380,
        DefaultHeight = 480,
        MinimumWidth = 360,
        MinimumHeight = 320,

        [Seam.Children] = {
            scope:Card({
                LayoutOrder = 1,

                Visible = scope:Computed(function(use)
                    return use(UpdateWarning) ~= ""
                end),

                [Seam.Children] = {
                    scope:Text({
                        Text = UpdateWarning,
                        TextColor3 = WARNING_COLOR,
                        TextWrapped = true,
                        TextXAlignment = Enum.TextXAlignment.Left,
                    }),
                },
            }),

            scope:Text({
                LayoutOrder = 2,
                Text = selection.SelectionSummary,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
            }),

            CreateToolButtons(scope, tools),
            CreateEmitSection(scope, selection),
            PerformancePanel.Create(scope, 5, selection, WARNING_COLOR),
            AnimationPanel.Create(scope, 6),

            PropertyInspector.Create(scope, {
                LayoutOrder = 7,
                Session = session,
                Visible = selection.HasConfigurableSelection,
            }),
        },
    })

    scope:OnChanged(States.RepeatEmit, function()
        if States.RepeatEmit:Get() then
            EmitUtils:EnableRepeatEmit()
        else
            EmitUtils:DisableRepeatEmit()
        end
    end)

    scope:AddObject(function()
        EmitUtils:DisableRepeatEmit()
    end)

    EmitUtils:SetWidget(Widget)
    VersionCheck.Start(UpdateWarning)

    return Widget
end

return Core

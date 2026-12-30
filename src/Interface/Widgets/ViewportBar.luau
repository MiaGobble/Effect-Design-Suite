local ViewportBar = {}

-- Constants
const BAR_WIDTH = 510
const VIEWPORT_MARGIN = 16
const FIELD_HEIGHT = 26
const BUTTON_HEIGHT = 30
const PERFORMANCE_BUTTON_WIDTH = 180

-- Defaults are what PlayEffect uses while an attribute isn't set
const EMIT_ATTRIBUTES = {
    {
        Name = "EmitCount",
        Title = "Count",
        Width = 85,
        Default = 1,
        Step = 1,
    },
    {
        Name = "EmitDelay",
        Title = "Delay",
        Width = 85,
        Default = 0,
    },
    {
        Name = "EmitDuration",
        Title = "Duration",
        Width = 110,
        Default = 0,
    },
}

-- Services
const CoreGui = game:GetService("CoreGui")

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local Modules = Interface.Modules
local States = require(Bin.Objects.States)
local Jian = require(Bin.Packages.Jian)
local Seam = require(Bin.Packages.Seam)
local EmitUtils = require(Interface.EmitUtils)
local ChangeHistory = require(Modules.ChangeHistory)
local PerformancePanel = require(Modules.PerformancePanel)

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

local function CreateSettings(scope : any, selection : any) : Frame
    local Fields = {}

    for index, config in EMIT_ATTRIBUTES do
        table.insert(Fields, scope:NumberInput({
            LayoutOrder = index,
            Size = UDim2.fromOffset(config.Width, FIELD_HEIGHT),
            Title = config.Title,
            Value = BindEmitAttribute(scope, config),
            Min = 0,
            Step = config.Step,
            Active = selection.HasEmitAttributeSelection,
        }))
    end

    return scope:Row({
        LayoutOrder = 1,
        Size = UDim2.new(1, 0, 0, FIELD_HEIGHT),
        Padding = UDim.new(0, 10),

        [Seam.Children] = {
            Fields,

            scope:Checkbox({
                LayoutOrder = 4,
                Size = UDim2.fromOffset(80, 16),
                Title = "Repeat",
                Value = States.RepeatEmit,
            }),

            scope:NumberInput({
                LayoutOrder = 5,
                Size = UDim2.fromOffset(90, FIELD_HEIGHT),
                Title = "Every",
                Value = States.RepeatEmitDelay,
                Min = EmitUtils.MIN_REPEAT_DELAY,
                Active = States.RepeatEmit,
            }),
        },
    })
end

local function CreatePerformanceButton(scope : any, report : any, selection : any, isOpen : any) : TextButton
    return scope:TextButton({
        LayoutOrder = 2,
        Size = UDim2.fromOffset(PERFORMANCE_BUTTON_WIDTH, BUTTON_HEIGHT),

        Active = scope:Computed(function(use)
            return #use(report).Estimates > 0
        end),

        Text = scope:Computed(function(use)
            local Report = use(report)

            if #Report.Estimates == 0 then
                return "No particles"
            end

            return `~{selection.FormatCount(Report.Total, "particle")}{if Report.IsHeavy then " (heavy)" else ""}  {if use(isOpen) then "▼" else "▲"}`
        end),

        TextColor3 = scope:Computed(function(use)
            local Report = use(report)

            if #Report.Estimates == 0 then
                return Jian.Styles.TextColorInactive
            end

            return if Report.IsHeavy then PerformancePanel.WARNING_COLOR else Jian.Styles.TextColor
        end),

        [Seam.OnEvent "Activated"] = function()
            isOpen:Set(not isOpen:Get())
        end,
    })
end

local function CreateButtons(scope : any, performanceButton : TextButton) : Frame
    return scope:Row({
        LayoutOrder = 2,
        Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT),

        [Seam.Children] = {
            scope:TextButton({
                LayoutOrder = 1,
                Size = UDim2.new(1, -PERFORMANCE_BUTTON_WIDTH - 8, 1, 0),
                Text = "Emit",

                [Seam.OnEvent "Activated"] = function()
                    EmitUtils:EmitCurrent()
                end,
            }),

            performanceButton,
        },
    })
end

local function BindRepeatEmit(scope : any)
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
end

-- Closing the Core window hides the bar, so it stays out of the way of other work
function ViewportBar.Create(scope : any, selection : any, coreWidget : DockWidgetPluginGui) : ScreenGui
    local IsCoreOpen = scope:Value(coreWidget.Enabled)
    local IsPerformanceOpen = scope:Value(false)
    local Report = PerformancePanel.BindReport(scope)

    Seam.New(coreWidget, {
        [Seam.FollowProperty "Enabled"] = IsCoreOpen,
    })

    BindRepeatEmit(scope)

    return scope:New("ScreenGui", {
        Name = "EffectDesignerSuiteViewportBar",
        Archivable = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        Parent = CoreGui,

        Enabled = scope:Computed(function(use)
            return use(IsCoreOpen) and use(selection.HasEffectSelection)
        end),

        [Seam.Children] = {
            scope:New("Frame", {
                AnchorPoint = Vector2.new(0.5, 1),
                Position = UDim2.new(0.5, 0, 1, -VIEWPORT_MARGIN),
                Size = UDim2.fromOffset(BAR_WIDTH, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,

                [Seam.Children] = {
                    scope:ListLayout({
                        Padding = UDim.new(0, 8),
                    }),

                    PerformancePanel.Create(scope, Report, selection, {
                        LayoutOrder = 1,
                        Active = true,

                        Visible = scope:Computed(function(use)
                            return use(IsPerformanceOpen) and #use(Report).Estimates > 0
                        end),
                    }),

                    scope:Card({
                        LayoutOrder = 2,
                        Active = true,

                        [Seam.Children] = {
                            CreateSettings(scope, selection),
                            CreateButtons(scope, CreatePerformanceButton(scope, Report, selection, IsPerformanceOpen)),
                        },
                    }),
                },
            }),
        },
    })
end

return ViewportBar

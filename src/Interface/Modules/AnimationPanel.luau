local AnimationPanel = {}

-- Constants
const DRAG_HANDLE = "↔"
const ANIMATION_TYPES = {"Tween", "Bezier"}
const EASING_DIRECTIONS = {"In", "Out", "InOut"}

-- Services
const SelectionService = game:GetService("Selection")

-- Imports
local Modules = script.Parent
local Bin = Modules.Parent.Parent
local States = require(Bin.Objects.States)
local Seam = require(Bin.Packages.Seam)
local AnimationIndicators = require(Modules.AnimationIndicators)
local ChangeHistory = require(Modules.ChangeHistory)
local EffectTiming = require(Modules.EffectTiming)

-- TweenInfo errors for some styles, such as Spring
local function GetEasingStyles() : {string}
    local Styles = {}

    for _, style in Enum.EasingStyle:GetEnumItems() do
        if pcall(TweenInfo.new, 1, style) then
            table.insert(Styles, style.Name)
        end
    end

    return Styles
end

-- Text that isn't one of the options reads as empty, so the dropdown asks for a new choice
local function ReadSetting(indicators : any, name : string, options : {string}?) : any
    local Indicator = indicators:Get()[1]
    local Value = if Indicator then AnimationIndicators.Read(Indicator, name) else AnimationIndicators.DEFAULTS[name]

    return if options and not table.find(options, Value) then "" else Value
end

local function BindSetting(scope : any, indicators : any, name : string, options : {string}?) : any
    local Value = scope:Value(ReadSetting(indicators, name, options))
    local IndicatorScope = nil

    scope:OnChanged(indicators, function()
        local Indicator = indicators:Get()[1]
        local Object = Indicator and AnimationIndicators.GetSettingObject(Indicator, name)

        if IndicatorScope then
            IndicatorScope:Destroy()
        end

        IndicatorScope = scope:InnerScope()
        Value:Set(ReadSetting(indicators, name, options))

        if Object then
            IndicatorScope:AddObject(Object.Changed:Connect(function()
                Value:Set(ReadSetting(indicators, name, options))
            end))
        end
    end)

    scope:OnChanged(Value, function()
        local NewValue = Value:Get()

        if NewValue == ReadSetting(indicators, name, options) then
            return
        end

        ChangeHistory.RecordEdit(`Set Animation {name}`, function()
            for _, indicator in indicators:Get() do
                AnimationIndicators.Write(indicator, name, NewValue)
            end
        end)
    end)

    return Value
end

local function CreateDropdownRow(scope : any, layoutOrder : number, title : string, value : any, options : {string}) : Frame
    return scope:PropertyRow({
        LayoutOrder = layoutOrder,
        Title = title,

        [Seam.Children] = {
            scope:Dropdown({
                Size = UDim2.fromScale(1, 1),
                Options = options,
                Value = value,
                PlaceholderText = "Not valid, pick one",
            }),
        },
    })
end

local function CreateNumberRow(scope : any, layoutOrder : number, title : string, properties : {[string] : any}) : Frame
    properties.Title = DRAG_HANDLE

    return scope:PropertyRow({
        LayoutOrder = layoutOrder,
        Title = title,

        [Seam.Children] = {
            scope:NumberInput(properties),
        },
    })
end

local function AddMidpoints(indicators : {StringValue})
    ChangeHistory.Record("Add Midpoint", function()
        local Midpoints = {}

        for _, indicator in indicators do
            if indicator.Value == "Bezier" then
                table.insert(Midpoints, AnimationIndicators.AddMidpoint(indicator))
            end
        end

        SelectionService:Set(Midpoints)
    end)
end

function AnimationPanel.Create(scope : any, layoutOrder : number) : Frame
    local EasingStyles = GetEasingStyles()

    local Indicators = scope:Computed(function(use)
        return AnimationIndicators.FindAll(use(States.RawSelection))
    end)

    local Type = BindSetting(scope, Indicators, "Type", ANIMATION_TYPES)

    return scope:ListSection({
        LayoutOrder = layoutOrder,
        Text = "Animation",
        DefaultOpen = true,

        Visible = scope:Computed(function(use)
            return #use(Indicators) > 0
        end),

        [Seam.Children] = {
            CreateDropdownRow(scope, 1, "Type", Type, ANIMATION_TYPES),
            CreateDropdownRow(scope, 2, "Easing", BindSetting(scope, Indicators, "TweenStyle", EasingStyles), EasingStyles),
            CreateDropdownRow(scope, 3, "Direction", BindSetting(scope, Indicators, "TweenDirection", EASING_DIRECTIONS), EASING_DIRECTIONS),

            CreateNumberRow(scope, 4, "Delay", {
                Value = BindSetting(scope, Indicators, "DelayTime"),
                Min = 0,
            }),

            CreateNumberRow(scope, 5, "Duration", {
                Value = BindSetting(scope, Indicators, "Duration"),
                Min = EffectTiming.MINIMUM_ANIMATION_DURATION,
            }),

            CreateNumberRow(scope, 6, "Repeats", {
                Value = BindSetting(scope, Indicators, "RepeatCount"),
                Min = 0,
                Step = 1,
            }),

            scope:Checkbox({
                LayoutOrder = 7,
                Size = UDim2.new(1, 0, 0, 20),
                Title = "Reverses",
                Value = BindSetting(scope, Indicators, "Reverses"),
            }),

            scope:Checkbox({
                LayoutOrder = 8,
                Size = UDim2.new(1, 0, 0, 20),
                Title = "Preview Path",
                Value = States.IsPreviewingPaths,
            }),

            scope:TextButton({
                LayoutOrder = 9,
                Size = UDim2.new(1, 0, 0, 35),
                Text = "Add Midpoint",

                Active = scope:Computed(function(use)
                    return use(Type) == "Bezier"
                end),

                [Seam.OnEvent "Activated"] = function()
                    AddMidpoints(Indicators:Get())
                end,
            }),
        },
    })
end

return AnimationPanel

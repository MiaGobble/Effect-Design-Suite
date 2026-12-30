local AnimationPanel = {}

-- Constants
const DRAG_HANDLE = "↔"
const GROUP_GAP = 6
const SELECT_WIDTH = 80
const REMOVE_WIDTH = 28

const SHAPES = {
    {
        Kind = "Tween",
        Title = "Straight (Tween)",
        Description = "Moves in a straight line from Start to End.",
    },
    {
        Kind = "Bezier",
        Title = "Curved (Bezier)",
        Description = "Moves in a curve from Start to End. Each midpoint bends the curve toward it.",
    },
}

const EASING_DIRECTIONS = {"In", "Out", "InOut"}

-- Services
const SelectionService = game:GetService("Selection")

-- Imports
local Modules = script.Parent
local Interface = Modules.Parent
local Bin = Interface.Parent
local States = require(Bin.Objects.States)
local Jian = require(Bin.Packages.Jian)
local Seam = require(Bin.Packages.Seam)
local EmitUtils = require(Interface.EmitUtils)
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

-- The end point is selected afterwards, because moving it is the next step
local function ApplyShape(hosts : {Instance}, kind : string)
    ChangeHistory.Record(`Set {kind} Animation`, function()
        local EndPoints = {}

        for _, host in hosts do
            local Points = AnimationIndicators.GetPoints(AnimationIndicators.Apply(host, kind))
            table.insert(EndPoints, Points[#Points].Object)
        end

        SelectionService:Set(EndPoints)
    end)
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

local function RemoveMidpoint(midpoint : Instance)
    ChangeHistory.Record("Remove Midpoint", function()
        local Host = midpoint.Parent
        local IsSelected = table.find(SelectionService:Get(), midpoint) ~= nil

        AnimationIndicators.RemoveMidpoint(midpoint)

        if IsSelected then
            SelectionService:Set({Host})
        end
    end)
end

local function GetDescription(hosts : {Instance}, indicators : {StringValue}, points : {any}, kind : string) : string
    local IsAttachment = hosts[1] ~= nil and hosts[1]:IsA("Attachment")

    if #indicators == 0 then
        return `Move this {if IsAttachment then "attachment" else "part"} along a path. Pick a shape to start.`
    end

    for _, shape in SHAPES do
        if shape.Kind ~= kind then
            continue
        end

        if #points == 0 then
            return "The Start or End point is missing. Click the shape again to add it back."
        end

        return `{shape.Description} Select a point, then move it in the viewport.{if IsAttachment then " Effects inside the Mover attachment move with it." else ""}`
    end

    return "This animation has no valid shape. Pick one."
end

local function CreateShapeButton(scope : any, layoutOrder : number, shape : {[string] : string}, hosts : any, isCurrent : any) : TextButton
    return scope:TextButton({
        LayoutOrder = layoutOrder,
        Size = UDim2.new(1 / #SHAPES, -4, 1, 0),
        Text = shape.Title,

        [Seam.OnEvent "Activated"] = function()
            ApplyShape(hosts:Get(), shape.Kind)
        end,

        [Seam.Children] = {
            scope:New("Frame", {
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.new(1, 0, 0, 2),
                BackgroundColor3 = Jian.Styles.AccentColor,
                BorderSizePixel = 0,
                Visible = isCurrent,
            }),
        },
    })
end

local function CreatePointRow(scope : any, index : number, point : AnimationIndicators.Point) : Frame
    local IsSelected = scope:Computed(function(use)
        return table.find(use(States.RawSelection), point.Object) ~= nil
    end)

    return scope:New("Frame", {
        LayoutOrder = index,
        Size = UDim2.new(1, 0, 0, 26),
        BackgroundTransparency = 1,

        [Seam.Children] = {
            scope:Text({
                Size = UDim2.new(1, -SELECT_WIDTH - REMOVE_WIDTH - GROUP_GAP * 2, 1, 0),
                AutomaticSize = Enum.AutomaticSize.None,
                Text = `{index}.  {point.Title}`,
                TextXAlignment = Enum.TextXAlignment.Left,
            }),

            scope:TextButton({
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -REMOVE_WIDTH - GROUP_GAP, 0, 0),
                Size = UDim2.new(0, SELECT_WIDTH, 1, 0),

                Text = scope:Computed(function(use)
                    return if use(IsSelected) then "Selected" else "Select"
                end),

                Active = scope:Computed(function(use)
                    return not use(IsSelected)
                end),

                [Seam.OnEvent "Activated"] = function()
                    SelectionService:Set({point.Object})
                end,
            }),

            scope:TextButton({
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.fromScale(1, 0),
                Size = UDim2.new(0, REMOVE_WIDTH, 1, 0),
                Text = "×",
                Visible = point.IsMidpoint,

                [Seam.OnEvent "Activated"] = function()
                    RemoveMidpoint(point.Object)
                end,
            }),
        },
    })
end

local function CreateGroup(scope : any, layoutOrder : number, title : string, isVisible : any, children : {any}) : Frame
    return scope:New("Frame", {
        LayoutOrder = layoutOrder,
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Visible = isVisible,

        [Seam.Children] = {
            scope:ListLayout({
                Padding = UDim.new(0, GROUP_GAP),
            }),

            scope:Text({
                LayoutOrder = 0,
                Text = title,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,
            }),

            children,
        },
    })
end

function AnimationPanel.Create(scope : any, layoutOrder : number, animations : any) : Frame
    local EasingStyles = GetEasingStyles()
    local Hosts = animations.Hosts
    local Indicators = animations.Indicators
    local Kind = BindSetting(scope, Indicators, "Type")
    local ShapeButtons = {}

    local HasAnimation = scope:Computed(function(use)
        return #use(Indicators) > 0
    end)

    -- Paths start with the animations that can be edited
    local Points = scope:Computed(function(use)
        return if use(HasAnimation) and use(animations.Paths)[1] then use(animations.Paths)[1].Points else {}
    end)

    local HasPoints = scope:Computed(function(use)
        return #use(Points) > 0
    end)

    for index, shape in SHAPES do
        table.insert(ShapeButtons, CreateShapeButton(scope, index, shape, Hosts, scope:Computed(function(use)
            return use(HasAnimation) and use(Kind) == shape.Kind
        end)))
    end

    return scope:ListSection({
        LayoutOrder = layoutOrder,
        Text = "Animation",
        DefaultOpen = true,

        Visible = scope:Computed(function(use)
            return #use(Hosts) > 0
        end),

        [Seam.Children] = {
            scope:Row({
                LayoutOrder = 1,
                [Seam.Children] = ShapeButtons,
            }),

            scope:Text({
                LayoutOrder = 2,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,

                Text = scope:Computed(function(use)
                    return GetDescription(use(Hosts), use(Indicators), use(Points), use(Kind))
                end),
            }),

            CreateGroup(scope, 3, "Path", HasPoints, {
                scope:ForPairs(Points, function(_, index : number, point : AnimationIndicators.Point, pointScope : any)
                    return CreatePointRow(pointScope, index, point)
                end, AnimationIndicators.ArePointsEqual),

                scope:TextButton({
                    LayoutOrder = 1000,
                    Size = UDim2.new(1, 0, 0, 28),
                    Text = "+ Add Midpoint",

                    Visible = scope:Computed(function(use)
                        return use(Kind) == "Bezier"
                    end),

                    [Seam.OnEvent "Activated"] = function()
                        AddMidpoints(Indicators:Get())
                    end,
                }),

                scope:Checkbox({
                    LayoutOrder = 1001,
                    Size = UDim2.new(1, 0, 0, 20),
                    Title = "Show path in the viewport",
                    Value = States.IsShowingAnimationPath,
                }),
            }),

            CreateGroup(scope, 4, "Timing", HasAnimation, {
                CreateNumberRow(scope, 1, "Duration", {
                    Value = BindSetting(scope, Indicators, "Duration"),
                    Min = EffectTiming.MINIMUM_ANIMATION_DURATION,
                }),

                CreateNumberRow(scope, 2, "Delay", {
                    Value = BindSetting(scope, Indicators, "DelayTime"),
                    Min = 0,
                }),

                CreateNumberRow(scope, 3, "Repeats", {
                    Value = BindSetting(scope, Indicators, "RepeatCount"),
                    Min = 0,
                    Step = 1,
                }),

                CreateDropdownRow(scope, 4, "Easing", BindSetting(scope, Indicators, "TweenStyle", EasingStyles), EasingStyles),
                CreateDropdownRow(scope, 5, "Direction", BindSetting(scope, Indicators, "TweenDirection", EASING_DIRECTIONS), EASING_DIRECTIONS),

                scope:Checkbox({
                    LayoutOrder = 6,
                    Size = UDim2.new(1, 0, 0, 20),
                    Title = "Go back to Start afterwards",
                    Value = BindSetting(scope, Indicators, "Reverses"),
                }),
            }),

            scope:TextButton({
                LayoutOrder = 5,
                Size = UDim2.new(1, 0, 0, 35),
                Text = "Play",
                Visible = HasPoints,

                [Seam.OnEvent "Activated"] = function()
                    EmitUtils:EmitCurrent(Indicators:Get())
                end,
            }),
        },
    })
end

return AnimationPanel

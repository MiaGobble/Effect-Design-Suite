local Timeline = {}

-- Types
type Row = {
    Instance : Instance,
    Track : Frame,
    Delay : any,
    Duration : any,
    Tail : any,
}

-- Constants
const PADDING = 12
const HEADER_HEIGHT = 30
const RULER_HEIGHT = 20
const ROWS_TOP = HEADER_HEIGHT + RULER_HEIGHT + 12
const ROW_HEIGHT = 36
const BAR_HEIGHT = 18
const LABEL_WIDTH = 170
const SCROLL_BAR_SPACE = 10
const MARKER_WIDTH = 8
const MAX_ROWS = 100
const MAX_TICKS = 8
const SNAP = 0.05
const MINIMUM_SPAN = 1
const SPAN_HEADROOM = 1.25 -- Leaves room to drag a bar later
const TICK_STEPS = {0.1, 0.25, 0.5, 1, 2, 5, 10, 30, 60}

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local Modules = Interface.Modules
local States = require(Bin.Objects.States)
local Jian = require(Bin.Packages.Jian)
local Seam = require(Bin.Packages.Seam)
local EmitUtils = require(Interface.EmitUtils)
local ChangeHistory = require(Modules.ChangeHistory)
local EffectTiming = require(Modules.EffectTiming)
local SelectionQueries = require(Modules.SelectionQueries)

local function Snap(time : number) : number
    return tonumber(("%.2f"):format(math.round(time / SNAP) * SNAP)) :: number
end

local function FormatTime(time : number) : string
    return ("%.4g"):format(time) .. "s"
end

local function GetTickStep(span : number) : number
    for _, step in TICK_STEPS do
        if span / step <= MAX_TICKS then
            return step
        end
    end

    return math.ceil(span / MAX_TICKS / 60) * 60
end

-- The scale holds still during a drag, so the bar stays under the mouse
local function UpdateSpan(timeline : any)
    if timeline.IsDragging then
        return
    end

    local LastTime = 0

    for _, row in timeline.Rows do
        LastTime = math.max(LastTime, row.Delay:Get() + row.Duration:Get() + row.Tail:Get())
    end

    local Span = math.max(LastTime * SPAN_HEADROOM, MINIMUM_SPAN)
    local Step = GetTickStep(Span)

    timeline.Span:Set(math.ceil(Span / Step) * Step)
end

local function StopDragging(timeline : any)
    timeline.IsDragging = false
    ChangeHistory.IsEditHeld = false
    ChangeHistory.FinishEdit()
    UpdateSpan(timeline)
end

local function BindDrag(scope : any, timeline : any, row : Row, button : TextButton, name : string)
    local Value = (row :: any)[name]
    local OtherValue = if name == "Delay" then row.Duration else row.Delay
    local GrabX = 0
    local GrabValue = 0

    local ThisDrag = Jian.Drag.new(scope, row.Track, function(localPosition : Vector2)
        -- A click without a drag shouldn't snap the time
        if localPosition.X == GrabX and Value:Get() == GrabValue then
            return
        end

        local Span = timeline.Span:Get()
        local Offset = (localPosition.X - GrabX) / math.max(row.Track.AbsoluteSize.X, 1) * Span
        local Minimum = if name == "Duration" then EffectTiming.GetMinimumDuration(row.Instance) else 0
        local Maximum = math.max(Span - OtherValue:Get(), Minimum)
        local NewValue = math.clamp(Snap(GrabValue + Offset), Minimum, Maximum)

        if NewValue ~= Value:Get() then
            ChangeHistory.RecordEdit(`Set {name}`, function()
                EffectTiming.Write(row.Instance, name, NewValue)
            end)
        end
    end, function()
        StopDragging(timeline)
    end)

    Seam.New(button, {
        [Seam.OnEvent "InputBegan"] = function(input : InputObject)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                GrabX = Jian.Drag.GetLocalMousePosition(row.Track).X
                GrabValue = Value:Get()
                timeline.IsDragging = true
                ChangeHistory.IsEditHeld = true
                ThisDrag:Start(input)
            end
        end,
    })
end

local function CreateBarButton(scope : any, color : Color3, properties : {[any] : any}) : TextButton
    local IsHovered = scope:Value(false)

    local Button = scope:New("TextButton", {
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,

        BackgroundColor3 = scope:Match(IsHovered, {
            [true] = color:Lerp(Jian.Styles.TextColor, 0.25),
            [false] = color,
        }),

        [Seam.OnEvent "MouseEnter"] = function()
            IsHovered:Set(true)
        end,

        [Seam.OnEvent "MouseLeave"] = function()
            IsHovered:Set(false)
        end,
    })

    return Seam.New(Button, properties)
end

local function CreateBar(scope : any, timeline : any, row : Row)
    local Span = timeline.Span

    scope:New("Frame", {
        Parent = row.Track,
        AnchorPoint = Vector2.new(0, 0.5),
        BackgroundColor3 = Jian.Styles.AccentColorInactive,
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,

        Position = scope:Computed(function(use)
            return UDim2.fromScale((use(row.Delay) + use(row.Duration)) / use(Span), 0.5)
        end),

        Size = scope:Computed(function(use)
            return UDim2.new(use(row.Tail) / use(Span), 0, 0, BAR_HEIGHT / 2)
        end),
    })

    local Bar = CreateBarButton(scope, Jian.Styles.AccentColor, {
        Parent = row.Track,
        AnchorPoint = Vector2.new(0, 0.5),
        ZIndex = 2,

        Position = scope:Computed(function(use)
            return UDim2.fromScale(use(row.Delay) / use(Span), 0.5)
        end),

        Size = scope:Computed(function(use)
            return UDim2.new(use(row.Duration) / use(Span), 0, 0, BAR_HEIGHT)
        end),

        [Seam.Children] = {
            scope:New("UISizeConstraint", {
                MinSize = Vector2.new(MARKER_WIDTH, 0),
            }),
        },
    })

    BindDrag(scope, timeline, row, Bar, "Delay")

    if not EffectTiming.HasDuration(row.Instance) then
        return
    end

    -- Sits after the bar, so a burst without a duration can still be moved and stretched
    local Handle = CreateBarButton(scope, Jian.Styles.TextColorMuted, {
        Parent = Bar,
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, MARKER_WIDTH, 1, 0),
        ZIndex = 3,
    })

    BindDrag(scope, timeline, row, Handle, "Duration")
end

local function CreateRow(scope : any, timeline : any, instance : Instance, layoutOrder : number) : Row
    local Timing = EffectTiming.Read(instance)

    local Row = {
        Instance = instance,
        Delay = scope:Value(Timing.Delay),
        Duration = scope:Value(Timing.Duration),
        Tail = scope:Value(Timing.Tail),

        Track = scope:New("Frame", {
            Position = UDim2.fromOffset(LABEL_WIDTH, 0),
            Size = UDim2.new(1, -LABEL_WIDTH, 1, 0),
            BackgroundTransparency = 1,
        }),
    }

    scope:New("Frame", {
        Parent = timeline.List,
        LayoutOrder = layoutOrder,
        Size = UDim2.new(1, -SCROLL_BAR_SPACE, 0, ROW_HEIGHT),
        BackgroundTransparency = 1,

        [Seam.Children] = {
            scope:Text({
                Position = UDim2.fromOffset(0, 3),
                Size = UDim2.fromOffset(LABEL_WIDTH - PADDING, 18),
                AutomaticSize = Enum.AutomaticSize.None,
                -- An indicator is always named the same, so its parent says more
                Text = if instance:IsA("StringValue") then `{(instance.Parent :: Instance).Name} ({instance.Value})` else instance.Name,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,
            }),

            scope:Text({
                Position = UDim2.fromOffset(0, 20),
                Size = UDim2.fromOffset(LABEL_WIDTH - PADDING, 16),
                AutomaticSize = Enum.AutomaticSize.None,
                TextSize = 12,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,

                Text = scope:Computed(function(use)
                    local Start = `Starts at {FormatTime(use(Row.Delay))}`

                    return if use(Row.Duration) > 0 then `{Start}, lasts {FormatTime(use(Row.Duration))}` else Start
                end),
            }),

            Row.Track,

            scope:New("Frame", {
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.new(1, 0, 0, 1),
                BackgroundColor3 = Jian.Styles.PanelStrokeColor,
                BorderSizePixel = 0,
            }),
        },
    })

    CreateBar(scope, timeline, Row)

    EffectTiming.Observe(scope, instance, function()
        local NewTiming = EffectTiming.Read(instance)

        Row.Delay:Set(NewTiming.Delay)
        Row.Duration:Set(NewTiming.Duration)
        Row.Tail:Set(NewTiming.Tail)
        UpdateSpan(timeline)
    end)

    return Row
end

local function GetTimedInstances(roots : {Instance}) : {Instance}
    local Instances = {}

    for _, instance in SelectionQueries.GetInstancesInside(roots) do
        -- A locked effect can be deleted
        if instance:IsDescendantOf(game) and EffectTiming.IsTimed(instance) then
            table.insert(Instances, instance)
        end
    end

    return Instances
end

local function AreListsEqual(left : {any}, right : {any}) : boolean
    if #left ~= #right then
        return false
    end

    for index, value in left do
        if value ~= right[index] then
            return false
        end
    end

    return true
end

local function RefreshRows(scope : any, timeline : any)
    local Instances = GetTimedInstances(timeline.Roots)

    -- Playing a sound adds and removes a copy of it, which doesn't change the rows
    if AreListsEqual(Instances, timeline.Instances) then
        return
    end

    if timeline.IsDragging then
        StopDragging(timeline)
    end

    if timeline.RowScope then
        timeline.RowScope:Destroy()
    end

    timeline.RowScope = scope:InnerScope()
    timeline.Instances = Instances
    timeline.InstanceCount:Set(#Instances)
    timeline.Rows = {}

    for index = 1, math.min(#Instances, MAX_ROWS) do
        table.insert(timeline.Rows, CreateRow(timeline.RowScope, timeline, Instances[index], index))
    end

    UpdateSpan(timeline)
end

local function QueueRefresh(scope : any, timeline : any)
    if timeline.IsRefreshQueued then
        return
    end

    timeline.IsRefreshQueued = true

    task.defer(function()
        timeline.IsRefreshQueued = false

        if not timeline.IsDestroyed then
            RefreshRows(scope, timeline)
        end
    end)
end

local function WatchSelection(scope : any, timeline : any)
    if timeline.IsLocked:Get() or not timeline.Widget.Enabled then
        return
    end

    if timeline.RootScope then
        timeline.RootScope:Destroy()
    end

    timeline.RootScope = scope:InnerScope()
    timeline.Roots = SelectionQueries.GetRoots(States.RawSelection:Get())

    for _, root in timeline.Roots do
        for _, event in {root.DescendantAdded, root.DescendantRemoving, root.AncestryChanged} do
            timeline.RootScope:AddObject(event:Connect(function()
                QueueRefresh(scope, timeline)
            end))
        end
    end

    RefreshRows(scope, timeline)
end

local function DrawTicks(scope : any, timeline : any)
    if timeline.TickScope then
        timeline.TickScope:Destroy()
    end

    local TickScope = scope:InnerScope()
    local Span = timeline.Span:Get()
    local Step = GetTickStep(Span)

    timeline.TickScope = TickScope

    for index = 0, math.round(Span / Step) do
        local Time = index * Step

        TickScope:New("Frame", {
            Parent = timeline.Grid,
            Position = UDim2.new(Time / Span, 0, 0, RULER_HEIGHT),
            Size = UDim2.new(0, 1, 1, -RULER_HEIGHT),
            BackgroundColor3 = Jian.Styles.PanelStrokeColor,
            BorderSizePixel = 0,
        })

        TickScope:Text({
            Parent = timeline.Grid,
            AnchorPoint = Vector2.new(if index == 0 then 0 else 0.5, 0),
            Position = UDim2.fromScale(Time / Span, 0),
            Size = UDim2.fromOffset(40, RULER_HEIGHT),
            AutomaticSize = Enum.AutomaticSize.None,
            Text = FormatTime(Time),
            TextSize = 12,
            TextXAlignment = if index == 0 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
            Active = false,
        })
    end
end

local function CreatePlayhead(scope : any, timeline : any)
    local function GetAlpha() : number
        return (os.clock() - States.EmitStartTime:Get()) / timeline.Span:Get()
    end

    scope:New("Frame", {
        Parent = timeline.Grid,
        Size = UDim2.new(0, 2, 1, 0),
        BackgroundColor3 = Jian.Styles.TextColor,
        BorderSizePixel = 0,
        ZIndex = 5,

        Position = scope:Rendered(function()
            return UDim2.fromScale(math.clamp(GetAlpha(), 0, 1), 0)
        end),

        Visible = scope:Rendered(function()
            return os.clock() < States.EmitEndTime:Get() and GetAlpha() <= 1
        end),
    })
end

local function CreateHeader(scope : any, timeline : any) : Frame
    local HasInstances = scope:Computed(function(use)
        return use(timeline.InstanceCount) > 0
    end)

    return scope:Row({
        Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
        HorizontalAlignment = Enum.HorizontalAlignment.Left,

        [Seam.Children] = {
            scope:TextButton({
                LayoutOrder = 1,
                Size = UDim2.new(0, 80, 1, 0),
                Text = "Emit",
                Active = HasInstances,

                [Seam.OnEvent "Activated"] = function()
                    EmitUtils:EmitCurrent(timeline.Instances)
                end,
            }),

            scope:Checkbox({
                LayoutOrder = 2,
                Size = UDim2.fromOffset(100, 20),
                Title = "Lock",
                Value = timeline.IsLocked,
            }),

            scope:Text({
                LayoutOrder = 3,
                Size = UDim2.new(1, -200, 1, 0),
                AutomaticSize = Enum.AutomaticSize.None,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,

                Text = scope:Computed(function(use)
                    local Count = use(timeline.InstanceCount)

                    if Count == 0 then
                        return "Select an effect to see its timing"
                    end

                    if Count > MAX_ROWS then
                        return `Showing the first {MAX_ROWS} of {Count} effects`
                    end

                    return if use(timeline.IsLocked) then "Showing the locked effect" else "Lock keeps these rows when the selection changes"
                end),
            }),
        },
    })
end

function Timeline.Create(scope : any) : DockWidgetPluginGui
    local ThisTimeline = {
        Rows = {},
        Roots = {},
        Instances = {},
        InstanceCount = scope:Value(0),
        Span = scope:Value(MINIMUM_SPAN),
        IsLocked = scope:Value(false),
        IsDragging = false,
        IsRefreshQueued = false,
        IsDestroyed = false,
        RowScope = nil,
        RootScope = nil,
        TickScope = nil,

        Grid = scope:New("Frame", {
            Position = UDim2.fromOffset(LABEL_WIDTH, HEADER_HEIGHT + PADDING),
            Size = UDim2.new(1, -LABEL_WIDTH - SCROLL_BAR_SPACE, 1, -HEADER_HEIGHT - PADDING),
            BackgroundTransparency = 1,
        }),

        List = scope:ScrollingList({
            Position = UDim2.fromOffset(0, ROWS_TOP),
            Size = UDim2.new(1, 0, 1, -ROWS_TOP),
        }),

        Widget = scope:Widget({
            WidgetId = "EffectDesignerSuiteTimeline",
            Title = "Effect Designer Suite — Timeline",
            InitialEnabled = false,
            DefaultWidth = 720,
            DefaultHeight = 320,
            MinimumWidth = 420,
            MinimumHeight = 200,
        }),
    }

    local Widget = ThisTimeline.Widget

    scope:Background({
        Parent = Widget,
    })

    scope:New("Frame", {
        Parent = Widget,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,

        [Seam.Children] = {
            scope:Padding({}),
            CreateHeader(scope, ThisTimeline),
            ThisTimeline.Grid,
            ThisTimeline.List,
        },
    })

    DrawTicks(scope, ThisTimeline)
    CreatePlayhead(scope, ThisTimeline)

    scope:OnChanged(ThisTimeline.Span, function()
        DrawTicks(scope, ThisTimeline)
    end)

    for _, state in {States.RawSelection, ThisTimeline.IsLocked} do
        scope:OnChanged(state, function()
            WatchSelection(scope, ThisTimeline)
        end)
    end

    scope:OnChanged(Widget, function(property : string)
        if property == "Enabled" then
            WatchSelection(scope, ThisTimeline)
        end
    end)

    scope:AddObject(function()
        ThisTimeline.IsDestroyed = true
    end)

    return Widget
end

return Timeline

local EditorSession = {}

-- Constants
const COLOR_SEQUENCE_ATTRIBUTE = "EffectDesignerOklabColorSequence"
const CURVE_ATTRIBUTE_PREFIX = "EffectDesignerCurve_"
const MAX_COLOR_POINTS = 20
const POINT_TOLERANCE = 1e-4
const OUTDATED_TOLERANCE = 0.02 -- Older versions sampled the same points slightly differently

const DEFAULT_CURVE_RANGES = {
    Transparency = {0, 1},
    Scale = {0, 1},
}

-- Services
const HttpService = game:GetService("HttpService")

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local States = require(Bin.Objects.States)
local Jian = require(Bin.Packages.Jian)
local PartAnimation = require(script.Parent.PartAnimation)
local SelectionQueries = require(script.Parent.SelectionQueries)
local ChangeHistory = require(script.Parent.ChangeHistory)
local PropertyMaps = require(script.Parent.PropertyMaps)

-- Constants extended
const WHITE_COLOR_POINTS = {
    Jian.ColorPoints.FromColor3(Color3.new(1, 1, 1), 0),
    Jian.ColorPoints.FromColor3(Color3.new(1, 1, 1), 1),
}

local function DecodePoints(encodedPoints : any) : {any}?
    if typeof(encodedPoints) ~= "string" then
        return nil
    end

    local Success, Points = pcall(HttpService.JSONDecode, HttpService, encodedPoints)

    return if Success and typeof(Points) == "table" and #Points >= 2 then Points else nil
end

local function GetDefaultCurve(property : string) : ({any}, number, number)
    local Range = DEFAULT_CURVE_RANGES[property] or {0, 10}
    local Points = Jian.CurvePoints.Normalize({
        {Time = 0, Value = if property == "Scale" then 1 else 0.5},
        {Time = 1, Value = if property == "Scale" then 1 else 0.5},
    })

    return Points, Range[1], Range[2]
end

local function DecodeColorPoints(encodedPoints : any) : {any}?
    local Points = DecodePoints(encodedPoints)

    if Points == nil or #Points > MAX_COLOR_POINTS then
        return nil
    end

    for _, point in Points do
        if typeof(point) ~= "table" then
            return nil
        end

        for _, key in {"Time", "L", "A", "B"} do
            if typeof(point[key]) ~= "number" then
                return nil
            end
        end
    end

    table.sort(Points, function(left, right)
        return left.Time < right.Time
    end)

    return if Points[1].Time == 0 and Points[#Points].Time == 1 then Points else nil
end

local function SetAttributes(instance : Instance, attributes : {[string] : any})
    for name, value in attributes do
        instance:SetAttribute(name, value)
    end
end

local function TrySetProperty(instance : any, property : string, value : any) : boolean
    return (pcall(function()
        instance[property] = value
    end))
end

local function ReadNumberSequence(instance : any, property : string) : NumberSequence?
    local Success, Value = pcall(function()
        return instance[property]
    end)

    return if Success and typeof(Value) == "NumberSequence" then Value else nil
end

local function GetDifference(left : any, right : any) : number
    if typeof(left) == "number" then
        return math.abs(left - right)
    end

    return math.max(math.abs(left.R - right.R), math.abs(left.G - right.G), math.abs(left.B - right.B))
end

local function GetValueAtTime(sequence : any, time : number) : any
    local Keypoints = sequence.Keypoints

    for index = 2, #Keypoints do
        local Start = Keypoints[index - 1]
        local Finish = Keypoints[index]

        if time <= Finish.Time then
            local Alpha = (time - Start.Time) / (Finish.Time - Start.Time)

            return if typeof(Start.Value) == "number" then math.lerp(Start.Value, Finish.Value, Alpha) else Start.Value:Lerp(Finish.Value, Alpha)
        end
    end

    return Keypoints[#Keypoints].Value
end

-- Saved points are outdated once something else changes the property, like a resize or the Properties window
local function IsOutdated(savedSequence : any, currentSequence : any, range : number) : boolean
    local TotalDifference = 0

    for _, keypoint in currentSequence.Keypoints do
        TotalDifference += GetDifference(keypoint.Value, GetValueAtTime(savedSequence, keypoint.Time))
    end

    return TotalDifference / #currentSequence.Keypoints > OUTDATED_TOLERANCE * range
end

local function ArePointsEqual(left : {any}, right : {any}) : boolean
    if #left ~= #right then
        return false
    end

    for index, point in left do
        for key, value in point do
            if math.abs(value - (right[index][key] or math.huge)) > POINT_TOLERANCE then
                return false
            end
        end
    end

    return true
end

-- Curve points saved by the plugin keep their handles, so they win over the property's own keypoints
function EditorSession.ReadCurve(instance : any, property : string) : ({any}, number, number)
    local AttributeName = CURVE_ATTRIBUTE_PREFIX .. property
    local SavedPoints = DecodePoints(instance:GetAttribute(AttributeName))

    local SavedMin = tonumber(instance:GetAttribute(`{AttributeName}_MinRange`)) or 0
    local SavedMax = tonumber(instance:GetAttribute(`{AttributeName}_MaxRange`)) or 1
    local Sequence = ReadNumberSequence(instance, property)

    if SavedPoints and not (Sequence and IsOutdated(Jian.CurvePoints.ToNumberSequence(SavedPoints, SavedMin, SavedMax), Sequence, SavedMax - SavedMin)) then
        return SavedPoints, SavedMin, SavedMax
    end

    if Sequence then
        return Jian.CurvePoints.FromNumberSequence(Sequence)
    end

    return GetDefaultCurve(property)
end

function EditorSession.ReadColorPoints(instance : any) : {any}
    local SavedPoints = DecodeColorPoints(instance:GetAttribute(COLOR_SEQUENCE_ATTRIBUTE))

    local HasSequence = SelectionQueries.HasColorSequence(instance)

    if SavedPoints and not (HasSequence and IsOutdated(Jian.ColorPoints.ToColorSequence(SavedPoints), instance.Color, 1)) then
        return SavedPoints
    end

    if HasSequence then
        return Jian.ColorPoints.FromColorSequence(instance.Color)
    end

    if instance:IsA("BasePart") then
        return Jian.ColorPoints.FromColorSequence(ColorSequence.new(instance.Color))
    end

    return WHITE_COLOR_POINTS
end

function EditorSession.Create(scope : any)
    local Points, MinRange, MaxRange = GetDefaultCurve("")
    local SelectionScope = nil

    local Session = {
        CurveProperty = scope:Value(""),
        CurveMinRange = scope:Value(MinRange),
        CurveMaxRange = scope:Value(MaxRange),
        CurvePoints = scope:Value(Points),
        ColorSequencePoints = scope:Value(WHITE_COLOR_POINTS),
        ActiveColorPointIndex = scope:Value(nil),
        ColorPickerValue = scope:Value(Color3.new(1, 1, 1)),
        SavedCurve = scope:Value({Points = Points, Min = MinRange, Max = MaxRange}),
        SavedColorPoints = scope:Value(WHITE_COLOR_POINTS),
        Clipboard = scope:Value({}), -- Holds the copied Value or Look in a table, because states keep the type of their first value
        CurveEditorWidget = nil,
        ColorSequenceWidget = nil,
        ColorPickerWidget = nil,
    }

    Session.CanEditCurve = scope:Computed(function(use)
        local Inspected = use(States.RawSelection)[1]
        local Property = use(Session.CurveProperty)

        return Inspected ~= nil and (PropertyMaps.IsCurveProperty(Inspected, Property) or ReadNumberSequence(Inspected, Property) ~= nil)
    end)

    Session.HasCurveChanges = scope:Computed(function(use)
        local Saved = use(Session.SavedCurve)

        return use(Session.CurvePoints) ~= Saved.Points or use(Session.CurveMinRange) ~= Saved.Min or use(Session.CurveMaxRange) ~= Saved.Max
    end)

    Session.HasColorChanges = scope:Computed(function(use)
        return use(Session.ColorSequencePoints) ~= use(Session.SavedColorPoints)
    end)

    function Session.MarkCurveSaved()
        Session.SavedCurve:Set({
            Points = Session.CurvePoints:Get(),
            Min = Session.CurveMinRange:Get(),
            Max = Session.CurveMaxRange:Get(),
        })
    end

    function Session.ReadCurveState()
        local Property = Session.CurveProperty:Get()
        local Inspected = SelectionQueries.GetInspectedInstance()
        local NewPoints, NewMinRange, NewMaxRange

        if Inspected and Property ~= "" then
            NewPoints, NewMinRange, NewMaxRange = EditorSession.ReadCurve(Inspected, Property)
        else
            NewPoints, NewMinRange, NewMaxRange = GetDefaultCurve(Property)
        end

        Session.CurvePoints:Set(NewPoints)
        Session.CurveMinRange:Set(NewMinRange)
        Session.CurveMaxRange:Set(NewMaxRange)
        Session.MarkCurveSaved()
    end

    function Session.ReadColorSequenceState()
        local Inspected = SelectionQueries.GetInspectedInstance()

        Session.ActiveColorPointIndex:Set(nil)
        Session.ColorSequencePoints:Set(if Inspected then EditorSession.ReadColorPoints(Inspected) else WHITE_COLOR_POINTS)
        Session.SavedColorPoints:Set(Session.ColorSequencePoints:Get())

        if Session.ColorPickerWidget then
            Session.ColorPickerWidget.Enabled = false
        end
    end

    function Session.OpenCurveEditor(property : string)
        Session.CurveProperty:Set(property)
        Session.ReadCurveState()
        Session.CurveEditorWidget.Enabled = true
    end

    function Session.OpenColorSequenceEditor()
        Session.ReadColorSequenceState()
        Session.ColorSequenceWidget.Enabled = true
    end

    function Session.EditColorPoint(index : number?)
        local Point = if index then Session.ColorSequencePoints:Get()[index] else nil

        if Point then
            Session.ActiveColorPointIndex:Set(index)
            Session.ColorPickerValue:Set(Jian.ColorPoints.ToColor3(Point))
        end

        Session.ColorPickerWidget.Enabled = Point ~= nil
    end

    function Session.ApplyCurve()
        local Property = Session.CurveProperty:Get()
        local CurrentPoints = Session.CurvePoints:Get()
        local CurrentMinRange = Session.CurveMinRange:Get()
        local CurrentMaxRange = Session.CurveMaxRange:Get()

        if not Session.CanEditCurve:Get() or CurrentMinRange > CurrentMaxRange then
            return
        end

        local NewSequence = Jian.CurvePoints.ToNumberSequence(CurrentPoints, CurrentMinRange, CurrentMaxRange)
        local AttributeName = CURVE_ATTRIBUTE_PREFIX .. Property

        local Attributes = {
            [AttributeName] = HttpService:JSONEncode(CurrentPoints),
            [`{AttributeName}_MinRange`] = CurrentMinRange,
            [`{AttributeName}_MaxRange`] = CurrentMaxRange,
        }

        ChangeHistory.Record("Apply Curve", function()
            for _, instance in SelectionQueries.GetPropertyEditTargets() do
                if instance:IsA("BasePart") then
                    PartAnimation.Ensure(instance, Bin)
                    SetAttributes(instance, Attributes)
                elseif TrySetProperty(instance, Property, NewSequence) then
                    SetAttributes(instance, Attributes)
                end
            end
        end)

        Session.MarkCurveSaved()
    end

    function Session.ApplyColorSequence()
        local CurrentPoints = Session.ColorSequencePoints:Get()
        local NewSequence = Jian.ColorPoints.ToColorSequence(CurrentPoints)
        local EncodedPoints = HttpService:JSONEncode(CurrentPoints)

        ChangeHistory.Record("Apply Color Sequence", function()
            for _, instance in SelectionQueries.GetPropertyEditTargets() do
                if instance:IsA("BasePart") then
                    PartAnimation.Ensure(instance, Bin)
                    instance:SetAttribute(COLOR_SEQUENCE_ATTRIBUTE, EncodedPoints)
                elseif SelectionQueries.HasColorSequence(instance) and TrySetProperty(instance, "Color", NewSequence) then
                    instance:SetAttribute(COLOR_SEQUENCE_ATTRIBUTE, EncodedPoints)
                end
            end
        end)

        Session.SavedColorPoints:Set(CurrentPoints)
    end

    -- Shows changes made outside the editors, like an undo. Edits that aren't applied yet are kept.
    function Session.RefreshEditors()
        local Inspected = SelectionQueries.GetInspectedInstance()

        if Inspected == nil then
            return
        end

        if not Session.HasCurveChanges:Get() then
            Session.ReadCurveState()
        end

        if not Session.HasColorChanges:Get() and not ArePointsEqual(Session.ColorSequencePoints:Get(), EditorSession.ReadColorPoints(Inspected)) then
            Session.ReadColorSequenceState()
        end
    end

    scope:OnChanged(States.RawSelection, function()
        local Inspected = SelectionQueries.GetInspectedInstance()

        if SelectionScope then
            SelectionScope:Destroy()
        end

        SelectionScope = scope:InnerScope()
        Session.ReadCurveState()
        Session.ReadColorSequenceState()

        if Inspected == nil then
            return
        end

        SelectionScope:AddObject(Inspected.AttributeChanged:Connect(function()
            task.defer(Session.RefreshEditors)
        end))

        SelectionScope:OnChanged(Inspected, function(property : string)
            if property == "Color" or property == Session.CurveProperty:Get() then
                task.defer(Session.RefreshEditors)
            end
        end)
    end)

    return Session
end

return EditorSession

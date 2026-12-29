local EditorSession = {}

-- Constants
const COLOR_SEQUENCE_ATTRIBUTE = "EffectDesignerOklabColorSequence"
const CURVE_ATTRIBUTE_PREFIX = "EffectDesignerCurve_"
const MAX_COLOR_POINTS = 20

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

-- Curve points saved by the plugin keep their handles, so they win over the property's own keypoints
function EditorSession.ReadCurve(instance : any, property : string) : ({any}, number, number)
    local AttributeName = CURVE_ATTRIBUTE_PREFIX .. property
    local SavedPoints = DecodePoints(instance:GetAttribute(AttributeName))

    if SavedPoints then
        return SavedPoints, tonumber(instance:GetAttribute(`{AttributeName}_MinRange`)) or 0, tonumber(instance:GetAttribute(`{AttributeName}_MaxRange`)) or 1
    end

    local Success, Value = pcall(function()
        return instance[property]
    end)

    if Success and typeof(Value) == "NumberSequence" then
        return Jian.CurvePoints.FromNumberSequence(Value)
    end

    return GetDefaultCurve(property)
end

function EditorSession.ReadColorPoints(instance : any) : {any}
    local SavedPoints = DecodeColorPoints(instance:GetAttribute(COLOR_SEQUENCE_ATTRIBUTE))

    if SavedPoints then
        return SavedPoints
    end

    if SelectionQueries.HasColorSequence(instance) then
        return Jian.ColorPoints.FromColorSequence(instance.Color)
    end

    if instance:IsA("BasePart") then
        return Jian.ColorPoints.FromColorSequence(ColorSequence.new(instance.Color))
    end

    return WHITE_COLOR_POINTS
end

function EditorSession.Create(scope : any)
    local Points, MinRange, MaxRange = GetDefaultCurve("")

    local Session = {
        CurveProperty = scope:Value(""),
        CurveMinRange = scope:Value(MinRange),
        CurveMaxRange = scope:Value(MaxRange),
        CurvePoints = scope:Value(Points),
        ColorSequencePoints = scope:Value(WHITE_COLOR_POINTS),
        ActiveColorPointIndex = scope:Value(nil),
        ColorPickerValue = scope:Value(Color3.new(1, 1, 1)),
        CopiedValue = nil, -- Not a state, because states keep the type of their first value
        CurveEditorWidget = nil,
        ColorSequenceWidget = nil,
        ColorPickerWidget = nil,
    }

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
    end

    function Session.ReadColorSequenceState()
        local Inspected = SelectionQueries.GetInspectedInstance()

        Session.ActiveColorPointIndex:Set(nil)
        Session.ColorSequencePoints:Set(if Inspected then EditorSession.ReadColorPoints(Inspected) else WHITE_COLOR_POINTS)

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

        if Property == "" or CurrentMinRange > CurrentMaxRange then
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
    end

    scope:OnChanged(States.RawSelection, function()
        Session.ReadCurveState()
        Session.ReadColorSequenceState()
    end)

    return Session
end

return EditorSession

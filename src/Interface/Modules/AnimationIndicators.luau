local AnimationIndicators = {}

-- Types
export type Point = {
    Title : string,
    Object : any,
    IsMidpoint : boolean,
}

-- Constants
const INDICATOR_NAME = "AnimationIndicator"
const ORIGIN_NAME = "Origin"
const TARGET_NAME = "Target"
const MOVER_NAME = "Mover"
const MIDPOINT_NAME = "Midpoint"
const MIDPOINT_PATTERN = `^{MIDPOINT_NAME}(%d*)$`
const MINIMUM_START_DISTANCE = 6

AnimationIndicators.DEFAULTS = {
    DelayTime = 0,
    Duration = 1,
    Reverses = false,
    RepeatCount = 0,
    TweenDirection = "Out",
    TweenStyle = "Linear",
}

const VALUE_CLASSES = {
    number = "NumberValue",
    boolean = "BoolValue",
    string = "StringValue",
}

local function GetMidpointIndex(instance : Instance) : number?
    local Digits = instance.Name:match(MIDPOINT_PATTERN)

    if Digits == nil or not (instance:IsA("Attachment") or instance:IsA("BasePart")) then
        return nil
    end

    return tonumber(Digits) or 1 -- PlayEffect plays a midpoint without a number first
end

local function GetMidpoints(host : Instance) : {Instance}
    local Midpoints = {}

    for _, child in host:GetChildren() do
        if GetMidpointIndex(child) then
            table.insert(Midpoints, child)
        end
    end

    table.sort(Midpoints, function(left, right)
        return GetMidpointIndex(left) < GetMidpointIndex(right)
    end)

    return Midpoints
end

local function GetWorldCFrame(point : any) : CFrame?
    if point == nil then
        return nil
    end

    if point:IsA("Attachment") then
        return point.WorldCFrame
    end

    return if point:IsA("BasePart") then point.CFrame else nil
end

local function IsPathPoint(instance : Instance) : boolean
    return instance.Name == ORIGIN_NAME or instance.Name == TARGET_NAME or instance.Name == MOVER_NAME or GetMidpointIndex(instance) ~= nil
end

local function EnsureAttachment(parent : Instance, name : string, cframe : CFrame?)
    if parent:FindFirstChild(name) then
        return
    end

    local Attachment = Instance.new("Attachment")
    Attachment.Name = name
    Attachment.CFrame = cframe or CFrame.identity
    Attachment.Parent = parent
end

local function CreateSetting(indicator : Instance, name : string, value : any)
    local Object = Instance.new(VALUE_CLASSES[typeof(value)]) :: any
    Object.Name = name
    Object.Value = value
    Object.Parent = indicator
end

function AnimationIndicators.IsIndicator(instance : Instance) : boolean
    return instance:IsA("StringValue") and instance.Name == INDICATOR_NAME
end

-- Also finds the animation of a selected path point, so the point can be moved without losing it
function AnimationIndicators.Find(instance : Instance) : StringValue?
    if AnimationIndicators.IsIndicator(instance) then
        return instance :: StringValue
    end

    local Indicator = instance:FindFirstChild(INDICATOR_NAME)

    if Indicator == nil and instance.Parent and IsPathPoint(instance) then
        Indicator = instance.Parent:FindFirstChild(INDICATOR_NAME)
    end

    return if Indicator and AnimationIndicators.IsIndicator(Indicator) then Indicator :: StringValue else nil
end

function AnimationIndicators.FindAll(instances : {Instance}) : {StringValue}
    local Indicators = {}

    for _, instance in instances do
        local Indicator = AnimationIndicators.Find(instance)

        if Indicator and not table.find(Indicators, Indicator) then
            table.insert(Indicators, Indicator)
        end
    end

    return Indicators
end

function AnimationIndicators.GetHosts(instances : {Instance}) : {Instance}
    local Hosts = {}

    for _, instance in instances do
        local Indicator = AnimationIndicators.Find(instance)
        local Host = if Indicator then Indicator.Parent else instance

        if (Indicator or GetWorldCFrame(instance)) and not table.find(Hosts, Host) then
            table.insert(Hosts, Host)
        end
    end

    return Hosts
end

-- The type is the value of the indicator itself, and the other settings are inside it
function AnimationIndicators.GetSettingObject(indicator : Instance, name : string) : any
    return if name == "Type" then indicator else indicator:FindFirstChild(name)
end

function AnimationIndicators.Read(indicator : Instance, name : string) : any
    local Object = AnimationIndicators.GetSettingObject(indicator, name)

    return if Object then Object.Value else AnimationIndicators.DEFAULTS[name]
end

function AnimationIndicators.Write(indicator : Instance, name : string, value : any)
    local Object = AnimationIndicators.GetSettingObject(indicator, name)

    if Object then
        Object.Value = value
    else
        CreateSetting(indicator, name, value)
    end
end

-- Empty when the origin or target is missing, because PlayEffect doesn't play the animation then
function AnimationIndicators.GetPoints(indicator : StringValue) : {Point}
    local Host = indicator.Parent
    local Origin = Host and Host:FindFirstChild(ORIGIN_NAME)
    local Target = Host and Host:FindFirstChild(TARGET_NAME)

    if not GetWorldCFrame(Origin) or not GetWorldCFrame(Target) then
        return {}
    end

    local Points = {{Title = "Start", Object = Origin, IsMidpoint = false}}

    if indicator.Value == "Bezier" then
        for index, midpoint in GetMidpoints(Host) do
            table.insert(Points, {Title = `{MIDPOINT_NAME} {index}`, Object = midpoint, IsMidpoint = true})
        end
    end

    table.insert(Points, {Title = "End", Object = Target, IsMidpoint = false})

    return Points
end

function AnimationIndicators.ArePointsEqual(left : Point, right : Point) : boolean
    return left.Title == right.Title and left.Object == right.Object
end

function AnimationIndicators.GetPositions(points : {Point}) : {Vector3}
    local Positions = {}

    for _, point in points do
        table.insert(Positions, (GetWorldCFrame(point.Object) :: CFrame).Position)
    end

    return Positions
end

-- The first midpoint goes above the path, so the curve is visible right away
function AnimationIndicators.AddMidpoint(indicator : StringValue) : Attachment
    local Host = indicator.Parent :: Instance
    local Points = AnimationIndicators.GetPoints(indicator)
    local Midpoints = GetMidpoints(Host)
    local LastMidpoint = Midpoints[#Midpoints]

    local Midpoint = Instance.new("Attachment")
    Midpoint.Name = `{MIDPOINT_NAME}{if LastMidpoint then GetMidpointIndex(LastMidpoint) + 1 else 1}`
    Midpoint.Parent = Host

    if #Points >= 2 then
        local Previous = GetWorldCFrame(Points[#Points - 1].Object) :: CFrame
        local Target = GetWorldCFrame(Points[#Points].Object) :: CFrame
        local Height = if LastMidpoint then 0 else (Target.Position - Previous.Position).Magnitude / 2

        Midpoint.WorldCFrame = Previous:Lerp(Target, 0.5) + Vector3.yAxis * Height
    end

    return Midpoint
end

-- Numbers the other midpoints again, so their names match the order they play in
function AnimationIndicators.RemoveMidpoint(midpoint : Instance)
    local Host = midpoint.Parent :: Instance
    midpoint.Parent = nil

    for index, other in GetMidpoints(Host) do
        other.Name = `{MIDPOINT_NAME}{index}`
    end
end

-- Keeps the settings and points that already exist, so it also changes the kind and adds back missing points
function AnimationIndicators.Apply(host : any, kind : string) : StringValue
    local Indicator = host:FindFirstChild(INDICATOR_NAME)
    local Size = if host:IsA("BasePart") then host.Size else Vector3.zero

    if Indicator == nil then
        Indicator = Instance.new("StringValue")
        Indicator.Name = INDICATOR_NAME

        for name, value in AnimationIndicators.DEFAULTS do
            CreateSetting(Indicator, name, value)
        end

        Indicator.Parent = host
    end

    Indicator.Value = kind

    if not host:IsA("BasePart") then
        EnsureAttachment(host, MOVER_NAME)
    end

    EnsureAttachment(host, ORIGIN_NAME)
    EnsureAttachment(host, TARGET_NAME, CFrame.new(0, 0, -math.max(Size.Magnitude * 2, MINIMUM_START_DISTANCE)))

    if kind == "Bezier" and #GetMidpoints(host) == 0 then
        AnimationIndicators.AddMidpoint(Indicator)
    end

    return Indicator
end

return AnimationIndicators

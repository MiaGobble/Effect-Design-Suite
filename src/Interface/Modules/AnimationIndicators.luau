local AnimationIndicators = {}

-- Constants
const INDICATOR_NAME = "AnimationIndicator"
const ORIGIN_NAME = "Origin"
const TARGET_NAME = "Target"
const MOVER_NAME = "Mover"
const MIDPOINT_NAME = "Midpoint"
const MIDPOINT_PATTERN = `^{MIDPOINT_NAME}(%d*)$`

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

local function EnsureAttachment(parent : Instance, name : string)
    if parent:FindFirstChild(name) then
        return
    end

    local Attachment = Instance.new("Attachment")
    Attachment.Name = name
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
function AnimationIndicators.GetPath(indicator : StringValue) : {CFrame}
    local Host = indicator.Parent
    local Origin = Host and GetWorldCFrame(Host:FindFirstChild(ORIGIN_NAME))
    local Target = Host and GetWorldCFrame(Host:FindFirstChild(TARGET_NAME))

    if not Origin or not Target then
        return {}
    end

    local Path = {Origin}

    if indicator.Value == "Bezier" then
        for _, midpoint in GetMidpoints(Host) do
            table.insert(Path, GetWorldCFrame(midpoint))
        end
    end

    table.insert(Path, Target)

    return Path
end

function AnimationIndicators.AddMidpoint(indicator : StringValue) : Attachment
    local Host = indicator.Parent :: Instance
    local Path = AnimationIndicators.GetPath(indicator)
    local Midpoints = GetMidpoints(Host)
    local LastMidpoint = Midpoints[#Midpoints]
    local Index = if LastMidpoint then GetMidpointIndex(LastMidpoint) + 1 else 1

    local Midpoint = Instance.new("Attachment")
    Midpoint.Name = `{MIDPOINT_NAME}{Index}`
    Midpoint.Parent = Host

    if #Path >= 2 then
        Midpoint.WorldCFrame = Path[#Path - 1]:Lerp(Path[#Path], 0.5)
    end

    return Midpoint
end

function AnimationIndicators.Create(parent : Instance, kind : string) : Instance
    local Existing = parent:FindFirstChild(INDICATOR_NAME)

    if Existing then
        return Existing
    end

    local Indicator = Instance.new("StringValue")
    Indicator.Name = INDICATOR_NAME
    Indicator.Value = kind

    for name, value in AnimationIndicators.DEFAULTS do
        CreateSetting(Indicator, name, value)
    end

    Indicator.Parent = parent

    if not parent:IsA("BasePart") then
        EnsureAttachment(parent, MOVER_NAME)
    end

    EnsureAttachment(parent, ORIGIN_NAME)
    EnsureAttachment(parent, TARGET_NAME)

    if kind == "Bezier" then
        EnsureAttachment(parent, `{MIDPOINT_NAME}1`)
    end

    return Indicator
end

return AnimationIndicators

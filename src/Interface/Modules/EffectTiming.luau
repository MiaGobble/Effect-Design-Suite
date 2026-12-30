local EffectTiming = {}

-- Types
export type Timing = {
    Delay : number,
    Duration : number,
    Tail : number,
}

-- Constants
const EFFECT_MODULE_PATTERN = "Identifier%s*=%s*[\"']VISUAL_EFFECT"
const DEFAULT_PART_ANIMATION_DURATION = 1
EffectTiming.MINIMUM_ANIMATION_DURATION = 0.05

const TIMED_CLASSES = {
    ParticleEmitter = true,
    Beam = true,
    Trail = true,
    Sound = true,
}

const ATTRIBUTE_NAMES = {
    Delay = "EmitDelay",
    Duration = "EmitDuration",
}

const INDICATOR_VALUE_NAMES = {
    Delay = "DelayTime",
    Duration = "Duration",
}

-- Imports
local AnimationIndicators = require(script.Parent.AnimationIndicators)
local PartAnimation = require(script.Parent.PartAnimation)

local function IsAnimatedPart(instance : Instance) : boolean
    return instance:IsA("BasePart") and instance:FindFirstChild(PartAnimation.REFERENCE_NAME) ~= nil
end

local function IsEffectModule(instance : any) : boolean
    return instance:IsA("ModuleScript") and instance.Source:find(EFFECT_MODULE_PATTERN) ~= nil
end

local function ReadAttribute(instance : Instance, name : string) : number
    return tonumber(instance:GetAttribute(name)) or 0
end

-- Time an animation keeps going after its first pass, because it reverses or repeats
local function GetIndicatorTail(indicator : Instance, duration : number) : number
    local PassCount = math.max(AnimationIndicators.Read(indicator, "RepeatCount"), 0) + 1
    local PassDuration = if AnimationIndicators.Read(indicator, "Reverses") then duration * 2 else duration

    return PassDuration * PassCount - duration
end

-- Time something stays visible or audible after it stops emitting
local function GetTail(instance : any, duration : number) : number
    if instance:IsA("ParticleEmitter") then
        return instance.Lifetime.Max
    end

    if instance:IsA("Trail") then
        return instance.Lifetime
    end

    if instance:IsA("Sound") and duration <= 0 and instance.PlaybackSpeed > 0 then
        return instance.TimeLength / instance.PlaybackSpeed
    end

    return 0
end

function EffectTiming.IsTimed(instance : Instance) : boolean
    return TIMED_CLASSES[instance.ClassName] or AnimationIndicators.IsIndicator(instance) or IsAnimatedPart(instance) or IsEffectModule(instance)
end

-- Effect modules set their own lifetime in code
function EffectTiming.HasDuration(instance : Instance) : boolean
    return not instance:IsA("ModuleScript")
end

-- Animations need a duration, but emitting for no time is a single burst
function EffectTiming.GetMinimumDuration(instance : Instance) : number
    return if AnimationIndicators.IsIndicator(instance) or IsAnimatedPart(instance) then EffectTiming.MINIMUM_ANIMATION_DURATION else 0
end

function EffectTiming.Read(instance : Instance) : Timing
    if AnimationIndicators.IsIndicator(instance) then
        local Duration = AnimationIndicators.Read(instance, INDICATOR_VALUE_NAMES.Duration)

        return {
            Delay = AnimationIndicators.Read(instance, INDICATOR_VALUE_NAMES.Delay),
            Duration = Duration,
            Tail = GetIndicatorTail(instance, Duration),
        }
    end

    local Duration = ReadAttribute(instance, ATTRIBUTE_NAMES.Duration)

    if IsAnimatedPart(instance) and Duration <= 0 then
        Duration = DEFAULT_PART_ANIMATION_DURATION
    end

    return {
        Delay = ReadAttribute(instance, ATTRIBUTE_NAMES.Delay),
        Duration = Duration,
        Tail = GetTail(instance, Duration),
    }
end

function EffectTiming.GetEndTime(instance : Instance) : number
    local Timing = EffectTiming.Read(instance)

    return Timing.Delay + Timing.Duration + Timing.Tail
end

function EffectTiming.Write(instance : Instance, name : string, value : number)
    if AnimationIndicators.IsIndicator(instance) then
        AnimationIndicators.Write(instance, INDICATOR_VALUE_NAMES[name], value)
    else
        instance:SetAttribute(ATTRIBUTE_NAMES[name], value)
    end
end

function EffectTiming.Observe(scope : any, instance : Instance, callback : () -> ())
    scope:AddObject(instance.AttributeChanged:Connect(callback))
    scope:AddObject(instance.Changed:Connect(callback))

    if not AnimationIndicators.IsIndicator(instance) then
        return
    end

    for _, object in instance:GetChildren() do
        if object:IsA("ValueBase") then
            scope:AddObject((object :: any).Changed:Connect(callback))
        end
    end
end

return EffectTiming

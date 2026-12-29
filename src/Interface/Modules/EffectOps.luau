local EffectOps = {}

-- Constants
const MATH_OPERATIONS = {
    add = function(value : number, amount : number) : number
        return value + amount
    end,

    subtract = function(value : number, amount : number) : number
        return value - amount
    end,

    multiply = function(value : number, amount : number) : number
        return value * amount
    end,

    divide = function(value : number, amount : number) : number
        return value / amount
    end,
}

const SCALE_OPERATIONS = {
    multiply = true,
    divide = true,
}

-- Imports
local ChangeHistory = require(script.Parent:FindFirstChild("ChangeHistory"))

function EffectOps.ScaleValueByMultiplier(value, multiplier : number)
    local ValueType = typeof(value)

    if ValueType == "number" then
        return value * multiplier
    end

    if ValueType == "NumberRange" then
        return NumberRange.new(value.Min * multiplier, value.Max * multiplier)
    end

    if ValueType == "NumberSequence" then
        local Keypoints = {}

        for _, keypoint in value.Keypoints do
            table.insert(Keypoints, NumberSequenceKeypoint.new(
                keypoint.Time,
                keypoint.Value * multiplier,
                keypoint.Envelope * multiplier
            ))
        end

        return NumberSequence.new(Keypoints)
    end

    if ValueType == "Vector3" then
        return value * multiplier
    end

    return value
end

function EffectOps.ApplyResizeMultiplier(multiplier : number, instances : {Instance})
    if not multiplier then
        return
    end

    ChangeHistory.Record("Resize", function()
        for _, instance in instances do
            if instance:IsA("ParticleEmitter") then
                instance.Size = EffectOps.ScaleValueByMultiplier(instance.Size, multiplier)
            elseif instance:IsA("Beam") then
                instance.Width0 = instance.Width0 * multiplier
                instance.Width1 = instance.Width1 * multiplier
            elseif instance:IsA("Trail") then
                instance.WidthScale = EffectOps.ScaleValueByMultiplier(instance.WidthScale, multiplier)
            elseif instance:IsA("Attachment") then
                instance.Position = instance.Position * multiplier
            end
        end
    end)
end

-- Envelopes are random ranges around a value, so adding to the value doesn't change them
local function ApplyToValue(value : any, amount : number, operation : string) : any
    local Operate = MATH_OPERATIONS[operation]
    local ValueType = typeof(value)

    if ValueType == "number" then
        return Operate(value, amount)
    end

    if ValueType == "NumberRange" then
        local First = Operate(value.Min, amount)
        local Second = Operate(value.Max, amount)

        return NumberRange.new(math.min(First, Second), math.max(First, Second))
    end

    if ValueType == "NumberSequence" then
        local Keypoints = {}

        for _, keypoint in value.Keypoints do
            local Envelope = if SCALE_OPERATIONS[operation] then math.abs(Operate(keypoint.Envelope, amount)) else keypoint.Envelope
            table.insert(Keypoints, NumberSequenceKeypoint.new(keypoint.Time, Operate(keypoint.Value, amount), Envelope))
        end

        return NumberSequence.new(Keypoints)
    end

    return value
end

function EffectOps.ApplyMathOperation(amount : number, property : string, operation : string, instances : {Instance})
    if operation == "divide" and amount == 0 then
        return
    end

    ChangeHistory.Record(`Math {operation}`, function()
        for _, instance in instances do
            if instance:IsA("ParticleEmitter") then
                instance[property] = ApplyToValue(instance[property], amount, operation)
            end
        end
    end)
end

return EffectOps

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

-- Envelopes are random ranges around a value, so adding to the value doesn't change them
function EffectOps.ApplyToValue(value : any, amount : number, operation : string) : any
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
                instance[property] = EffectOps.ApplyToValue(instance[property], amount, operation)
            end
        end
    end)
end

return EffectOps

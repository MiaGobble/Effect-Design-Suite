local ParticleEstimates = {}

-- Types
export type Estimate = {
    Emitter : ParticleEmitter,
    Count : number,
    IsHeavy : boolean,
}

export type Report = {
    Estimates : {Estimate}, -- Highest count first
    Total : number,
    IsHeavy : boolean,
    AboveMobileRate : number,
    AboveMaximumRate : number,
}

-- Constants
const MAXIMUM_LIFETIME = 20
const HEAVY_EMITTER_COUNT = 200
const HEAVY_TOTAL_COUNT = 500

-- Roblox emits at most this many particles per second from one emitter, even if Rate is higher
ParticleEstimates.MAXIMUM_RATE = 400
ParticleEstimates.MAXIMUM_MOBILE_RATE = 100

-- Imports
local EffectTiming = require(script.Parent.EffectTiming)

-- PlayEffect turns the emitter off after its duration, even if it was on before
local function GetEmittingTime(emitter : ParticleEmitter) : number
    local Duration = EffectTiming.Read(emitter).Duration

    if Duration > 0 then
        return Duration
    end

    return if emitter.Enabled then math.huge else 0
end

-- The most particles alive at once: Rate × average Lifetime, plus the burst from EmitCount
function ParticleEstimates.GetCount(emitter : ParticleEmitter) : number
    local Lifetime = math.min((emitter.Lifetime.Min + emitter.Lifetime.Max) / 2, MAXIMUM_LIFETIME)

    if Lifetime <= 0 then
        return 0
    end

    local Rate = math.min(emitter.Rate, ParticleEstimates.MAXIMUM_RATE)
    local Burst = tonumber(emitter:GetAttribute("EmitCount")) or 1

    return math.round(Rate * math.min(GetEmittingTime(emitter), Lifetime) + Burst)
end

function ParticleEstimates.GetReport(emitters : {ParticleEmitter}) : Report
    local Report = {
        Estimates = {},
        Total = 0,
        IsHeavy = false,
        AboveMobileRate = 0,
        AboveMaximumRate = 0,
    }

    for _, emitter in emitters do
        local Count = ParticleEstimates.GetCount(emitter)

        table.insert(Report.Estimates, {
            Emitter = emitter,
            Count = Count,
            IsHeavy = Count >= HEAVY_EMITTER_COUNT,
        })

        Report.Total += Count
        Report.IsHeavy = Report.IsHeavy or Count >= HEAVY_EMITTER_COUNT

        if GetEmittingTime(emitter) == 0 then
            continue
        end

        if emitter.Rate > ParticleEstimates.MAXIMUM_RATE then
            Report.AboveMaximumRate += 1
        elseif emitter.Rate > ParticleEstimates.MAXIMUM_MOBILE_RATE then
            Report.AboveMobileRate += 1
        end
    end

    Report.IsHeavy = Report.IsHeavy or Report.Total >= HEAVY_TOTAL_COUNT

    table.sort(Report.Estimates, function(left, right)
        if left.Count == right.Count then
            return left.Emitter.Name < right.Emitter.Name
        end

        return left.Count > right.Count
    end)

    return Report
end

return ParticleEstimates

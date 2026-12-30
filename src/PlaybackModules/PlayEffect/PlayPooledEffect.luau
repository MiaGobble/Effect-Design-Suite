--[[
    Written by @iGottic

    This module returns a single function used to play a copy of an effect, for effects that play often or in many places at once.
    The copy is reused by later plays once everything in it has ended and faded out, so there is no need to clone or destroy it.
    An effect that never ends, such as one with a looped sound, plays until it is stopped.

    Returns the total duration of the effect as a number, and a function that stops it.
    The function does nothing once the effect has ended, so it never stops a later play that reuses the same copy.

    API:
        PlayPooledEffect : (Template : Instance, Parent : Instance, CFrame : CFrame?) -> (number, () -> ())

    Example:
        local PlayPooledEffect = require(ReplicatedStorage.Common.PlayEffect.PlayPooledEffect)
        local EmitDuration, Stop = PlayPooledEffect(ReplicatedStorage.Effects.Slash, workspace, Character:GetPivot())

        Humanoid.Died:Once(Stop)
--]]

-- Constants
local END_CHECK_INTERVAL = 0.1
local MINIMUM_TIME_SCALE = 0.05

-- Imports
local PlayEffect = require(script.Parent)
local ActivePlays = require(script.Parent:FindFirstChild("ActivePlays"))

-- Variables
local IdleEffects = {}

local function PlaceEffect(effect : Instance, template : Instance, parent : Instance, cframe : CFrame?)
    if effect:IsA("PVInstance") then
        effect:PivotTo(cframe or template:GetPivot())
    end

    effect.Parent = parent

    if not effect:IsA("Attachment") then
        return
    end

    if cframe then
        effect.WorldCFrame = cframe
    else
        effect.CFrame = template.CFrame
    end
end

-- Time the last particles and trails stay visible after everything has ended
local function GetFadeTime(effect : Instance) : number
    local FadeTime = 0

    for _, object in {effect, table.unpack(effect:GetDescendants())} do
        if object:IsA("ParticleEmitter") then
            FadeTime = math.max(FadeTime, object.Lifetime.Max / math.max(object.TimeScale, MINIMUM_TIME_SCALE))
        elseif object:IsA("Trail") then
            FadeTime = math.max(FadeTime, object.Lifetime)
        end
    end

    return FadeTime
end

return function(template : Instance, parent : Instance, cframe : CFrame?) : (number, () -> ())
    IdleEffects[template] = IdleEffects[template] or {}

    local Effect = table.remove(IdleEffects[template]) or template:Clone()
    local HasEnded = false

    PlaceEffect(Effect, template, parent, cframe)

    local Duration = PlayEffect(Effect)

    task.spawn(function()
        while ActivePlays.IsPlaying(Effect) do
            task.wait(END_CHECK_INTERVAL)
        end

        HasEnded = true
        task.wait(GetFadeTime(Effect))

        -- It has no parent when the game destroyed it along with what it was attached to
        if Effect.Parent then
            Effect.Parent = nil
            table.insert(IdleEffects[template], Effect)
        end
    end)

    return Duration, function()
        if not HasEnded then
            ActivePlays.Stop(Effect)
        end
    end
end

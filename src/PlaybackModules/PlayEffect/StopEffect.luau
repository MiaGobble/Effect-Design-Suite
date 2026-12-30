--[[
    Written by @iGottic

    This module returns a single function used to stop an effect that PlayEffect started, such as when an ability is interrupted.
    Anything that hasn't started yet is canceled. Particles and trails that are already visible fade out by themselves.
    You can also stop only one part of an effect by passing in that object.

    API:
        StopEffect : (Effect : Instance) -> ()

    Example:
        local PlayEffect = require(ReplicatedStorage.Common.PlayEffect)
        local StopEffect = require(ReplicatedStorage.Common.PlayEffect.StopEffect)

        PlayEffect(EffectAttachment)
        StopEffect(EffectAttachment)
--]]

-- Imports
local ActivePlays = require(script.Parent:FindFirstChild("ActivePlays"))

return function(effect : Instance)
    ActivePlays.Stop(effect)
end

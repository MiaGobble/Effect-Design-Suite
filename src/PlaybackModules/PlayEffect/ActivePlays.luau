-- Keeps track of what PlayEffect has started, so it can be stopped before it ends by itself
local ActivePlays = {}

-- Variables
local PlaysByObject = {}

-- Returns a function to call when the play ends by itself
function ActivePlays.Add(object : Instance, stop : () -> ()) : () -> ()
    local Play = {
        Stop = stop,
    }

    PlaysByObject[object] = PlaysByObject[object] or {}
    PlaysByObject[object][Play] = true

    return function()
        local Plays = PlaysByObject[object]

        if Plays == nil then
            return
        end

        Plays[Play] = nil

        if next(Plays) == nil then
            PlaysByObject[object] = nil
        end
    end
end

-- Runs a callback that can yield. onStop only runs when the play is stopped before the callback ends.
function ActivePlays.Run(object : Instance, callback : () -> (), onStop : () -> ())
    local Thread = nil

    local Remove = ActivePlays.Add(object, function()
        -- The thread isn't suspended when the effect stops itself
        if coroutine.status(Thread) == "suspended" then
            task.cancel(Thread)
        end

        onStop()
    end)

    Thread = task.defer(function()
        callback()
        Remove()
    end)
end

function ActivePlays.StopObject(object : Instance)
    local Plays = PlaysByObject[object]

    if Plays == nil then
        return
    end

    PlaysByObject[object] = nil

    for play in Plays do
        play.Stop()
    end
end

function ActivePlays.Stop(effect : Instance)
    ActivePlays.StopObject(effect)

    for _, descendant in effect:GetDescendants() do
        ActivePlays.StopObject(descendant)
    end
end

function ActivePlays.IsPlaying(effect : Instance) : boolean
    if PlaysByObject[effect] then
        return true
    end

    for _, descendant in effect:GetDescendants() do
        if PlaysByObject[descendant] then
            return true
        end
    end

    return false
end

return ActivePlays

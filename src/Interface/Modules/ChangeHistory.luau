local ChangeHistory = {}

-- Constants
const EDIT_PAUSE = 0.4

-- Services
const ChangeHistoryService = game:GetService("ChangeHistoryService")

-- Variables
local RecordingDepth = 0
local OpenEdit = nil

ChangeHistory.IsEditHeld = false

local function RunChange(name : string, callback : () -> any) : (boolean, any)
    RecordingDepth += 1
    local Success, Result = pcall(callback)
    RecordingDepth -= 1

    if not Success then
        warn(`Effect Designer Suite could not apply "{name}". {Result} {debug.traceback()}`)
    end

    return Success, Result
end

local function BeginRecording(name : string) : string?
    local Success, RecordingId = pcall(ChangeHistoryService.TryBeginRecording, ChangeHistoryService, name)

    return if Success then RecordingId else nil
end

local function FinishRecording(recordingId : string, operation : Enum.FinishRecordingOperation)
    pcall(ChangeHistoryService.FinishRecording, ChangeHistoryService, recordingId, operation)
end

function ChangeHistory.FinishEdit()
    local Edit = OpenEdit

    if Edit == nil then
        return
    end

    OpenEdit = nil

    -- It isn't suspended when the pause itself ends the edit
    if coroutine.status(Edit.PauseThread) == "suspended" then
        task.cancel(Edit.PauseThread)
    end

    FinishRecording(Edit.RecordingId, Enum.FinishRecordingOperation.Commit)
end

function ChangeHistory.Record(name : string, callback : () -> any) : any
    ChangeHistory.FinishEdit()

    local RecordingId = if RecordingDepth == 0 then BeginRecording(name) else nil
    local Success, Result = RunChange(name, callback)

    if RecordingId then
        FinishRecording(RecordingId, if Success then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
    elseif RecordingDepth == 0 and Success then
        pcall(ChangeHistoryService.SetWaypoint, ChangeHistoryService, name)
    end

    return if Success then Result else nil
end

-- A held edit stays open through pauses, so holding still during a drag doesn't split it
local function FinishAfterPause()
    if ChangeHistory.IsEditHeld then
        OpenEdit.PauseThread = task.delay(EDIT_PAUSE, FinishAfterPause)
    else
        ChangeHistory.FinishEdit()
    end
end

-- Edits with the same name share one undo step until there is a pause, so dragging a number is one step
function ChangeHistory.RecordEdit(name : string, callback : () -> any)
    if OpenEdit and OpenEdit.Name ~= name then
        ChangeHistory.FinishEdit()
    end

    if OpenEdit then
        task.cancel(OpenEdit.PauseThread)
    else
        local RecordingId = BeginRecording(name)

        if RecordingId == nil then
            ChangeHistory.Record(name, callback)
            return
        end

        OpenEdit = {
            Name = name,
            RecordingId = RecordingId,
            PauseThread = nil,
        }
    end

    OpenEdit.PauseThread = task.delay(EDIT_PAUSE, FinishAfterPause)
    RunChange(name, callback)
end

return ChangeHistory

-- Imports
local Seam = require(script.Parent.Parent:FindFirstChild("Packages"):FindFirstChild("Seam"))

-- Variables
local Scope = Seam.Scope(Seam)
local States = {}

States.CurrentlySelected = Scope:Value({})
States.RawSelection = Scope:Value({})
States.IsEditable = Scope:Value(false)
States.IsEmittable = Scope:Value(false)
States.PrimarySelected = Scope:Value(nil)
States.IsEffectModule = Scope:Value(false)
States.RepeatEmit = Scope:Value(false)
States.RepeatEmitDelay = Scope:Value(1)
States.EmitStartTime = Scope:Value(-math.huge)
States.EmitEndTime = Scope:Value(-math.huge)
States.IsPickingInstance = Scope:Value(false)
States.IsPreviewingPaths = Scope:Value(false)
States.IsShowingAnimationPath = Scope:Value(true)
States.IsCoreOpen = Scope:Value(false)
States.LibraryEntries = Scope:Value({})

return States

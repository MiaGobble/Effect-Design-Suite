local EditorActions = {}

-- Constants
const REVERT_WIDTH = 90
const GAP = 8

-- Imports
local Interface = script.Parent.Parent
local Seam = require(Interface.Parent.Packages.Seam)

function EditorActions.Create(scope : any, properties : {[string] : any}) : Frame
    return scope:Row({
        LayoutOrder = properties.LayoutOrder,
        Size = UDim2.new(1, 0, 0, 35),
        Padding = UDim.new(0, GAP),

        [Seam.Children] = {
            scope:TextButton({
                LayoutOrder = 1,
                Size = UDim2.new(1, -REVERT_WIDTH - GAP, 1, 0),
                Text = properties.ApplyText,
                Active = properties.CanApply,
                [Seam.OnEvent "Activated"] = properties.OnApply,
            }),

            scope:TextButton({
                LayoutOrder = 2,
                Size = UDim2.new(0, REVERT_WIDTH, 1, 0),
                Text = "Revert",
                Active = properties.HasChanges,
                [Seam.OnEvent "Activated"] = properties.OnRevert,
            }),
        },
    })
end

return EditorActions

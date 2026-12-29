local ColorSequenceWidget = {}

-- Imports
local Interface = script.Parent.Parent
local Seam = require(Interface.Parent.Packages.Seam)

function ColorSequenceWidget.Create(scope : any, session : any, selection : any)
    session.ColorSequenceWidget = scope:ListWidget({
        WidgetId = "EffectDesignerSuiteColorSequence",
        Title = "Effect Designer Suite — Color Sequence",
        InitialEnabled = false,
        OverridePreviousState = false,
        DefaultWidth = 360,
        DefaultHeight = 280,
        MinimumWidth = 320,
        MinimumHeight = 220,

        [Seam.Children] = {
            scope:Text({
                LayoutOrder = 1,
                Text = "Editing Color",
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,
            }),

            scope:ColorSequenceEditor({
                LayoutOrder = 2,
                Points = session.ColorSequencePoints,
                ActivePointIndex = session.ActiveColorPointIndex,
                OnEditPoint = session.EditColorPoint,
                Active = selection.HasColorSequenceSelection,
            }),

            scope:TextButton({
                LayoutOrder = 3,
                Size = UDim2.new(1, 0, 0, 35),
                Text = "Apply Color Sequence",
                Active = selection.HasColorSequenceSelection,
                [Seam.OnEvent "Activated"] = session.ApplyColorSequence,
            }),
        },
    })
end

return ColorSequenceWidget

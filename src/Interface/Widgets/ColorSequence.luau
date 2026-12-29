local ColorSequenceWidget = {}

-- Imports
local Interface = script.Parent.Parent
local Seam = require(Interface.Parent.Packages.Seam)
local EditorActions = require(Interface.Modules.EditorActions)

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
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,

                Text = scope:Computed(function(use)
                    if not use(selection.HasColorSequenceSelection) then
                        return "Select an effect or part to edit its color"
                    end

                    return if use(session.HasColorChanges) then "Editing Color (not applied yet)" else "Editing Color"
                end),
            }),

            scope:ColorSequenceEditor({
                LayoutOrder = 2,
                Points = session.ColorSequencePoints,
                ActivePointIndex = session.ActiveColorPointIndex,
                OnEditPoint = session.EditColorPoint,
                Active = selection.HasColorSequenceSelection,
            }),

            EditorActions.Create(scope, {
                LayoutOrder = 3,
                ApplyText = "Apply Color Sequence",
                CanApply = selection.HasColorSequenceSelection,
                HasChanges = session.HasColorChanges,
                OnApply = session.ApplyColorSequence,
                OnRevert = session.ReadColorSequenceState,
            }),
        },
    })
end

return ColorSequenceWidget

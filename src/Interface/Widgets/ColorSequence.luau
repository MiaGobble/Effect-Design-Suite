local ColorSequenceWidget = {}

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local Jian = require(Bin.Packages.Jian)
local Seam = require(Bin.Packages.Seam)
local EditorActions = require(Interface.Modules.EditorActions)
local LibrarySection = require(Interface.Modules.LibrarySection)

local function CreateLibrarySection(scope : any, session : any, selection : any, layoutOrder : number) : Frame
    return LibrarySection.Create(scope, {
        LayoutOrder = layoutOrder,
        Kind = "Color",
        Title = "Saved Color Sequences",
        CanSave = selection.HasColorSequenceSelection,
        CanUse = selection.HasColorSequenceSelection,

        GetDefaultName = function()
            return "Color"
        end,

        Read = function()
            return session.ColorSequencePoints:Get()
        end,

        Use = function(points)
            session.ActiveColorPointIndex:Set(nil)
            session.EditColorPoint(nil)
            session.ColorSequencePoints:Set(points)
        end,

        CreateButton = function(buttonScope, points, properties)
            properties.Value = Jian.ColorPoints.ToColorSequence(points)

            return buttonScope:SequencePreview(properties)
        end,
    })
end

function ColorSequenceWidget.Create(scope : any, session : any, selection : any)
    session.ColorSequenceWidget = scope:ListWidget({
        WidgetId = "EffectDesignerSuiteColorSequence",
        Title = "Effect Designer Suite — Color Sequence",
        InitialEnabled = false,
        OverridePreviousState = false,
        DefaultWidth = 360,
        DefaultHeight = 330,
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

            CreateLibrarySection(scope, session, selection, 4),
        },
    })
end

return ColorSequenceWidget

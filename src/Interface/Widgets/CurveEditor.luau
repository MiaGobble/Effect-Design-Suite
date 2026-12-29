local CurveEditorWidget = {}

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local Seam = require(Bin.Packages.Seam)
local EditorActions = require(Interface.Modules.EditorActions)

local function CreateRangeRow(scope : any, session : any, layoutOrder : number, title : string, value : any) : Frame
    return scope:PropertyRow({
        LayoutOrder = layoutOrder,
        Title = title,
        Active = session.CanEditCurve,

        [Seam.Children] = {
            scope:NumberInput({
                Title = "↔",
                Value = value,
                Active = session.CanEditCurve,
            }),
        },
    })
end

function CurveEditorWidget.Create(scope : any, session : any)
    session.CurveEditorWidget = scope:ListWidget({
        WidgetId = "EffectDesignerSuiteCurveEditor",
        Title = "Effect Designer Suite — Curve Editor",
        InitialEnabled = false,
        OverridePreviousState = false,
        DefaultWidth = 360,
        DefaultHeight = 430,
        MinimumWidth = 320,
        MinimumHeight = 320,

        [Seam.Children] = {
            scope:Text({
                LayoutOrder = 1,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,

                Text = scope:Computed(function(use)
                    local Property = use(session.CurveProperty)

                    if Property == "" then
                        return "Select a curve property from Core"
                    end

                    if not use(session.CanEditCurve) then
                        return `The selection has no {Property} curve`
                    end

                    return if use(session.HasCurveChanges) then `Editing {Property} (not applied yet)` else `Editing {Property}`
                end),
            }),

            scope:CurveEditor({
                LayoutOrder = 2,
                Points = session.CurvePoints,
                Active = session.CanEditCurve,
            }),

            CreateRangeRow(scope, session, 3, "Range Min", session.CurveMinRange),
            CreateRangeRow(scope, session, 4, "Range Max", session.CurveMaxRange),

            EditorActions.Create(scope, {
                LayoutOrder = 5,
                ApplyText = "Apply Curve",
                HasChanges = session.HasCurveChanges,
                OnApply = session.ApplyCurve,
                OnRevert = session.ReadCurveState,

                CanApply = scope:Computed(function(use)
                    return use(session.CanEditCurve) and use(session.CurveMinRange) <= use(session.CurveMaxRange)
                end),
            }),
        },
    })
end

return CurveEditorWidget

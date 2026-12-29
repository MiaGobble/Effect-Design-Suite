local CurveEditorWidget = {}

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local States = require(Bin.Objects.States)
local Seam = require(Bin.Packages.Seam)

local function CreateRangeRow(scope : any, layoutOrder : number, title : string, value : any) : Frame
    return scope:PropertyRow({
        LayoutOrder = layoutOrder,
        Title = title,
        Active = States.IsEmittable,

        [Seam.Children] = {
            scope:NumberInput({
                Title = "↔",
                Value = value,
                Active = States.IsEmittable,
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

                    return if Property == "" then "Select a curve property from Core" else `Editing {Property}`
                end),
            }),

            scope:CurveEditor({
                LayoutOrder = 2,
                Points = session.CurvePoints,
                Active = States.IsEmittable,
            }),

            CreateRangeRow(scope, 3, "Range Min", session.CurveMinRange),
            CreateRangeRow(scope, 4, "Range Max", session.CurveMaxRange),

            scope:TextButton({
                LayoutOrder = 5,
                Size = UDim2.new(1, 0, 0, 35),
                Text = "Apply Curve",

                Active = scope:Computed(function(use)
                    return use(States.IsEmittable) and use(session.CurveProperty) ~= "" and use(session.CurveMinRange) <= use(session.CurveMaxRange)
                end),

                [Seam.OnEvent "Activated"] = session.ApplyCurve,
            }),
        },
    })
end

return CurveEditorWidget
